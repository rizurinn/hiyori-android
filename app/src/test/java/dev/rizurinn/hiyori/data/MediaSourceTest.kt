package dev.rizurinn.hiyori.data

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class MediaSourceTest {
    private fun source(
        uri: String,
        title: String = uri.substringAfterLast('/'),
        subtitleName: String? = null,
        subtitleUri: String? = null,
        positionMs: Long = 0L,
        durationMs: Long = 0L,
        updatedAt: Long = 0L,
    ) = MediaSource(
        uri = uri,
        title = title,
        subtitleName = subtitleName,
        subtitleUri = subtitleUri,
        positionMs = positionMs,
        durationMs = durationMs,
        updatedAt = updatedAt,
    )

    @Test
    fun `encode and decode round trip keeps every field`() {
        val original = listOf(
            source(
                uri = "content://media/episode-01.mp4",
                title = "Episode 01",
                subtitleName = "episode-01.ass",
                subtitleUri = "content://media/episode-01.ass",
                positionMs = 90_000L,
                durationMs = 1_440_000L,
                updatedAt = 1_000L,
            ),
            source(uri = "content://media/episode-02.mp4", title = "Episode 02", updatedAt = 500L),
        )

        val decoded = MediaSourceStore.decode(MediaSourceStore.encode(original))

        assertEquals(original, decoded)
    }

    @Test
    fun `decode tolerates empty missing and malformed payloads`() {
        assertEquals(emptyList<MediaSource>(), MediaSourceStore.decode(null))
        assertEquals(emptyList<MediaSource>(), MediaSourceStore.decode(""))
        assertEquals(emptyList<MediaSource>(), MediaSourceStore.decode("not json"))
        assertEquals(emptyList<MediaSource>(), MediaSourceStore.decode("[{\"title\":\"no uri\"}]"))
    }

    @Test
    fun `decode falls back to the file name and drops unknown keys`() {
        val decoded = MediaSourceStore.decode(
            """[{"uri":"content://media/lesson.mp4","title":"","positionMs":-50,"extra":"ignored"}]""",
        )

        assertEquals(1, decoded.size)
        assertEquals("lesson.mp4", decoded.first().title)
        assertEquals(0L, decoded.first().positionMs)
        assertNull(decoded.first().subtitleName)
    }

    @Test
    fun `upsert replaces the same uri and keeps newest first`() {
        val sources = listOf(
            source(uri = "a.mp4", updatedAt = 100L),
            source(uri = "b.mp4", updatedAt = 200L),
        )

        val result = MediaSourceStore.upsert(sources, source(uri = "a.mp4", title = "Renamed", updatedAt = 300L))

        assertEquals(2, result.size)
        assertEquals("a.mp4", result.first().uri)
        assertEquals("Renamed", result.first().title)
        assertEquals("b.mp4", result.last().uri)
    }

    @Test
    fun `upsert caps the library and keeps the freshest entries`() {
        val full = (1..MediaSourceStore.MAX_SOURCES).map { source(uri = "old-$it.mp4", updatedAt = it.toLong()) }

        val result = MediaSourceStore.upsert(full, source(uri = "newest.mp4", updatedAt = 9_999L))

        assertEquals(MediaSourceStore.MAX_SOURCES, result.size)
        assertEquals("newest.mp4", result.first().uri)
        assertFalse(result.any { it.uri == "old-1.mp4" })
    }

    @Test
    fun `touch updates progress and clamps negative positions`() {
        val sources = listOf(source(uri = "a.mp4", positionMs = 10L, durationMs = 1_000L, updatedAt = 1L))

        val advanced = MediaSourceStore.touch(sources, "a.mp4", positionMs = 500L, durationMs = 1_000L, now = 2L)
        assertEquals(500L, advanced.first().positionMs)
        assertEquals(1_000L, advanced.first().durationMs)
        assertEquals(2L, advanced.first().updatedAt)
        assertEquals(0.5f, advanced.first().progress, 0.0001f)

        val clamped = MediaSourceStore.touch(advanced, "a.mp4", positionMs = -20L, durationMs = 0L, now = 3L)
        assertEquals(0L, clamped.first().positionMs)
        assertEquals(1_000L, clamped.first().durationMs)
    }

    @Test
    fun `touch ignores unknown uris`() {
        val sources = listOf(source(uri = "a.mp4", updatedAt = 1L))

        assertEquals(sources, MediaSourceStore.touch(sources, "missing.mp4", 10L, 10L, 5L))
    }

    @Test
    fun `attachSubtitle records the track name of the open video`() {
        val sources = listOf(source(uri = "a.mp4", updatedAt = 1L))

        val attached = MediaSourceStore.attachSubtitle(sources, "a.mp4", "a.ass", 4L)
        assertEquals("a.ass", attached.first().subtitleName)
        assertTrue(attached.first().hasSubtitle)
        assertEquals(4L, attached.first().updatedAt)

        val cleared = MediaSourceStore.attachSubtitle(attached, "a.mp4", null, 6L)
        assertNull(cleared.first().subtitleName)
        assertFalse(cleared.first().hasSubtitle)
    }

    @Test
    fun `progress stays inside zero and one`() {
        assertEquals(1f, source(uri = "a.mp4", positionMs = 5_000L, durationMs = 1_000L).progress, 0.0001f)
        assertEquals(0f, source(uri = "a.mp4", positionMs = 5_000L, durationMs = 0L).progress, 0.0001f)
    }

    @Test
    fun `remove drops only the matching uri`() {
        val sources = listOf(source(uri = "a.mp4", updatedAt = 2L), source(uri = "b.mp4", updatedAt = 1L))

        val result = MediaSourceStore.remove(sources, "a.mp4")

        assertEquals(listOf("b.mp4"), result.map { it.uri })
    }

    @Test
    fun `payload exposes the fields the dart library reads`() {
        val payload = source(
            uri = "a.mp4",
            title = "a.mp4",
            subtitleName = "a.ass",
            positionMs = 250L,
            durationMs = 1_000L,
            updatedAt = 7L,
        ).toPayload()

        assertEquals("a.mp4", payload["uri"])
        assertEquals(0.25, payload["progress"])
        assertEquals(true, payload["hasSubtitle"])
        assertEquals(1_000L, payload["durationMs"])
        assertEquals(7L, payload["updatedAt"])
    }

    @Test
    fun `decode treats json null and literal null-string as no subtitle`() {
        // JSONObject.optString returns the literal "null" for JSON nulls; that
        // used to make every library card show "Video + subtitle · null".
        val decoded = MediaSourceStore.decode(
            """[{"uri":"a.mp4","subtitleName":null,"subtitleUri":null},""" +
                """{"uri":"b.mp4","subtitleName":"null","subtitleUri":"null"},""" +
                """{"uri":"c.mp4","subtitleName":" real.ass "}]""",
        )

        assertNull(decoded[0].subtitleName)
        assertFalse(decoded[0].hasSubtitle)
        assertNull(decoded[1].subtitleName)
        assertFalse(decoded[1].hasSubtitle)
        assertEquals("real.ass", decoded[2].subtitleName)
        assertTrue(decoded[2].hasSubtitle)
    }

    @Test
    fun `payload never sends the literal null subtitle name`() {
        val payload = MediaSourceStore.decode(
            """[{"uri":"a.mp4","subtitleName":null,"subtitleUri":null}]""",
        ).single().toPayload()

        assertNull(payload["subtitleName"])
        assertNull(payload["subtitleUri"])
        assertEquals(false, payload["hasSubtitle"])
    }

    @Test
    fun `attachSubtitle with a null literal clears the track`() {
        val attached = MediaSourceStore.attachSubtitle(
            listOf(source(uri = "a.mp4", updatedAt = 1L)),
            "a.mp4",
            "null",
            2L,
        )

        assertNull(attached.single().subtitleName)
        assertFalse(attached.single().hasSubtitle)
    }

    @Test
    fun `durable subtitle path round trips across app restart reload`() {
        // Regression: a SAF picker grant alone dies after restart; the durable
        // copy in filesDir/subtitles must be persisted on the MediaSource.
        val durablePath = "/data/user/0/dev.rizurinn.hiyori/files/subtitles/1a2b_episode-01.ass"
        val attached = MediaSourceStore.attachSubtitle(
            listOf(source(uri = "content://media/episode-01.mp4", updatedAt = 1L)),
            "content://media/episode-01.mp4",
            "episode-01.ass",
            2L,
            subtitleUri = "content://media/episode-01.ass",
            subtitlePath = durablePath,
        )

        // encode/decode is exactly what LocalStore does across process death.
        val reloaded = MediaSourceStore.decode(MediaSourceStore.encode(attached)).single()

        assertEquals("episode-01.ass", reloaded.subtitleName)
        assertEquals("content://media/episode-01.ass", reloaded.subtitleUri)
        assertEquals(durablePath, reloaded.subtitlePath)
        assertEquals(durablePath, reloaded.toPayload()["subtitlePath"])
        assertEquals(true, reloaded.toPayload()["hasSubtitle"])
    }

    @Test
    fun `attachSubtitle with a null literal clears the durable path too`() {
        val attached = MediaSourceStore.attachSubtitle(
            listOf(
                source(
                    uri = "a.mp4",
                    subtitleName = "a.ass",
                    subtitleUri = "content://a.ass",
                    updatedAt = 1L,
                ).copy(subtitlePath = "/files/subtitles/x_a.ass"),
            ),
            "a.mp4",
            "null",
            2L,
        )

        assertNull(attached.single().subtitleName)
        assertNull(attached.single().subtitlePath)
    }
}
