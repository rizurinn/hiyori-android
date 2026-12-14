package dev.rizurinn.hiyori.data

import org.json.JSONArray
import org.json.JSONObject
import java.io.IOException
import java.net.HttpURLConnection
import java.net.MalformedURLException
import java.net.SocketTimeoutException
import java.net.URL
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

    /** Explanation failed; [code] is a stable wire name for the Flutter side. */
    class AiClientException(val code: String, message: String) : Exception(message)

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

    fun explain(
        config: AiConfig,
        sentence: String,
        surface: String,
        reading: String,
    ): AiExplanation {
        val prompt = buildPrompt(sentence, surface, reading, config.targetLanguage)
        val raw = when (config.provider) {
            PROVIDER_GEMINI -> postGemini(config, prompt)
            PROVIDER_OPENAI -> postOpenAi(config, prompt)
            else -> throw AiClientException(CODE_BAD_RESPONSE, "Penyedia AI tidak dikenal: ${config.provider}.")
        }
        return parseExplanation(extractModelText(config.provider, raw))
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

    private fun postGemini(config: AiConfig, prompt: String): String {
        val endpoint = config.endpoint.ifBlank {
            "$geminiBaseUrl/v1beta/models/${config.model}:generateContent"
        }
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
                JSONObject().put("temperature", 0.3).put("maxOutputTokens", 1024),
            )
        }
        val separator = if (endpoint.contains('?')) '&' else '?'
        val connection = open(
            url = "$endpoint${separator}key=${config.apiKey}",
            authHeader = null,
        )
        return readBody(connection, body)
    }

    private fun postOpenAi(config: AiConfig, prompt: String): String {
        val endpoint = config.endpoint.ifBlank { "$openAiBaseUrl/v1/chat/completions" }
        val body = JSONObject().apply {
            put("model", config.model)
            put("temperature", 0.3)
            put(
                "messages",
                JSONArray()
                    .put(
                        JSONObject().put("role", "system")
                            .put("content", "You are a concise Japanese tutor. Answer only with the requested JSON."),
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
        val connection = try {
            (URL(url).openConnection() as HttpURLConnection)
        } catch (error: MalformedURLException) {
            throw AiClientException(CODE_BAD_RESPONSE, "Endpoint AI tidak valid: $url.")
        }
        connection.connectTimeout = connectTimeoutMs
        connection.readTimeout = readTimeoutMs
        connection.requestMethod = "POST"
        connection.doOutput = true
        connection.setRequestProperty("Content-Type", "application/json; charset=utf-8")
        connection.setRequestProperty("User-Agent", USER_AGENT)
        if (authHeader != null) connection.setRequestProperty("Authorization", authHeader)
        return connection
    }

    private fun readBody(connection: HttpURLConnection, body: JSONObject): String {
        try {
            connection.outputStream.use { stream ->
                stream.write(body.toString().toByteArray(Charsets.UTF_8))
            }
            return when (connection.responseCode) {
                in 200..299 -> connection.inputStream.bufferedReader(Charsets.UTF_8).use { it.readText() }
                401, 403 -> throw AiClientException(
                    CODE_AUTH,
                    "API key AI ditolak (HTTP ${connection.responseCode}). Periksa Pengaturan.",
                )
                429 -> throw AiClientException(CODE_HTTP, "API AI membatasi laju permintaan; coba lagi nanti.")
                else -> throw AiClientException(
                    CODE_HTTP,
                    "Permintaan AI gagal: HTTP ${connection.responseCode}.",
                )
            }
        } catch (error: SocketTimeoutException) {
            throw AiClientException(CODE_TIMEOUT, "Permintaan AI kehabisan waktu (timeout).")
        } catch (error: UnknownHostException) {
            throw AiClientException(CODE_OFFLINE, "Tidak ada koneksi internet untuk AI.")
        } catch (error: IOException) {
            if (error is AiClientException) throw error
            throw AiClientException(CODE_OFFLINE, "Koneksi ke penyedia AI gagal: ${error.message}.")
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
