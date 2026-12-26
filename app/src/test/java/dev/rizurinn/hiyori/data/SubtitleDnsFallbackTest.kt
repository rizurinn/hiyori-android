package dev.rizurinn.hiyori.data

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class SubtitleDnsFallbackTest {

    @Test
    fun `parses cloudflare dns-json A records`() {
        val body = """
            {"Status":0,"Answer":[
                {"name":"jimaku.cc","type":1,"TTL":300,"data":"104.21.6.10"},
                {"name":"jimaku.cc","type":28,"TTL":300,"data":"2606:4700:3035::6815:60a"},
                {"name":"jimaku.cc","type":1,"TTL":300,"data":"104.21.6.11"}
            ]}
        """.trimIndent()
        assertEquals(
            listOf("104.21.6.10", "104.21.6.11"),
            SubtitleDnsFallback.parseDohAnswer(body),
        )
    }

    @Test
    fun `parses google resolve answer and tolerates malformed json`() {
        val google = """{"Status":0,"Answer":[{"name":"subtitles.ajatt.top","type":1,"data":"172.67.135.4"}]}"""
        assertEquals(listOf("172.67.135.4"), SubtitleDnsFallback.parseDohAnswer(google))
        assertTrue(SubtitleDnsFallback.parseDohAnswer("not json at all").isEmpty())
        assertTrue(SubtitleDnsFallback.parseDohAnswer("""{"Status":3}""").isEmpty())
    }

    @Test
    fun `rejects non-quad or out-of-range data`() {
        assertEquals(
            emptyList<String>(),
            SubtitleDnsFallback.parseDohAnswer(
                """{"Answer":[{"type":1,"data":"999.1.1.1"},{"type":1,"data":"example"}]}""",
            ),
        )
    }

    @Test
    fun `resolves over DoH when system DNS fails and caches the answer`() {
        var fetches = 0
        var systemCalls = 0
        val clock = arrayOf(0L)
        val fallback = SubtitleDnsFallback(
            fetchJson = { url ->
                fetches++
                assertTrue(url.startsWith("https://cloudflare-dns.com/dns-query"))
                """{"Answer":[{"type":1,"data":"203.0.113.7"}]}"""
            },
            clockMs = { clock[0] },
            systemResolve = { host ->
                systemCalls++
                null
            },
        )
        assertEquals("203.0.113.7", fallback.resolve("jimaku.cc"))
        assertEquals("203.0.113.7", fallback.resolve("jimaku.cc"))
        assertEquals(1, fetches) // second call served from the 5-minute cache
        assertEquals(0, systemCalls) // DoH answered first; system resolver untouched
    }

    @Test
    fun `falls back to the system resolver when every DoH endpoint fails`() {
        val fallback = SubtitleDnsFallback(
            fetchJson = { _ -> throw java.net.SocketTimeoutException("doh down") },
            clockMs = { 0L },
            systemResolve = { _ -> java.net.InetAddress.getByName("127.0.0.1") },
        )
        assertEquals("127.0.0.1", fallback.resolve("subtitles.ajatt.top"))
    }

    @Test
    fun `returns null when both DoH and system resolution fail`() {
        val fallback = SubtitleDnsFallback(
            fetchJson = { _ -> throw java.io.IOException("offline") },
            clockMs = { 0L },
            systemResolve = { _ -> null },
        )
        assertNull(fallback.resolve("jimaku.cc"))
        assertNull(fallback.resolve(""))
    }

    @Test
    fun `stale cache entries expire and system resolver takes over again`() {
        val clock = arrayOf(0L)
        var fetches = 0
        val fallback = SubtitleDnsFallback(
            fetchJson = { _ ->
                fetches++
                throw java.io.IOException("doh down")
            },
            clockMs = { clock[0] },
            systemResolve = { _ -> java.net.InetAddress.getByName("198.51.100.2") },
        )
        assertEquals("198.51.100.2", fallback.resolve("jimaku.cc"))
        clock[0] = SubtitleDnsFallback.CACHE_TTL_MS + 1
        // A stale entry is not trusted: DoH is retried (both endpoints fail), system answers again.
        assertEquals("198.51.100.2", fallback.resolve("jimaku.cc"))
        assertEquals(4, fetches) // 2 endpoints tried per resolution (both fail here)
    }
}
