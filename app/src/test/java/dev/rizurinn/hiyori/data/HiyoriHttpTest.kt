package dev.rizurinn.hiyori.data

import com.sun.net.httpserver.HttpServer
import java.net.InetSocketAddress
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Test

class HiyoriHttpTest {

    private lateinit var server: HttpServer
    private var port: Int = 0
    private var lastMethod = ""
    private var lastUserAgent: String? = null
    private var lastAuth: String? = null
    private var lastAccept: String? = null
    private var lastBody = ""

    @Before
    fun start() {
        server = HttpServer.create(InetSocketAddress("127.0.0.1", 0), 0)
        port = server.address.port
        server.createContext("/") { exchange ->
            lastMethod = exchange.requestMethod
            lastUserAgent = exchange.requestHeaders.getFirst("User-Agent")
            lastAuth = exchange.requestHeaders.getFirst("Authorization")
            lastAccept = exchange.requestHeaders.getFirst("Accept")
            lastBody = exchange.requestBody.readBytes().toString(Charsets.UTF_8)
            val response = "ok:$lastMethod".toByteArray()
            exchange.sendResponseHeaders(200, response.size.toLong())
            exchange.responseBody.use { it.write(response) }
        }
        server.start()
    }

    @After
    fun stop() {
        server.stop(0)
    }

    @Test
    fun getUsesConfiguredTimeoutHeadersAndUserAgent() {
        val http = HiyoriHttp(1_234, 5_678, "TestAgent/1.0")
        val connection = http.open(
            "http://127.0.0.1:$port/get",
            headers = mapOf("Accept" to "application/json", "Authorization" to "Bearer k"),
        )
        try {
            assertEquals(1_234, connection.connectTimeout)
            assertEquals(5_678, connection.readTimeout)
            assertEquals("GET", connection.requestMethod)
            assertEquals(200, connection.responseCode)
            assertEquals("ok:GET", http.readText(connection))
        } finally {
            connection.disconnect()
        }
        assertEquals("TestAgent/1.0", lastUserAgent)
        assertEquals("Bearer k", lastAuth)
        assertEquals("application/json", lastAccept)
    }

    @Test
    fun postWritesUtf8Body() {
        val http = HiyoriHttp(1_000, 2_000)
        val connection = http.open("http://127.0.0.1:$port/post", method = "POST").apply {
            doOutput = true
        }
        try {
            http.writeText(connection, "{\"teks\":\"日本語\"}")
            assertEquals(200, connection.responseCode)
            assertEquals("ok:POST", http.readText(connection))
        } finally {
            connection.disconnect()
        }
        assertEquals("POST", lastMethod)
        assertEquals("{\"teks\":\"日本語\"}", lastBody)
    }
}
