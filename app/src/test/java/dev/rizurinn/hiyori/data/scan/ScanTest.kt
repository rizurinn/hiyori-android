package dev.rizurinn.hiyori.data.scan

import dev.rizurinn.hiyori.data.MediaSource
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class ScanTest {
    private fun video(name: String, folder: String = "primary:Anime", size: Long = 100, duration: Long = 1_400_000, gallery: Boolean = false) =
        ScannedVideo("content://scan/$folder/$name", name, "$folder/$name", size, duration, gallery)

    @Test
    fun `subtitle of the same episode is picked by name`() {
        val video = "[SubsPlease] Sousou no Frieren - 02 (1080p) [ABCD1234].mkv"
        fun pick(vararg names: String) = SubtitleMatcher.pick(video, names.toList())
        val exact = "[SubsPlease] Sousou no Frieren - 02 (1080p) [ABCD1234].ass"
        assertEquals(exact, pick("Sousou no Frieren - 02.srt", exact))
        assertEquals("Sousou no Frieren S01E02.ja.srt", pick("Sousou no Frieren S01E01.ja.srt", "Sousou no Frieren S01E02.ja.srt"))
        assertEquals("Sousou.no.Frieren.E02.WEB-DL.x264.vtt", pick("Sousou.no.Frieren.E02.WEB-DL.x264.vtt"))
        assertEquals("02.srt", pick("01.srt", "02.srt", "12.srt"))
        assertNull(pick("Sousou no Frieren - 12.srt", "Sousou no Frieren S02E02.srt", "Another Show - 02.srt", "cover.jpg"))
    }

    @Test
    fun `japanese is preferred and other languages are left alone`() {
        assertEquals("Show 01.ja.srt", SubtitleMatcher.pick("Show 01.mkv", listOf("Show 01.en.srt", "Show 01.srt", "Show 01.ja.srt")))
        assertNull(SubtitleMatcher.pick("Show 01.mkv", listOf("Show 01.en.srt", "Show 01.[Indonesian].ass")))
        // The language word can be part of the title itself.
        assertEquals("Oshi no Ko.srt", SubtitleMatcher.pick("Oshi no Ko.mkv", listOf("Oshi no Ko.srt")))
        assertEquals("Kimi no Id.srt", SubtitleMatcher.pick("Kimi no Id.mp4", listOf("Kimi no Id.srt")))
        assertEquals("映画.ass", SubtitleMatcher.pick("映画.mkv", listOf("映画.ass")))
    }

    @Test
    fun `filters keep clips, keywords and folders out without looking at case`() {
        val settings = ScanSettings(
            folders = listOf("content://tree"),
            excludedFolders = listOf("primary:Anime/Sample"),
            keywords = listOf("NCOP"),
        )
        assertTrue(settings.allows(video("01.mkv")))
        assertFalse(settings.allows(video("01.mkv", duration = 59_999)))
        assertTrue("unknown length stays", settings.allows(video("01.mkv", duration = 0)))
        assertFalse(settings.allows(video("Show ncop1.mkv")))
        assertFalse(settings.allows(video("01.mkv", folder = "primary:anime/sample/deep")))
        assertTrue(settings.allows(video("01.mkv", folder = "primary:Anime/Samples")))
        assertFalse(settings.allows(video("01.mkv", gallery = true)))
        assertTrue(settings.copy(gallery = true).allows(video("01.mkv", gallery = true)))
        assertEquals(settings, ScanSettings.fromJson(settings.toJson()))
        assertEquals(ScanSettings(), ScanSettings.fromJson("rusak"))
    }

    @Test
    fun `typescript is not a video but a recording is`() {
        assertFalse(ScanLibrary.isVideo("index.d.ts", "video/mp2ts", 4_000))
        assertFalse(ScanLibrary.isVideo("bundle.d.ts", "video/mp2ts", 3_000_000))
        assertFalse(ScanLibrary.isVideo("main.TS", "video/mp2ts", 90_000))
        assertTrue(ScanLibrary.isVideo("NHK 2026-12-20.ts", "video/mp2ts", 900_000_000))
        assertTrue(ScanLibrary.isVideo("01.mkv", "application/octet-stream", 0))
        assertTrue(ScanLibrary.isVideo("klip.3gp", "video/3gpp", 10))
        assertFalse(ScanLibrary.isVideo("01.srt", "application/x-subrip", 10))
    }

    @Test
    fun `one file found twice is listed once but equal names in two folders are not`() {
        val folder = video("01.mkv", size = 10)
        val gallery = video("01.mkv", folder = "x", size = 10, gallery = true)
        val other = video("01.mkv", folder = "primary:Other", size = 11)
        assertEquals(listOf(folder, other), ScanLibrary.distinct(listOf(folder, gallery, other)))
    }

    @Test
    fun `an opened video keeps its entry and a lost one is found again`() {
        val opened = video("01.mkv", size = 10)
        val lost = video("02.mkv", size = 20)
        val twice = listOf(video("03.mkv", folder = "a", size = 30), video("03.mkv", folder = "b", size = 31))
        val history = listOf("01.mkv", "02.mkv", "03.mkv").map { MediaSource("content://old/$it", it, durationMs = 1_400_500) }
        val result = ScanLibrary.reconcile(listOf(opened, lost) + twice, history) {
            if (it.endsWith("01.mkv")) 10L else null
        }
        assertEquals("content://old/01.mkv", result.videos.first().uri)
        assertEquals(mapOf("content://old/02.mkv" to lost), result.relinks)
        assertEquals(4, result.videos.size)
    }

    @Test
    fun `a deleted episode does not pass its progress to another series`() {
        val other = video("01.mkv", folder = "primary:Anime/B", duration = 1_500_000)
        val deleted = MediaSource("content://A/01", "01.mkv", "A.srt", durationMs = 1_420_000)
        fun relinks(vararg history: MediaSource) = ScanLibrary.reconcile(listOf(other), history.toList()) { null }.relinks
        assertEquals(emptyMap<String, ScannedVideo>(), relinks(deleted))
        assertEquals("length unknown", emptyMap<String, ScannedVideo>(), relinks(deleted.copy(durationMs = 0)))
        val same = deleted.copy(durationMs = 1_500_900)
        assertEquals(setOf(same.uri), relinks(same).keys)
        val opened = MediaSource(other.uri, "01.mkv", "B.srt", durationMs = 1_500_000)
        assertEquals("already opened itself", emptyMap<String, ScannedVideo>(), relinks(same, opened))
    }

    @Test
    fun `paths from every provider compare equal`() {
        val expected = "primary:Anime/Show"
        assertEquals(expected, ScanLibrary.normalizePath("primary:Anime/Show"))
        assertEquals(expected, ScanLibrary.normalizePath("raw:/storage/emulated/0/Anime/Show"))
        assertEquals("1234-ABCD:Anime", ScanLibrary.normalizePath("/storage/1234-ABCD/Anime"))
        assertEquals("primary:Documents/A", ScanLibrary.normalizePath("home:A"))
        assertEquals(listOf("Ep 2", "Ep 10", "Ep 011"), listOf("Ep 10", "Ep 011", "Ep 2").sortedBy(ScanLibrary::naturalKey))
        assertEquals("Show", video("01.mkv", folder = expected).folder)
        assertEquals("", ScannedVideo("u", "01.mkv", "primary:01.mkv").folder)
    }
}
