package dev.rizurinn.hiyori.data

import org.json.JSONArray
import org.json.JSONObject
import java.io.IOException
import java.net.HttpURLConnection
import java.net.MalformedURLException
import java.net.SocketTimeoutException
import java.net.UnknownHostException

/**
 * Dependency-free BYOK client for contextual sentence explanation.
 *
 * Supports Google Gemini (`generateContent`) and OpenAI-compatible
 * `/v1/chat/completions` endpoints. The model is asked to answer in strict JSON
 * so the response can be cached verbatim and rendered offline.
 *
 * Like [SubtitleWebClient] this runs on the bridge's background executor and
 * never touches the UI thread.
 */
class AiTranslationClient(
    private val connectTimeoutMs: Int = 10_000,
    private val readTimeoutMs: Int = 45_000,
    private val geminiBaseUrl: String = "https://generativelanguage.googleapis.com",
    private val openAiBaseUrl: String = "https://api.openai.com",
) {
    private val http = HiyoriHttp(connectTimeoutMs, readTimeoutMs, USER_AGENT)

    /** Explanation failed; [code] is a stable wire name for the Flutter side. */
    class AiClientException(val code: String, message: String, val status: Int? = null) : Exception(message)

    data class AiConfig(
        val provider: String,
        val apiKey: String,
        val model: String,
        val targetLanguage: String,
        val endpoint: String = "",
    ) {
        val isConfigured: Boolean
            get() = apiKey.isNotBlank() && model.isNotBlank()
    }

    /**
     * One AI platform slot in the ordered profile list. [enabled] off means the
     * fallback chain skips it; order in the list is the priority order.
     */
    data class AiProfile(
        val id: String,
        val name: String,
        val provider: String,
        val apiKey: String,
        val model: String,
        val baseUrl: String = "",
        val enabled: Boolean = true,
    ) {
        val isConfigured: Boolean
            get() = apiKey.isNotBlank() && model.isNotBlank()

        fun retainingKey(saved: List<AiProfile>): AiProfile {
            if (apiKey.isNotBlank() || id.isBlank()) return this
            val previous = saved.singleOrNull {
                it.id == id && it.provider == provider && it.baseUrl.trimEnd('/') == baseUrl.trimEnd('/')
            } ?: return this
            return copy(apiKey = previous.apiKey)
        }

        fun toConfig(targetLanguage: String): AiConfig = AiConfig(
            provider = provider,
            apiKey = apiKey,
            model = model,
            targetLanguage = targetLanguage,
            endpoint = baseUrl,
        )

        fun toJson(): JSONObject = JSONObject()
            .put("id", id)
            .put("name", name)
            .put("provider", provider)
            .put("apiKey", apiKey)
            .put("model", model)
            .put("baseUrl", baseUrl)
            .put("enabled", enabled)

        fun toPayload(): Map<String, Any?> = mapOf(
            "id" to id,
            "name" to name,
            "provider" to provider,
            // The raw key stays native-only; the UI edits it through saveAiProfiles.
            "apiKeySet" to apiKey.isNotBlank(),
            "model" to model,
            "baseUrl" to baseUrl,
            "enabled" to enabled,
        )

        companion object {
            fun fromJson(item: JSONObject): AiProfile = AiProfile(
                id = item.optString("id").ifBlank { "p${item.optLong("id", 0L)}" },
                name = item.optString("name").ifBlank { "Platform" },
                provider = item.optString("provider", PROVIDER_GEMINI),
                apiKey = item.optString("apiKey"),
                model = item.optString("model"),
                baseUrl = item.optString("baseUrl"),
                enabled = item.optBoolean("enabled", true),
            )
        }
    }

    /** Which platform answered, plus its explanation. */
    data class AiFallbackResult(
        val profileName: String,
        val explanation: AiExplanation,
        val cached: Boolean = false,
    )

    fun explain(
        config: AiConfig,
        sentence: String,
        surface: String,
        reading: String,
    ): AiExplanation = request(config, buildPrompt(sentence, surface, reading, config.targetLanguage)).second

    private fun request(config: AiConfig, prompt: String): Pair<Int, AiExplanation> {
        val (status, text) = ask(config, prompt)
        return status to parseExplanation(text)
    }

    private fun ask(config: AiConfig, prompt: String, maxTokens: Int = 1024): Pair<Int, String> {
        val (status, raw) = when (config.provider) {
            PROVIDER_GEMINI -> postGemini(config, prompt, maxTokens)
            PROVIDER_OPENAI -> postOpenAi(config, prompt)
            else -> throw AiClientException(CODE_BAD_RESPONSE, "Penyedia AI tidak dikenal: ${config.provider}.")
        }
        return status to extractModelText(config.provider, raw)
    }

    /**
     * Tries the enabled profiles in priority order and returns the first
     * success. A failed platform (timeout, HTTP error, offline, bad JSON) falls
     * through to the next; only when every enabled platform fails does the last
     * error surface, carrying every attempt for diagnostics.
     */
    fun explainWithFallback(
        profiles: List<AiProfile>,
        targetLanguage: String,
        sentence: String,
        surface: String = "",
        reading: String = "",
    ): AiFallbackResult = withFallback(profiles) { profile ->
        AiFallbackResult(profile.name, explain(profile.toConfig(targetLanguage), sentence, surface, reading))
    }

    /**
     * Translates subtitle [lines] in one request. The answer is keyed by line index and may be
     * incomplete when the model skips or cuts off lines; [context] is what was said just before.
     */
    fun translateLines(
        profiles: List<AiProfile>,
        targetLanguage: String,
        lines: List<String>,
        context: List<String> = emptyList(),
        title: String = "",
    ): Map<Int, String> = withFallback(profiles) { profile ->
        val prompt = buildSubtitlePrompt(lines, context, title, targetLanguage)
        val (_, text) = ask(profile.toConfig(targetLanguage), prompt, maxTokens = 8192)
        parseLines(text, lines.size).ifEmpty {
            throw AiClientException(CODE_BAD_RESPONSE, "Jawaban AI tidak berisi terjemahan yang bisa dibaca.")
        }
    }

    private fun <T> withFallback(profiles: List<AiProfile>, attempt: (AiProfile) -> T): T {
        val enabled = profiles.filter { it.enabled && it.isConfigured }
        if (enabled.isEmpty()) {
            throw AiClientException(
                CODE_NOT_CONFIGURED,
                "AI belum dikonfigurasi. Tambahkan platform di Pengaturan.",
            )
        }
        val attempts = mutableListOf<String>()
        enabled.forEachIndexed { index, profile ->
            try {
                return attempt(profile)
            } catch (error: AiClientException) {
                attempts += "${profile.name}: ${error.message}"
                if (index == enabled.lastIndex) {
                    throw AiClientException(
                        error.code,
                        "Semua platform AI gagal. ${attempts.joinToString("; ")}",
                    )
                }
            }
        }
        throw AiClientException(CODE_HTTP, "Semua platform AI gagal.") // unreachable
    }

    /**
     * Settings "Tes Respons": sends a real one-line request through one specific
     * profile and returns status, latency and the parsed answer — or the exact
     * error — so the user can debug a key/endpoint/model combination quickly.
     */
    fun testProfile(
        profile: AiProfile,
        targetLanguage: String,
        testSentence: String = "猫が寝ている",
    ): Map<String, Any?> {
        val startedAt = System.currentTimeMillis()
        return try {
            val (status, explanation) = request(
                profile.toConfig(targetLanguage), buildPrompt(testSentence, "", "", targetLanguage),
            )
            mapOf(
                "ok" to true,
                "httpStatus" to status,
                "latencyMs" to System.currentTimeMillis() - startedAt,
                "model" to profile.model,
                "baseUrl" to endpointFor(profile.toConfig(targetLanguage)).substringBefore('?'),
                "translation" to explanation.translation,
                "nuance" to explanation.nuance,
                "grammar" to explanation.grammar,
            )
        } catch (error: AiClientException) {
            mapOf(
                "ok" to false,
                "httpStatus" to error.status,
                "latencyMs" to System.currentTimeMillis() - startedAt,
                "model" to profile.model,
                "baseUrl" to endpointFor(profile.toConfig(targetLanguage)).substringBefore('?'),
                "error" to error.message,
                "errorCode" to error.code,
            )
        }
    }

    /** Pulls the model's text out of the provider envelope before JSON parsing. */
    fun extractModelText(provider: String, raw: String): String = try {
        when (provider) {
            PROVIDER_GEMINI ->
                JSONObject(raw)
                    .getJSONArray("candidates").getJSONObject(0)
                    .getJSONObject("content").getJSONArray("parts").getJSONObject(0)
                    .optString("text")
            PROVIDER_OPENAI ->
                JSONObject(raw)
                    .getJSONArray("choices").getJSONObject(0)
                    .getJSONObject("message").optString("content")
            else -> raw
        }
    } catch (error: org.json.JSONException) {
        // Not the expected envelope: maybe the model answered with bare JSON text.
        raw
    }

    fun buildPrompt(
        sentence: String,
        surface: String,
        reading: String,
        targetLanguage: String,
    ): String {
        val focus = if (surface.isBlank()) {
            ""
        } else {
            "\nFokus kata: $surface" + (if (reading.isBlank()) "" else " ($reading)")
        }
        return """
            |Kamu adalah tutor bahasa Jepang. Terjemahkan kalimat berikut ke $targetLanguage
            |sesuai konteks adegan anime, lalu jelaskan poin tata bahasa utamanya.
            |$TONE
            |$focus
            |
            |Kalimat: $sentence
            |
            |Balas HANYA dengan JSON valid tanpa penjelasan lain:
            |{"translation":"...","nuance":"...","grammar":["...","..."]}
            |"nuance" berisi catatan gaya/nuansa singkat; "grammar" maksimal 4 butir,
            |setiap butir satu kalimat dengan pola dan maknanya.
        """.trimMargin()
    }

    fun buildSubtitlePrompt(
        lines: List<String>,
        context: List<String>,
        title: String,
        targetLanguage: String,
    ): String {
        val numbered = lines.withIndex().joinToString(",\n", "{\n", "\n}") { (index, line) ->
            "\"${index + 1}\": ${JSONObject.quote(line)}"
        }
        return listOfNotNull(
            "Kamu penerjemah subtitle anime dan drama Jepang. Terjemahkan tiap baris ke $targetLanguage.",
            TONE,
            "Baris berurutan dalam satu adegan: pakai baris lain untuk menebak siapa bicara dan apa maksudnya. " +
                "Jaga sapaan dan nama tetap konsisten; biarkan akhiran seperti -san dan -kun.",
            "Satu nomor masuk, satu nomor keluar. Jangan gabung, pecah, atau lewati baris, " +
                "walau kalimatnya terpotong. Buat singkat supaya nyaman dibaca sebagai subtitle.",
            title.takeIf { it.isNotBlank() }?.let { "Judul: ${it.take(200)}" },
            context.takeIf { it.isNotEmpty() }
                ?.joinToString("\n", "Dialog sebelumnya, hanya konteks, jangan diterjemahkan:\n"),
            "Baris:\n$numbered",
            "Balas HANYA objek JSON dengan nomor yang sama: {\"1\":\"terjemahan\",\"2\":\"terjemahan\"}",
        ).joinToString("\n\n")
    }

    private fun endpointFor(config: AiConfig): String {
        val gemini = config.provider == PROVIDER_GEMINI
        val url = config.endpoint.trim().ifBlank { if (gemini) geminiBaseUrl else openAiBaseUrl }
        val base = url.substringBefore('?').trimEnd('/')
        val query = url.substring(base.length).dropWhile { it == '/' }
        val root = base.substringAfter("://").indexOf('/') < 0
        val path = when {
            gemini && root -> "$base/v1beta/models/${config.model}:generateContent"
            gemini && (base.endsWith("/v1beta") || base.endsWith("/v1")) -> "$base/models/${config.model}:generateContent"
            gemini -> base
            root -> "$base/v1/chat/completions"
            base.endsWith("/v1") -> "$base/chat/completions"
            else -> base
        }
        return path + query
    }

    private fun postGemini(config: AiConfig, prompt: String, maxTokens: Int): Pair<Int, String> {
        val endpoint = endpointFor(config)
        val body = JSONObject().apply {
            put(
                "contents",
                JSONArray().put(
                    JSONObject().put(
                        "parts",
                        JSONArray().put(JSONObject().put("text", prompt)),
                    ),
                ),
            )
            put(
                "generationConfig",
                JSONObject().put("temperature", 0.3).put("maxOutputTokens", maxTokens),
            )
        }
        val separator = if (endpoint.contains('?')) '&' else '?'
        val connection = open(
            url = "$endpoint${separator}key=${config.apiKey}",
            authHeader = null,
        )
        return readBody(connection, body)
    }

    private fun postOpenAi(config: AiConfig, prompt: String): Pair<Int, String> {
        val endpoint = endpointFor(config)
        val body = JSONObject().apply {
            put("model", config.model)
            put("temperature", 0.3)
            put(
                "messages",
                JSONArray()
                    .put(
                        JSONObject().put("role", "system")
                            .put("content", "Answer only with the requested JSON."),
                    )
                    .put(JSONObject().put("role", "user").put("content", prompt)),
            )
        }
        val connection = open(
            url = endpoint,
            authHeader = "Bearer ${config.apiKey}",
        )
        return readBody(connection, body)
    }

    private fun open(url: String, authHeader: String?): HttpURLConnection {
        val headers = buildMap {
            put("Content-Type", "application/json; charset=utf-8")
            if (authHeader != null) put("Authorization", authHeader)
        }
        return try {
            http.open(url, method = "POST", headers = headers).apply { doOutput = true; instanceFollowRedirects = false }
        } catch (error: MalformedURLException) {
            throw AiClientException(CODE_BAD_RESPONSE, "Endpoint AI tidak valid.")
        }
    }

    private fun readBody(connection: HttpURLConnection, body: JSONObject): Pair<Int, String> {
        try {
            http.writeText(connection, body.toString())
            return when (val status = connection.responseCode) {
                in 200..299 -> status to http.readText(connection)
                401, 403 -> throw AiClientException(
                    CODE_AUTH,
                    "API key AI ditolak (HTTP $status). Periksa Pengaturan.", status,
                )
                429 -> throw AiClientException(CODE_HTTP, "API AI membatasi laju permintaan; coba lagi nanti.", 429)
                else -> throw AiClientException(
                    CODE_HTTP,
                    "Permintaan AI gagal: HTTP $status.", status,
                )
            }
        } catch (error: SocketTimeoutException) {
            throw AiClientException(CODE_TIMEOUT, "Permintaan AI kehabisan waktu (timeout).")
        } catch (error: UnknownHostException) {
            throw AiClientException(CODE_OFFLINE, "Tidak ada koneksi internet untuk AI.")
        } catch (error: IOException) {
            throw AiClientException(CODE_OFFLINE, "Koneksi ke penyedia AI gagal.")
        } finally {
            connection.disconnect()
        }
    }

    companion object {
        const val PROVIDER_GEMINI = "gemini"
        const val PROVIDER_OPENAI = "openai"
        const val USER_AGENT = "Hiyori/2.0 (ai explain)"

        const val CODE_OFFLINE = "AI_OFFLINE"
        const val CODE_TIMEOUT = "AI_TIMEOUT"
        const val CODE_HTTP = "AI_HTTP"
        const val CODE_AUTH = "AI_AUTH"
        const val CODE_BAD_RESPONSE = "AI_BAD_RESPONSE"
        const val CODE_NOT_CONFIGURED = "AI_NOT_CONFIGURED"

        /** Shared by single lines and whole subtitles so both read the same. */
        private const val TONE =
            "Terjemahkan maksudnya, bukan kata per kata; hasilnya harus terdengar seperti orang sungguhan bicara. " +
                "Ikuti nada aslinya. Obrolan santai pakai bahasa gaul sehari-hari yang wajar, misalnya dalam " +
                "bahasa Indonesia: nggak, udah, banget, kok, sih, dong, aku/kamu. Bicara sopan, formal, atau " +
                "narasi pakai bahasa yang rapi tapi tetap luwes. Jangan memaksakan gaul di adegan serius."

        private val NUMBERED = Regex(""""(\d+)"\s*:\s*("(?:[^"\\]|\\.)*")""")

        /** Reads `"1":"..."` pairs directly, so fences, chatter and a cut-off tail lose no finished line. */
        fun parseLines(raw: String, count: Int): Map<Int, String> = NUMBERED.findAll(raw).mapNotNull { match ->
            val index = (match.groupValues[1].toIntOrNull() ?: return@mapNotNull null) - 1
            val text = runCatching { JSONArray("[${match.groupValues[2]}]").getString(0).trim() }.getOrDefault("")
            if (index in 0 until count && text.isNotEmpty()) index to text else null
        }.toMap()

        /** Wraps raw provider text: strip code fences, parse JSON, tolerate plain text. */
        fun parseExplanation(raw: String): AiExplanation {
            val stripped = raw.trim()
                .removePrefix("```json").removePrefix("```")
                .removeSuffix("```")
                .trim()
            val startObject = stripped.indexOf('{')
            if (startObject < 0) {
                return AiExplanation(translation = stripped, nuance = "", grammar = emptyList())
            }
            val json = try {
                JSONObject(stripped.substring(startObject))
            } catch (error: org.json.JSONException) {
                return AiExplanation(translation = stripped, nuance = "", grammar = emptyList())
            }
            val grammar = mutableListOf<String>()
            val grammarJson = json.optJSONArray("grammar") ?: JSONArray()
            for (index in 0 until grammarJson.length()) {
                val item = grammarJson.optString(index).trim()
                if (item.isNotEmpty()) grammar += item
            }
            return AiExplanation(
                translation = json.optString("translation").trim(),
                nuance = json.optString("nuance").trim(),
                grammar = grammar,
            )
        }
    }
}

data class AiExplanation(
    val translation: String,
    val nuance: String,
    val grammar: List<String>,
) {
    fun toMap(): Map<String, Any?> = mapOf(
        "translation" to translation,
        "nuance" to nuance,
        "grammar" to grammar,
    )
}
