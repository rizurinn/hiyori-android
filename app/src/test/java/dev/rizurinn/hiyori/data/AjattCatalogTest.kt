package dev.rizurinn.hiyori.data

import org.junit.Assert.*
import org.junit.Assume.assumeTrue
import org.junit.Test
import java.nio.file.Files

class AjattCatalogTest {
    private val page = """<tr data-entry-type="anime_tv">
        <td class="entry_name"><a href="anime_tv/dr-stone.html">Dr. Stone</a></td>
        <td class="english_name">Doctor Stone</td><td class="japanese_name">ドクターストーン</td></tr>"""

    @Test fun `search normalizes titles caches aliases and downloads only known files`() {
        var calls = 0
        val root = Files.createTempDirectory("ajatt-test").toFile()
        val raw = "https://raw.githubusercontent.com/Ajatt-Tools/kitsunekko-mirror/refs/heads/main/subtitles/anime_tv/Dr.Stone/ep02.srt"
        val catalog = AjattCatalog(root) { url ->
            calls++
            if (url.endsWith(".html")) """<a href="$raw" download="ep02.srt">x</a><a href="$raw" download="ep02.srt">x</a>
                <a href="https://other.invalid/example.srt" download="other.srt">other</a>""" else page
        }
        try {
            val hit = catalog.search("dr stone").single()
            assertEquals("Dr. Stone",hit.fileName)
            assertTrue(hit.isDirectory)
            assertEquals(hit, catalog.search("ドクターストーン").single())
            assertEquals(hit, AjattCatalog(root) { error("should hit disk") }.search("Doctor Stone").single())
            assertEquals(1,calls)
            assertEquals(raw,catalog.files(hit).single().url)
            assertEquals(2,calls)
            assertTrue(runCatching { catalog.files(hit.copy(url="https://other.invalid/dr-stone.html")) }.isFailure)
            assertEquals(2,calls)
        } finally { root.deleteRecursively() }
    }

    @Test fun `a stale index answers at once and is refreshed for new titles`() {
        val root = Files.createTempDirectory("ajatt-stale").toFile()
        try {
            AjattCatalog(root) { page }.refresh()
            root.listFiles()!!.single().setLastModified(System.currentTimeMillis() - 7 * 60 * 60 * 1000L)
            var calls = 0
            val catalog = AjattCatalog(root) { calls++; page + page.replace("Dr. Stone", "Frieren").replace("dr-stone", "frieren") }
            assertEquals("Dr. Stone", catalog.search("dr stone").single().fileName)
            assertEquals(0, calls)
            assertEquals("Frieren", catalog.search("frieren").single().fileName)
            assertEquals(1, calls)
            root.listFiles()!!.single().setLastModified(1)
            val offline = AjattCatalog(root) { throw java.io.IOException("offline") }
            assertEquals("Frieren", offline.search("frieren").single().fileName)
            assertTrue(offline.search("unknown").isEmpty())
        } finally { root.deleteRecursively() }
    }

    @Test fun `short release codes ignore Japanese particles but keep part numbers`() {
        val root = Files.createTempDirectory("ajatt-code").toFile()
        try {
            val catalog = AjattCatalog(root) { page.replace("Dr. Stone", "Chitose-kun wa Ramune Bin no Naka Part 2") }
            assertEquals(1, catalog.search("CRBN Part 2").size)
            assertTrue(catalog.search("CRBN Part 3").isEmpty())
        } finally { root.deleteRecursively() }
    }

    @Test fun `live title to episode to Japanese cues`() {
        assumeTrue(System.getenv("HIYORI_LIVE_TESTS") == "1")
        val root = Files.createTempDirectory("ajatt-live").toFile()
        try {
            val catalog = AjattCatalog(root)
            val title = catalog.search("Chitose-kun wa Ramune Bin no Naka Part 2").first()
            assertTrue(catalog.search("CRBN Part 2").contains(title))
            val files = catalog.files(title)
            val episode = files.first { " - 02 " in it.fileName && it.fileName.endsWith(".srt") }
            val file = SubtitleWebClient().download(episode, root).file
            val cues = SubtitleParser.parse(file.readText(),file.name,StudyLanguage.JAPANESE)
            println("AJATT ${title.entryName}: ${files.size} files, ${episode.fileName}, ${file.length()} bytes, ${cues.size} cues")
            assertTrue(cues.size > 10)
            assertTrue(cues.any { it.text.any { c -> c in 'ぁ'..'ん' } })
        } finally { root.deleteRecursively() }
    }
}
