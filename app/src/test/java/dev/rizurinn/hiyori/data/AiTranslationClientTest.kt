package dev.rizurinn.hiyori.data

import com.sun.net.httpserver.HttpExchange
import com.sun.net.httpserver.HttpServer
import java.net.InetSocketAddress
import org.json.JSONArray
import org.json.JSONObject
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Before
import org.junit.Test

class AiTranslationClientTest {

    private lateinit var server: HttpServer
    private var port: Int = 0
    private var lastRequest: ByteArray = ByteArray(0)
    private var lastAuth: String? = null

    private fun client(): AiTranslationClient = AiTranslationClient(
        connectTimeoutMs = 2_000,
        readTimeoutMs = 5_000,
        geminiBaseUrl = "http://127.0.0.1:$port",
        openAiBaseUrl = "http://127.0.0.1:$port",
    )

    private fun geminiConfig(endpoint: String = "") = AiTranslationClient.AiConfig(
        provider = AiTranslationClient.PROVIDER_GEMINI,
        apiKey = "gemma-key",
        model = "gemini-2.0-flash",
        targetLanguage = "Bahasa Indonesia",
        endpoint = endpoint,
    )

    private fun openAiConfig(endpoint: String = "") = AiTranslationClient.AiConfig(
        provider = AiTranslationClient.PROVIDER_OPENAI,
        apiKey = "sk-key",
        model = "gpt-4o-mini",
        targetLanguage = "Bahasa Indonesia",
        endpoint = endpoint,
    )

    private val validTranslation = "Hari ini aku ke toko."

    @Before
    fun startLoopback() {
        server = HttpServer.create(InetSocketAddress("127.0.0.1", 0), 0)
        port = server.address.port
        server.createContext("/") { exchange ->
            lastAuth = exchange.requestHeaders.getFirst("Authorization")
            lastRequest = exchange.requestBody.readBytes()
            val modelText = JSONObject()
                .put("translation", "Hari ini aku ke toko.")
                .put("nuance", "Kasual.")
                .put("grammar", JSONArray().put("〜へ: penanda arah."))
                .toString()
            val body = when (exchange.requestURI.path.substringAfter("/v1beta/models/").substringBefore(':')) {
                "gemini-2.0-flash" -> JSONObject()
                    .put(
                        "candidates",
                        JSONArray().put(
                            JSONObject().put(
                                "content",
                                JSONObject().put("parts", JSONArray().put(JSONObject().put("text", modelText))),
                            ),
                        ),
                    )
                    .toString()
                else -> JSONObject()
                    .put(
                        "choices",
                        JSONArray().put(
                            JSONObject().put(
                                "message",
                                JSONObject().put("content", modelText),
                            ),
                        ),
                    )
                    .toString()
            }
            val bytes = body.toByteArray(Charsets.UTF_8)
            exchange.responseHeaders.add("Content-Type", "application/json")
            exchange.sendResponseHeaders(200, bytes.size.toLong())
            exchange.responseBody.use { it.write(bytes) }
            exchange.close()
        }
        server.start()
    }

    @After
    fun stopLoopback() {
        server.stop(0)
    }

    @Test
    fun `gemini posts generateContent with the key as a query parameter`() {
        val explanation = client().explain(
            geminiConfig(),
            sentence = "今日は店へ行きます。",
            surface = "店",
            reading = "みせ",
        )

        val request = lastRequest.toString(Charsets.UTF_8)
        assertTrue(request.contains("Fokus kata: 店 (みせ)"))
        assertTrue(request.contains("今日は店へ行きます。"))
        assertEquals(null, lastAuth)
        assertEquals("Hari ini aku ke toko.", explanation.translation)
        assertEquals(listOf("〜へ: penanda arah."), explanation.grammar)
    }

    @Test
    fun `openai posts chat completions with a bearer key and system prompt`() {
        val explanation = client().explain(
            openAiConfig(),
            sentence = "今日は店へ行きます。",
            surface = "",
            reading = "",
        )

        val request = lastRequest.toString(Charsets.UTF_8)
        assertTrue(request.contains("\"model\":\"gpt-4o-mini\""))
        assertTrue(request.contains("\"role\":\"system\""))
        assertEquals("Bearer sk-key", lastAuth)
        assertEquals("Hari ini aku ke toko.", explanation.translation)
    }

    @Test
    fun `prompt omits the focus line when no word is selected`() {
        val prompt = client().buildPrompt("今日は店へ行きます。", "", "", "Bahasa Indonesia")

        assertFalse(prompt.contains("Fokus kata"))
        assertTrue(prompt.contains("今日は店へ行きます。"))
    }

    @Test
    fun `parse explanation strips code fences and tolerates plain text`() {
        val fenced = AiTranslationClient.parseExplanation(
            "```json\n{\"translation\":\"A\",\"nuance\":\"B\",\"grammar\":[\"C\",\"D\"]}\n```",
        )
        assertEquals("A", fenced.translation)
        assertEquals(listOf("C", "D"), fenced.grammar)

        val plain = AiTranslationClient.parseExplanation("Terjemahan bebas tanpa JSON")
        assertEquals("Terjemahan bebas tanpa JSON", plain.translation)
        assertTrue(plain.grammar.isEmpty())
    }

    @Test
    fun `unconfigured or unknown providers are rejected before any request`() {
        try {
            client().explain(
                geminiConfig().copy(provider = "claude"),
                sentence = "s",
                surface = "",
                reading = "",
            )
            fail("Expected an unknown provider to fail")
        } catch (error: AiTranslationClient.AiClientException) {
            assertEquals(AiTranslationClient.CODE_BAD_RESPONSE, error.code)
        }
    }

    @Test
    fun `http and auth errors surface stable codes`() {
        server.stop(0)
        server = HttpServer.create(InetSocketAddress("127.0.0.1", 0), 0)
        port = server.address.port
        server.createContext("/") { exchange ->
            exchange.sendResponseHeaders(401, -1)
            exchange.close()
        }
        server.start()

        try {
            client().explain(
                openAiConfig(),
                sentence = "s",
                surface = "",
                reading = "",
            )
            fail("Expected 401 to be an auth error")
        } catch (error: AiTranslationClient.AiClientException) {
            assertEquals(AiTranslationClient.CODE_AUTH, error.code)
        }
    }
}

class AiCacheKeyTest {

    @Test
    fun `cache key is stable and distinguishes sentence, model and language`() {
        val base = AiCacheDb.cacheKey("文", "gemini-2.0-flash", "id")
        assertEquals(base, AiCacheDb.cacheKey("文", "gemini-2.0-flash", "id"))
        assertFalse(base == AiCacheDb.cacheKey("文2", "gemini-2.0-flash", "id"))
        assertFalse(base == AiCacheDb.cacheKey("文", "gpt-4o-mini", "id"))
        assertFalse(base == AiCacheDb.cacheKey("文", "gemini-2.0-flash", "en"))
        assertEquals(64, base.length)
    }

    @Test
    fun `grammar round-trips through the wire encoding`() {
        val encoded = AiCacheDb.encodeGrammar(listOf("〜へ: arah", "〜ます: sopan"))
        assertEquals(listOf("〜へ: arah", "〜ます: sopan"), AiCacheDb.decodeGrammar(encoded))
        assertTrue(AiCacheDb.decodeGrammar("").isEmpty())
        assertTrue(AiCacheDb.decodeGrammar("bukan json").isEmpty())
    }
}
