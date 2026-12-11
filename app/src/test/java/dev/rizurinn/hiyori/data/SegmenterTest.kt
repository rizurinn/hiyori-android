package dev.rizurinn.hiyori.data

import dev.rizurinn.hiyori.data.lexicon.InMemoryLexicon
import dev.rizurinn.hiyori.data.lexicon.LexiconTerm
import org.junit.Assert.assertEquals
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
}
