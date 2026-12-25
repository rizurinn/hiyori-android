package dev.rizurinn.hiyori.data

import com.sun.net.httpserver.HttpExchange
import com.sun.net.httpserver.HttpServer
import java.net.InetSocketAddress
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Before
import org.junit.Test

/**
 * Regression tests for Kitsunekko parsing. The live directory listing wraps
 * every label in `<strong>` inside the anchor, so the old `<a href>text</a>`
 * regex matched 2 links out of 2611 and the online subtitle search always came
 * back empty. The fixtures below are trimmed copies of the real markup served
 * by https://kitsunekko.net/dirlist.php?dir=subtitles%2Fjapanese%2F.
 */
class KitsunekkoParsingTest {

    private lateinit var server: HttpServer
    private var port: Int = 0
    private val routes = mutableMapOf<String, String>()

    private val listingHtml = """
        <html><body>
        <a href="/">kitsunekko.net</a>
        <a href="/dirlist.php?dir=subtitles%2Fjapanese%2F">Japanese subtitles</a>
        <a href='/dirlist.php?dir=subtitles/japanese/&amp;sort=name&amp;order=desc'>Name</a>
        <a href='/dirlist.php?dir=subtitles/japanese/&amp;sort=date&amp;order=desc'>Date</a>
        <table>
        <tr><td colspan="2"><a href="/dirlist.php?dir=subtitles%2Fjapanese%2FSpy+x+Family+Part+2+%2F" class=""><strong>Spy x Family Part 2 </strong> </a></td> <td class="tdright" title="Dec 30 2022 05:57:12 AM" > 3&nbsp;years </td></tr>
        <tr><td colspan="2"><a href="/dirlist.php?dir=subtitles%2Fjapanese%2FFrieren%2F" class=""><strong>Sousou no Frieren </strong> </a></td> <td class="tdright" title="Dec 30 2022 05:57:12 AM" > 2&nbsp;years </td></tr>
        <tr><td colspan="2"><a href="/dirlist.php?dir=subtitles%2Fjapanese%2F.3-gatsu+no+Lion%2F" class=""></a></td> <td class="tdright" title="Jan 01 2023 08:00:00 AM" > 1&nbsp;year </td></tr>
        </table>
        </body></html>
    """.trimIndent()

    private val directoryHtml = """
        <html><body>
        <a href="/">kitsunekko.net</a>
        <a href="/dirlist.php?dir=subtitles%2Fjapanese%2F">Japanese subtitles</a>
        <a href="/dirlist.php?dir=subtitles%2Fjapanese%2FSpy+x+Family+Part+2+%2F">Spy x Family Part 2</a>
        <table>
        <tr><td><a href="subtitles/japanese/Spy x Family Part 2 /SPY x FAMILY - 13 (TVQ) [jpn].srt" class=""><strong>SPY x FAMILY - 13 (TVQ) [jpn].srt</strong> </a></td> <td class="tdleft" title="27174" > 27&nbsp;KB </td> <td class="tdright" title="Oct 09 2022 08:01:49 AM" > 4&nbsp;years </td></tr>
        <tr><td><a href="subtitles/japanese/Spy x Family Part 2 /Batch [jpn].ass" class=""><strong>Batch [jpn].ass</strong> </a></td> <td class="tdleft" title="1000" > 1&nbsp;KB </td> <td class="tdright" title="Oct 09 2022 08:01:49 AM" > 4&nbsp;years </td></tr>
        <tr><td><a href="subtitles/japanese/Spy x Family Part 2 /pack.zip" class=""><strong>pack.zip</strong> </a></td> <td class="tdleft" title="900000" > 900&nbsp;KB </td> <td class="tdright" title="Oct 09 2022 08:01:49 AM" > 4&nbsp;years </td></tr>
        <tr><td><a href="subtitles/japanese/Spy x Family Part 2 /cover.jpg" class=""><strong>cover.jpg</strong> </a></td> <td class="tdleft" title="100" > 100&nbsp;B </td> <td class="tdright" title="Oct 09 2022 08:01:49 AM" > 4&nbsp;years </td></tr>
        </table>
        </body></html>
    """.trimIndent()

    @Before
    fun startLoopback() {
        server = HttpServer.create(InetSocketAddress("127.0.0.1", 0), 0)
        port = server.address.port
        server.createContext("/") { exchange -> respond(exchange) }
        server.start()
    }

    @After
    fun stopLoopback() {
        server.stop(0)
    }

    private fun respond(exchange: HttpExchange) {
        val path = exchange.requestURI.rawPath
        val body = routes[path]
        if (body == null) {
            exchange.sendResponseHeaders(404, -1)
            exchange.close()
            return
        }
        val bytes = body.toByteArray(Charsets.UTF_8)
        exchange.responseHeaders.add("Content-Type", "text/html; charset=utf-8")
        exchange.sendResponseHeaders(200, bytes.size.toLong())
        exchange.responseBody.use { it.write(bytes) }
        exchange.close()
    }

    private fun client(): SubtitleWebClient = SubtitleWebClient(
        jimakuApiKey = null,
        kitsunekkoBaseUrl = "http://127.0.0.1:$port/dirlist.php?dir=subtitles%2Fjapanese%2F",
    )

    // --- Search -------------------------------------------------------------

    @Test
    fun `finds titles whose anchor label is wrapped in strong`() {
        routes["/dirlist.php"] = listingHtml

        val hits = client().searchKitsunekko("Spy x Family")

        assertEquals(1, hits.size)
        val hit = hits.single()
        assertEquals("kitsunekko", hit.source)
        assertEquals("Spy x Family Part 2", hit.entryName)
        assertEquals("Spy x Family Part 2", hit.fileName)
        assertEquals("ja", hit.language)
        // Directory rows keep a bare name (no extension) so the sheet renders
        // the expand chevron instead of a download button.
        assertEquals("sub", hit.formatForTest())
        assertTrue(hit.url, hit.url.startsWith("http://127.0.0.1:$port/dirlist.php?dir="))
    }

    @Test
    fun `sort links, the root link and the listing link are not results`() {
        routes["/dirlist.php"] = listingHtml

        // "Name"/"Date" are the sort anchors; "Japanese subtitles" is the
        // listing itself. None of them is a title directory.
        assertTrue(client().searchKitsunekko("Name").isEmpty())
        assertTrue(client().searchKitsunekko("Date").isEmpty())
        assertTrue(client().searchKitsunekko("Japanese subtitles").isEmpty())
    }

    @Test
    fun `leading-dot titles are found without the dot`() {
        routes["/dirlist.php"] = listingHtml

        val hits = client().searchKitsunekko("3-gatsu")

        assertEquals(1, hits.size)
        assertEquals(".3-gatsu no Lion", hits.single().entryName)
    }

    @Test
    fun `search is case- and space-insensitive like before`() {
        routes["/dirlist.php"] = listingHtml

        assertEquals(1, client().searchKitsunekko("fr ieren").size)
        assertEquals(1, client().searchKitsunekko("FRIEREN").size)
    }

    // --- Directory page -----------------------------------------------------

    @Test
    fun `directory page yields encoded file urls for files with spaces`() {
        routes["/dirlist.php"] = listingHtml
        val hit = client().searchKitsunekko("Spy x Family").single()
        // The directory page is the same dirlist.php endpoint with the title's
        // dir query, so the route body is swapped for the second call.
        routes["/dirlist.php"] = directoryHtml

        val files = client().kitsunekkoFiles(hit)

        // .srt + .ass + .zip survive, cover.jpg and the nav rows do not.
        assertEquals(3, files.size)
        val srt = files.first { it.fileName.endsWith(".srt") }
        assertEquals("SPY x FAMILY - 13 (TVQ) [jpn].srt", srt.fileName)
        assertFalse(srt.url, srt.url.contains(" "))
        assertTrue(srt.url, srt.url.contains("Spy%20x%20Family%20Part%202%20"))
        assertTrue(srt.url, srt.url.contains("%5Bjpn%5D.srt"))
        assertTrue(srt.url, srt.url.startsWith("http://127.0.0.1:$port/subtitles/japanese/"))
        assertEquals("Spy x Family Part 2", srt.entryName)
        assertFalse(srt.isArchive)

        val zip = files.first { it.fileName == "pack.zip" }
        assertTrue(zip.isArchive)
        assertTrue(zip.url.endsWith("/pack.zip"))
    }

    @Test
    fun `kitsunekko file hits are filtered to subtitle extensions`() {
        routes["/dirlist.php"] = listingHtml
        val hit = client().searchKitsunekko("Spy x Family").single()
        routes["/dirlist.php"] = directoryHtml

        val files = client().kitsunekkoFiles(hit)

        assertTrue(files.none { it.fileName.endsWith(".jpg") })
        assertTrue(files.all {
            it.fileName.endsWith(".srt") || it.fileName.endsWith(".ass") || it.fileName.endsWith(".zip")
        })
    }

    // --- URL building -------------------------------------------------------

    @Test
    fun `relative hrefs with raw spaces are percent-encoded, absolute ones untouched`() {
        val page = "https://kitsunekko.net/dirlist.php?dir=subtitles%2Fjapanese%2F"

        assertEquals(
            "https://kitsunekko.net/subtitles/japanese/Spy%20x%20Family%20Part%202%20/A%20%5Bjpn%5D.srt",
            SubtitleWebClient.resolveUrl(page, "subtitles/japanese/Spy x Family Part 2 /A [jpn].srt"),
        )
        assertEquals(
            "https://kitsunekko.net/dirlist.php?dir=subtitles%2Fjapanese%2FSpy+x+Family+%2F",
            SubtitleWebClient.resolveUrl(page, "/dirlist.php?dir=subtitles%2Fjapanese%2FSpy+x+Family+%2F"),
        )
        assertEquals(
            "https://cdn.example.com/ep%201.ass",
            SubtitleWebClient.resolveUrl(page, "https://cdn.example.com/ep%201.ass"),
        )
    }

    // --- Live smoke (opt-in) ------------------------------------------------

    @Test
    fun `live kitsunekko search and directory listing return hits`() {
        assumeTrue(
            "set HIYORI_LIVE_TESTS=1 to hit kitsunekko.net",
            System.getenv("HIYORI_LIVE_TESTS") == "1",
        )

        val live = SubtitleWebClient(jimakuApiKey = null, readTimeoutMs = 20_000)
        val hits = live.searchKitsunekko("Spy x Family")

        assertTrue("expected live Kitsunekko title hits, got none", hits.isNotEmpty())
        val files = live.kitsunekkoFiles(hits.first())
        assertTrue("expected live files inside '${hits.first().entryName}'", files.isNotEmpty())
    }

    private fun SubtitleHit.formatForTest(): String =
        if (fileName.contains('.')) fileName.substringAfterLast('.').lowercase() else "sub"
}
