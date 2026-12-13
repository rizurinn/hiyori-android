package dev.rizurinn.hiyori.data

import dev.rizurinn.hiyori.data.lexicon.MappedLexicon
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Before
import org.junit.Test

/**
 * Exercises the memory-mapped lexicon reader against the real generated asset, so a
 * format regression between the asset generator and the Kotlin reader fails here
 * instead of on a device.
 *
 * v2.0 no longer ships the 21 MB lexicon in the APK: it is a downloadable release artifact,
 * so this suite runs only where `tools/build_dictionary_assets.py` has produced the file.
 */
class BundledLexiconTest {

    private val asset = File("src/main/assets/dictionary/jmdict-eng.lexicon")

    @Before
    fun requireGeneratedAsset() {
        assumeTrue("lexicon asset not generated at ${asset.absolutePath}", asset.isFile)
    }

    private fun lexicon(): MappedLexicon = MappedLexicon.open(asset)

    @Test
    fun `bundled lexicon is present and sized`() {
        assertTrue("missing ${asset.absolutePath}", asset.isFile)
        assertTrue(asset.length() > 5L * 1024 * 1024)
    }

    @Test
    fun `exact keys resolve to jmdict terms`() {
        lexicon().use { lexicon ->
            assertTrue(lexicon.hasKey("食べる"))
            val term = lexicon.term(lexicon.lookup("食べる").first())
            requireNotNull(term)
            assertEquals("たべる", term.reading)
            assertEquals(PartOfSpeech.VERB, term.partOfSpeech)
            assertTrue(term.dictionaryTermId > 0)
        }
    }

    @Test
    fun `longest match stops at the key boundary`() {
        lexicon().use { lexicon ->
            assertEquals(3, lexicon.longestMatch("食べる", 0, 12))
            assertEquals(3, lexicon.longestMatch("日本語を", 0, 12))
            assertEquals(1, lexicon.longestMatch("食べました", 0, 12))
        }
    }

    @Test
    fun `unknown keys miss`() {
        lexicon().use { lexicon ->
            assertFalse(lexicon.hasKey("これは辞書にないはずの語"))
        }
    }

    @Test
    fun `segments a real subtitle line with readings`() {
        lexicon().use { lexicon ->
            val segmenter = JapaneseSegmenter(lexicon)
            val tokens = segmenter.tokenize("昨日、東京で美味しいラーメンを食べました。")
            val surfaces = tokens.map { it.surface }
            assertTrue("東京 missing in $surfaces", surfaces.contains("東京"))
            assertTrue("ラーメン missing in $surfaces", surfaces.contains("ラーメン"))
            assertTrue("美味しい missing in $surfaces", surfaces.contains("美味しい"))

            val ate = tokens.first { it.baseForm == "食べる" }
            assertEquals("食べました", ate.surface)
            assertEquals("たべました", ate.reading)
            assertEquals("食", ate.ruby.first().text)
        }
    }

    @Test
    fun `segmentation keeps every character covered in order`() {
        lexicon().use { lexicon ->
            val text = "彼女は毎朝、駅まで歩いて会社へ行きます。"
            val tokens = JapaneseSegmenter(lexicon).tokenize(text)
            var cursor = 0
            tokens.forEach { token ->
                assertEquals(cursor, token.startOffset)
                cursor = token.endOffset
            }
            assertEquals(text.length, cursor)
        }
    }
}

private inline fun <T> MappedLexicon.use(block: (MappedLexicon) -> T): T =
    try {
        block(this)
    } finally {
        close()
    }
