package dev.rizurinn.hiyori.data

import com.sun.net.httpserver.HttpExchange
import com.sun.net.httpserver.HttpServer
import java.io.File
import java.net.InetSocketAddress
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Before
import org.junit.Test

class SubtitleWebClientTest {

    private lateinit var server: HttpServer
    private var port: Int = 0
    private val requests = mutableListOf<String>()
    private val routes = mutableMapOf<String, (HttpExchange) -> Unit>()

    private fun route(path: String, block: (HttpExchange) -> Unit) {
        routes[path] = block
    }

    @Before
    fun startLoopback() {
        server = HttpServer.create(InetSocketAddress("127.0.0.1", 0), 0)
        port = server.address.port
        server.createContext("/") { exchange ->
            requests += exchange.requestURI.toString()
            val handler = routes[exchange.requestURI.rawPath]
            if (handler == null) {
                exchange.sendResponseHeaders(404, -1)
                exchange.close()
            } else {
                try {
                    handler(exchange)
                } finally {
                    exchange.close()
                }
            }
        }
        server.start()
    }

    @After
    fun stopLoopback() {
        server.stop(0)
    }

    private fun client(apiKey: String? = null, readTimeoutMs: Int = 5_000): SubtitleWebClient =
        SubtitleWebClient(
            jimakuApiKey = apiKey,
            connectTimeoutMs = 2_000,
            readTimeoutMs = readTimeoutMs,
            jimakuBaseUrl = "http://127.0.0.1:$port",
        )

    private fun respond(exchange: HttpExchange, status: Int, body: ByteArray, contentType: String = "text/plain") {
        exchange.responseHeaders.add("Content-Type", contentType)
        exchange.sendResponseHeaders(status, body.size.toLong())
        exchange.responseBody.use { it.write(body) }
    }

    private fun respond(exchange: HttpExchange, status: Int, body: String) =
        respond(exchange, status, body.toByteArray(Charsets.UTF_8), "text/html; charset=utf-8")

    // --- Jimaku search + file fetch ---------------------------------------

    @Test
    fun `searches jimaku entries and flattens file lists with the api key header`() {
        var searchAuth: String? = null
        var filesAuth: String? = null
        route("/api/entries/search") { exchange ->
            searchAuth = exchange.requestHeaders.getFirst("Authorization")
            respond(exchange, 200, """[{"id":1,"japanese_name":"スパイファミリー"}]""")
        }
        route("/api/entries/1/files") { exchange ->
            filesAuth = exchange.requestHeaders.getFirst("Authorization")
            respond(
                exchange,
                200,
                """[{"name":"[SubsPlease] Spy x Family - 01 (1080p) [JP].ass","url":"http://127.0.0.1:$port/files/ep1.ass"},
                    {"name":"readme.txt","url":"http://127.0.0.1:$port/files/readme.txt"}]""",
            )
        }

        val hits = client(apiKey = "jmk-test-key").searchJimaku("スパイファミリー")

        assertEquals("jmk-test-key", searchAuth)
        assertEquals("jmk-test-key", filesAuth)
        assertEquals(1, hits.size)
        val hit = hits.single()
        assertEquals("jimaku", hit.source)
        assertEquals("スパイファミリー", hit.entryName)
        assertTrue(hit.fileName.endsWith(".ass"))
        assertFalse(hit.isArchive)
        assertEquals("ja", hit.language)
        assertTrue(hit.url.endsWith("/files/ep1.ass"))
        assertTrue(hit.isJapanese)
    }

    @Test
    fun `jimaku query forwards episode and reports quota failures`() {
        route("/api/entries/search") { respond(it, 200, """[{"id":7,"name":"TV"}]""") }
        route("/api/entries/7/files") { respond(it, 429, "") }
        val error = runCatching { client("test").searchJimaku("TV", 2) }.exceptionOrNull()
        assertTrue(requests.contains("/api/entries/7/files?episode=2"))
        assertTrue(error is SubtitleWebException && error.message.orEmpty().contains("429"))
    }

    // --- Malformed payloads -------------------------------------------------

    @Test
    fun `wraps malformed jimaku json as a bad response`() {
        route("/api/entries/search") { respond(it, 200, "{definitely not json") }

        try {
            client().searchJimaku("test")
            fail("Expected malformed JSON to be wrapped")
        } catch (error: SubtitleWebException) {
            assertEquals(SubtitleWebClient.CODE_BAD_RESPONSE, error.code)
        }
    }

    @Test
    fun `jimaku entries without an id are skipped`() {
        route("/api/entries/search") {
            respond(it, 200, """[{"japanese_name":"no id here"},{"id":0},{"id":2,"english_name":"Broken"}]""")
        }
        route("/api/entries/2/files") { respond(it, 200, "not json") }

        // Entry 2 exists but its file list is malformed: nothing survives, no crash.
        assertTrue(client().searchJimaku("Broken").isEmpty())
    }

    // --- Timeout handling ----------------------------------------------------

    @Test
    fun `surfaces a timeout code when the provider hangs`() {
        route("/api/entries/search") {
            Thread.sleep(4_000)
            respond(it, 200, "[]")
        }

        try {
            client(readTimeoutMs = 500).searchJimaku("slow")
            fail("Expected a timeout")
        } catch (error: SubtitleWebException) {
            assertEquals(SubtitleWebClient.CODE_TIMEOUT, error.code)
        }
    }

    // --- Download ------------------------------------------------------------

    @Test
    fun `download streams the subtitle into the target directory`() {
        route("/files/ep1.ass") { exchange ->
            assertNull(exchange.requestHeaders.getFirst("Authorization"))
            respond(
                exchange,
                200,
                "[Script Info]\nTitle: test\n".toByteArray(Charsets.UTF_8),
                "application/octet-stream",
            )
        }
        val hit = SubtitleHit(
            source = "jimaku",
            entryName = "Test",
            fileName = "ep1.ass",
            url = "http://127.0.0.1:$port/files/ep1.ass",
            isArchive = false,
            language = "ja",
        )
        val directory = File(System.getProperty("java.io.tmpdir"), "hiyori-dl-${System.nanoTime()}")

        val downloaded = client().download(hit, directory)

        assertTrue(downloaded.file.isFile)
        assertTrue(downloaded.file.readText().contains("Title: test"))
        assertEquals(hit, downloaded.hit)
        directory.deleteRecursively()
    }

    @Test
    fun `download rejects a body larger than the 20 mb cap via declared length`() {
        route("/files/huge.ass") { exchange ->
            exchange.responseHeaders.add("Content-Type", "application/octet-stream")
            exchange.sendResponseHeaders(200, SubtitleWebClient.MAX_DOWNLOAD_BYTES + 1)
            // Closing early drops headers that were not flushed, and the client would see no answer at all.
            exchange.responseBody.use { it.write(ByteArray(1024)); it.flush() }
        }
        val hit = SubtitleHit(
            source = "jimaku",
            entryName = "Test",
            fileName = "huge.ass",
            url = "http://127.0.0.1:$port/files/huge.ass",
            isArchive = false,
            language = "ja",
        )
        val directory = File(System.getProperty("java.io.tmpdir"), "hiyori-dl-${System.nanoTime()}")

        try {
            client().download(hit, directory)
            fail("Expected the declared size cap to reject the download")
        } catch (error: SubtitleWebException) {
            assertEquals(SubtitleWebClient.CODE_TOO_LARGE, error.code)
        }
        directory.deleteRecursively()
    }

    @Test
    fun `download rejects an empty body as a bad response`() {
        route("/files/empty.ass") { exchange ->
            exchange.responseHeaders.add("Content-Type", "application/octet-stream")
            exchange.sendResponseHeaders(200, -1)
        }
        val hit = SubtitleHit(
            source = "jimaku",
            entryName = "Test",
            fileName = "empty.ass",
            url = "http://127.0.0.1:$port/files/empty.ass",
            isArchive = false,
            language = "ja",
        )
        val directory = File(System.getProperty("java.io.tmpdir"), "hiyori-dl-${System.nanoTime()}")

        try {
            client().download(hit, directory)
            fail("Expected an empty body to be rejected")
        } catch (error: SubtitleWebException) {
            assertEquals(SubtitleWebClient.CODE_BAD_RESPONSE, error.code)
        }
        directory.deleteRecursively()
    }

    // --- Archive extraction ---------------------------------------------------

    @Test
    fun `extracts only subtitle entries from a zip and deletes the archive`() {
        val directory = File(System.getProperty("java.io.tmpdir"), "hiyori-zip-${System.nanoTime()}")
        directory.mkdirs()
        val archive = File(directory, "pack.zip")
        java.util.zip.ZipOutputStream(archive.outputStream().buffered()).use { zip ->
            zip.putNextEntry(java.util.zip.ZipEntry("pack/ep1.ass"))
            zip.write("[Events]".toByteArray())
            zip.closeEntry()
            zip.putNextEntry(java.util.zip.ZipEntry("pack/cover.png"))
            zip.write(ByteArray(64))
            zip.closeEntry()
            zip.putNextEntry(java.util.zip.ZipEntry("pack/ep2.srt"))
            zip.write("1\n00:00:01,000 --> 00:00:02,000\nこんにちは\n".toByteArray())
            zip.closeEntry()
        }

        val extracted = client().extractSubtitles(archive, directory)

        assertEquals(2, extracted.size)
        assertTrue(extracted.none { it.name.endsWith(".png") })
        assertTrue(extracted.any { it.name.endsWith(".ass") })
        assertTrue(extracted.any { it.name.endsWith(".srt") })
        assertFalse(archive.exists())
        directory.deleteRecursively()
    }

    @Test fun `zip expansion is bounded and abandoned packs are removed`() {
        val dir = java.nio.file.Files.createTempDirectory("hiyori-pack").toFile()
        try {
            val archive = File(dir,"season.zip")
            java.util.zip.ZipOutputStream(archive.outputStream()).use { zip ->
                repeat(2) { ep ->
                    zip.putNextEntry(java.util.zip.ZipEntry("ep$ep.srt"))
                    zip.write(ByteArray(11 * 1024 * 1024))
                    zip.closeEntry()
                }
            }
            val failure = runCatching { client().extractSubtitles(archive, dir) }.exceptionOrNull()
            assertTrue(failure is SubtitleWebException && failure.code == SubtitleWebClient.CODE_TOO_LARGE)
            assertTrue(dir.listFiles()!!.isEmpty())
        } finally { dir.deleteRecursively() }
    }

    @Test
    fun `unique file names never overwrite earlier downloads`() {
        val directory = File(System.getProperty("java.io.tmpdir"), "hiyori-uniq-${System.nanoTime()}")
        directory.mkdirs()
        val first = SubtitleWebClient.uniqueFile(directory, "ep1.ass")
        first.writeText("a")
        val second = SubtitleWebClient.uniqueFile(directory, "ep1.ass")
        val nasty = SubtitleWebClient.uniqueFile(directory, "../../evil:name*.ass")

        assertEquals("ep1.ass", first.name)
        assertEquals("ep1-1.ass", second.name)
        assertFalse(nasty.name.contains('/'))
        directory.deleteRecursively()
    }
}
