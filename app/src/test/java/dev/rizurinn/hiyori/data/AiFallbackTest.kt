package dev.rizurinn.hiyori.data

import com.sun.net.httpserver.HttpExchange
import com.sun.net.httpserver.HttpServer
import java.net.InetSocketAddress
import java.util.concurrent.CopyOnWriteArrayList
import org.json.JSONArray
import org.json.JSONObject
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Before
import org.junit.Test

/**
 * Phase 6: the enabled-profile fallback chain in
 * [AiTranslationClient.explainWithFallback] — priority order, fallthrough on
 * failure, the all-fail aggregate error, and the Settings "Tes Respons" probe.
 */
class AiFallbackTest {

    private lateinit var server: HttpServer
    private var port: Int = 0
    private val paths = CopyOnWriteArrayList<String>()
    private val requests: MutableList<String> = CopyOnWriteArrayList()
    private var statusHandler: (String) -> Int = { 200 }

    private fun client(): AiTranslationClient = AiTranslationClient(
        connectTimeoutMs = 1_000,
        readTimeoutMs = 2_000,
        geminiBaseUrl = "http://127.0.0.1:$port",
        openAiBaseUrl = "http://127.0.0.1:$port",
    )

    private fun profile(
        id: String,
        name: String,
        provider: String,
        model: String,
        enabled: Boolean = true,
        apiKey: String = "key-$id",
        baseUrl: String = "",
    ) = AiTranslationClient.AiProfile(
        id = id,
        name = name,
        provider = provider,
        apiKey = apiKey,
        model = model,
        baseUrl = baseUrl,
        enabled = enabled,
    )

    @Before
    fun startLoopback() {
        server = HttpServer.create(InetSocketAddress("127.0.0.1", 0), 0)
        port = server.address.port
        server.createContext("/") { exchange ->
            // The OpenAI model rides in the POST body, so capture bodies, not paths.
            val request = exchange.requestBody.readBytes().toString(Charsets.UTF_8)
            paths += exchange.requestURI.path
            requests += request
            val status = statusHandler(request)
            if (status in 200..299) {
                val isGemini = exchange.requestURI.path.contains("/v1beta/models/")
                val modelText = JSONObject()
                    .put("translation", "Dia sedang tidur.")
                    .put("nuance", "Netral.")
                    .put("grammar", JSONArray().put("〜ている: sedang melakukan."))
                val body = if (isGemini) {
                    JSONObject()
                        .put(
                            "candidates",
                            JSONArray().put(
                                JSONObject().put(
                                    "content",
                                    JSONObject().put(
                                        "parts",
                                        JSONArray().put(JSONObject().put("text", modelText.toString())),
                                    ),
                                ),
                            ),
                        )
                } else {
                    JSONObject()
                        .put(
                            "choices",
                            JSONArray().put(
                                JSONObject().put(
                                    "message",
                                    JSONObject().put("content", modelText.toString()),
                                ),
                            ),
                        )
                }
                val bytes = body.toString().toByteArray(Charsets.UTF_8)
                exchange.responseHeaders.add("Content-Type", "application/json")
                exchange.sendResponseHeaders(status, bytes.size.toLong())
                exchange.responseBody.use { it.write(bytes) }
            } else {
                exchange.sendResponseHeaders(status, -1)
            }
            exchange.close()
        }
        server.start()
    }

    @After
    fun stopLoopback() {
        server.stop(0)
    }

    @Test
    fun `profiles fall through in priority order until one answers`() {
        statusHandler = { request ->
            if (request.contains("broken")) 500 else 200
        }
        val result = client().explainWithFallback(
            profiles = listOf(
                profile("1", "Broken", AiTranslationClient.PROVIDER_OPENAI, "broken-model"),
                profile("2", "Backup", AiTranslationClient.PROVIDER_OPENAI, "good-model"),
            ),
            targetLanguage = "Bahasa Indonesia",
            sentence = "猫が寝ている",
        )

        assertEquals("Backup", result.profileName)
        assertEquals("Dia sedang tidur.", result.explanation.translation)
        // The primary was actually tried before the fallback.
        assertTrue(requests.first().contains("broken-model"))
        assertTrue(requests.any { it.contains("good-model") })
    }

    @Test
    fun `disabled and unconfigured profiles are skipped entirely`() {
        statusHandler = { request ->
            if (request.contains("broken")) 500 else 200
        }
        val result = client().explainWithFallback(
            profiles = listOf(
                profile("1", "Off", AiTranslationClient.PROVIDER_OPENAI, "m", enabled = false),
                profile("2", "NoKey", AiTranslationClient.PROVIDER_OPENAI, "m", apiKey = ""),
                profile("3", "Primary", AiTranslationClient.PROVIDER_OPENAI, "primary-model"),
            ),
            targetLanguage = "Bahasa Indonesia",
            sentence = "猫が寝ている",
        )

        assertEquals("Primary", result.profileName)
        assertTrue(requests.single().contains("primary-model"))
    }

    @Test
    fun `all platforms failing aggregates every attempt in the error`() {
        statusHandler = { 503 }
        try {
            client().explainWithFallback(
                profiles = listOf(
                    profile("1", "A", AiTranslationClient.PROVIDER_OPENAI, "model-a"),
                    profile("2", "B", AiTranslationClient.PROVIDER_OPENAI, "model-b"),
                ),
                targetLanguage = "Bahasa Indonesia",
                sentence = "猫が寝ている",
            )
            fail("Expected all-fail to throw")
        } catch (error: AiTranslationClient.AiClientException) {
            assertTrue(error.message.orEmpty().contains("Semua platform AI gagal"))
            assertTrue(error.message.orEmpty().contains("A:"))
            assertTrue(error.message.orEmpty().contains("B:"))
        }
        assertEquals(2, requests.size)
    }

    @Test
    fun `no enabled platform is a not-configured error`() {
        try {
            client().explainWithFallback(
                profiles = listOf(
                    profile("1", "Off", AiTranslationClient.PROVIDER_OPENAI, "m", enabled = false),
                ),
                targetLanguage = "Bahasa Indonesia",
                sentence = "猫が寝ている",
            )
            fail("Expected the not-configured error")
        } catch (error: AiTranslationClient.AiClientException) {
            assertEquals(AiTranslationClient.CODE_NOT_CONFIGURED, error.code)
        }
        assertTrue(requests.isEmpty())
    }

    @Test
    fun `testProfile reports latency model and translation on success`() {
        statusHandler = { 200 }
        val report = client().testProfile(
            profile("t", "Tes", AiTranslationClient.PROVIDER_GEMINI, "gemini-2.0-flash"),
            targetLanguage = "Bahasa Indonesia",
        )

        assertEquals(true, report["ok"])
        assertEquals(200, report["httpStatus"])
        assertEquals("gemini-2.0-flash", report["model"])
        assertTrue((report["latencyMs"] as Long) >= 0)
        assertEquals("Dia sedang tidur.", report["translation"])
        // The Gemini profile really hit the loopback generateContent endpoint.
        assertTrue(requests.single().contains("\"contents\""))
    }

    @Test
    fun `testProfile surfaces the exact http failure`() {
        statusHandler = { 401 }
        val report = client().testProfile(
            profile("t", "Tes", AiTranslationClient.PROVIDER_OPENAI, "m"),
            targetLanguage = "Bahasa Indonesia",
        )

        assertEquals(false, report["ok"])
        assertEquals(AiTranslationClient.CODE_AUTH, report["errorCode"])
        assertTrue((report["error"] as String).isNotEmpty())
    }

    @Test
    fun `profile json round-trips every field`() {
        val original = profile("p9", "OpenRouter", AiTranslationClient.PROVIDER_OPENAI, "mistral", enabled = false, baseUrl = "http://10.0.0.2:20127/v1")
        val decoded = AiTranslationClient.AiProfile.fromJson(original.toJson())

        assertEquals(original.id, decoded.id)
        assertEquals(original.name, decoded.name)
        assertEquals(original.provider, decoded.provider)
        assertEquals(original.model, decoded.model)
        assertEquals(original.baseUrl, decoded.baseUrl)
        assertEquals(original.enabled, decoded.enabled)
    }

    @Test fun `OpenAI base and full endpoints use chat once and return the actual status`() {
        val root = "http://127.0.0.1:$port"
        val test = profile("t", "9router", "openai", "dp-free", baseUrl = "$root/v1")
        for (url in listOf(root, "$root/v1", "$root/v1/", "$root/v1/chat/completions")) {
            val result = client().testProfile(test.copy(baseUrl = url), "Bahasa Indonesia")
            assertEquals("/v1/chat/completions", paths.last())
            assertEquals(true, result["ok"])
        }
        for (code in listOf(201, 401, 405, 429, 503)) {
            statusHandler = { code }
            assertEquals(code, client().testProfile(test, "Bahasa Indonesia")["httpStatus"])
        }
    }

    @Test fun `subtitle batches keep line numbers and survive chatter or a cut-off answer`() {
        val lines = listOf("もしかしたら", "恋人だってできてるかもね。", "\"え？\"\nなに？")
        val prompt = client().buildSubtitlePrompt(lines, listOf("昨日の話"), "Chitose", "Bahasa Indonesia")
        assertTrue(prompt.contains("\"3\": " + JSONObject.quote(lines[2])))
        assertTrue(prompt.contains("bahasa gaul") && prompt.contains("昨日の話") && prompt.contains("Chitose"))
        assertEquals(
            mapOf(0 to "Jangan-jangan", 2 to "\"Hah?\"\nApaan?"),
            AiTranslationClient.parseLines(
                "Tentu!\n```json\n{\"1\": \"Jangan-jangan\", \"3\":\"\\\"Hah?\\\"\\nApaan?\", \"9\":\"x\", \"2\":\"dia udah pu",
                lines.size,
            ),
        )
    }

    @Test fun `subtitle batch falls through to the next platform`() {
        val calls = mutableListOf<Int>()
        statusHandler = { if (calls.apply { add(1) }.size == 1) 503 else 200 }
        val profiles = listOf(profile("a", "A", "openai", "m1"), profile("b", "B", "openai", "m2"))
        // The loopback answers with an explanation object, which holds no numbered line.
        val error = runCatching { client().translateLines(profiles, "Bahasa Indonesia", listOf("猫")) }.exceptionOrNull()
        assertEquals(2, requests.size)
        assertEquals(AiTranslationClient.CODE_BAD_RESPONSE, (error as AiTranslationClient.AiClientException).code)
    }

    @Test fun `blank key reuses only the same profile and endpoint`() {
        val row = profile("t", "test", "openai", "model", baseUrl="https://example.test/v1")
        val blank = row.copy(apiKey="")
        assertEquals(row.apiKey, blank.retainingKey(listOf(row)).apiKey)
        assertEquals("", blank.copy(id="other").retainingKey(listOf(row)).apiKey)
        assertEquals("", blank.copy(baseUrl="https://other.invalid").retainingKey(listOf(row)).apiKey)
        assertEquals("", blank.copy(provider="gemini").retainingKey(listOf(row)).apiKey)
        assertEquals("replacement", blank.copy(apiKey="replacement").retainingKey(listOf(row)).apiKey)
    }
}
