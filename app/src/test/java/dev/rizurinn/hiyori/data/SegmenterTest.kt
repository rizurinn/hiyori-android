package dev.rizurinn.hiyori.data

import dev.rizurinn.hiyori.data.dictionary.DictionaryArtifact
import dev.rizurinn.hiyori.data.dictionary.DictionaryInstaller
import dev.rizurinn.hiyori.data.dictionary.LexiconLoader
import dev.rizurinn.hiyori.data.lexicon.InMemoryLexicon
import dev.rizurinn.hiyori.data.lexicon.LexiconTerm
import java.io.File
import java.nio.file.Files
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class SegmenterTest {

    private fun term(expression: String, reading: String, pos: PartOfSpeech) =
        LexiconTerm(expression, reading, pos, emptyList(), dictionaryTermId = expression.hashCode())

    private val lexicon = InMemoryLexicon(
        listOf(
            term("日本語", "にほんご", PartOfSpeech.NOUN),
            term("勉強", "べんきょう", PartOfSpeech.NOUN),
            term("する", "する", PartOfSpeech.VERB),
            term("食べる", "たべる", PartOfSpeech.VERB),
            term("を", "を", PartOfSpeech.PARTICLE),
            term("は", "は", PartOfSpeech.PARTICLE),
        ),
    )

    private val segmenter = JapaneseSegmenter(lexicon)

    @Test
    fun `splits on the longest dictionary match`() {
        val tokens = segmenter.tokenize("日本語を勉強します")
        assertEquals(
            listOf("日本語", "を", "勉強", "します"),
            tokens.map { it.surface },
        )
        assertEquals("にほんご", tokens[0].reading)
        assertEquals(PartOfSpeech.PARTICLE, tokens[1].partOfSpeech)
    }

    @Test
    fun `resolves an inflected verb to its dictionary form`() {
        val tokens = segmenter.tokenize("日本語を勉強します")
        val verb = tokens.first { it.surface == "します" }
        assertEquals("する", verb.baseForm)
        assertEquals("します", verb.reading)
        assertTrue(verb.deinflectionDepth > 0)
    }

    @Test
    fun `offsets index the original text`() {
        val text = "日本語を勉強します"
        val tokens = segmenter.tokenize(text)
        tokens.forEach { token ->
            assertEquals(token.surface, text.substring(token.startOffset, token.endOffset))
        }
        assertEquals(text.length, tokens.last().endOffset)
    }

    @Test
    fun `unknown kanji becomes its own noun token`() {
        val tokens = segmenter.tokenize("鬱")
        assertEquals(listOf("鬱"), tokens.map { it.surface })
        assertEquals(PartOfSpeech.NOUN, tokens[0].partOfSpeech)
    }

    @Test
    fun `whitespace and ascii are preserved as tokens`() {
        val tokens = segmenter.tokenize("食べる RIP")
        assertEquals(listOf("食べる", "RIP"), tokens.map { it.surface })
        assertEquals(PartOfSpeech.OTHER, tokens[1].partOfSpeech)
    }

    @Test
    fun `ruby only sits above kanji`() {
        val token = segmenter.tokenize("食べる").first()
        assertEquals(listOf("食", "べる"), token.ruby.map { it.text })
        assertEquals("た", token.ruby.first().reading)
    }

    @Test
    fun `cache avoids re-segmentation`() {
        segmenter.tokenize("日本語を勉強します")
        segmenter.tokenize("日本語を勉強します")
        assertEquals(1, segmenter.cacheSize())
    }

    @Test
    fun `built-in segmentation keeps every character tappable without a lexicon`() {
        val text = "昨日、東京で食べました。"
        val tokens = LexiconLoader.builtIn().tokenize(text)
        assertEquals(text, tokens.joinToString("") { it.surface })
        assertEquals("昨", tokens.first().surface)
        var cursor = 0
        tokens.forEach { token ->
            assertEquals(cursor, token.startOffset)
            cursor = token.endOffset
        }
        assertEquals(text.length, tokens.last().endOffset)
    }

    @Test
    fun `missing lexicon file degrades instead of throwing`() {
        val file = File(Files.createTempDirectory("hiyori-lexicon").toFile(), "jmdict.lexicon")
        assertNull(LexiconLoader.open(file))
    }

    @Test
    fun `truncated lexicon file is discarded`() {
        val file = File(Files.createTempDirectory("hiyori-lexicon").toFile(), "jmdict.lexicon")
        file.writeBytes(ByteArray(64) { 0x7f })
        assertNull(LexiconLoader.open(file))
        assertFalse("a corrupt lexicon must not be reused", file.exists())
    }

    @Test
    fun `a build without the packaged dictionary stays usable`() {
        val directory = Files.createTempDirectory("hiyori-dictionary").toFile()
        val database = File(directory, DictionaryArtifact.DATABASE.fileName)
        val lexiconFile = File(directory, DictionaryArtifact.LEXICON.fileName)

        assertFalse(
            "an absent database must not report itself installed",
            DictionaryInstaller.isInstalled(database, DictionaryArtifact.DATABASE.minBytes),
        )
        database.writeBytes(ByteArray(1024))
        assertFalse(
            "a half-written database must not report itself installed",
            DictionaryInstaller.isInstalled(database, DictionaryArtifact.DATABASE.minBytes),
        )
        assertNull(LexiconLoader.open(lexiconFile))

        val text = "字幕はまだタップできる"
        val tokens = LexiconLoader.builtIn().tokenize(text)
        assertEquals(text, tokens.joinToString("") { it.surface })
        assertEquals(text.length, tokens.last().endOffset)
    }
}
