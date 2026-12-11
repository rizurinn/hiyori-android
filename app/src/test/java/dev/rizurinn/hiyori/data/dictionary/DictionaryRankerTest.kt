package dev.rizurinn.hiyori.data.dictionary

import dev.rizurinn.hiyori.data.PartOfSpeech
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class DictionaryRankerTest {

    private fun hit(
        termId: Long,
        expression: String,
        reading: String,
        pos: PartOfSpeech = PartOfSpeech.NOUN,
        frequency: Int = 999999,
        priority: Int = 50,
        dictionary: String = "Test",
    ) = DictionaryHit(
        termId = termId,
        dictionaryId = 1,
        dictionaryTitle = dictionary,
        expression = expression,
        reading = reading,
        partOfSpeech = pos,
        tags = emptyList(),
        pitchAccent = emptyList(),
        meanings = listOf(expression),
        frequencyRank = frequency,
        dictionaryPriority = priority,
    )

    @Test
    fun `exact expression beats a reading match`() {
        val ranked = DictionaryRanker.rank(
            listOf(
                hit(1, "花", "はな"),
                hit(2, "はな", "はな"),
            ),
            DictionaryQuery(surface = "花", lemmas = listOf("花")),
        )
        assertEquals("花", ranked.first().expression)
    }

    @Test
    fun `lemma match beats an unrelated longer word`() {
        val ranked = DictionaryRanker.rank(
            listOf(
                hit(1, "食べるまえ", "たべるまえ"),
                hit(2, "食べる", "たべる", PartOfSpeech.VERB),
            ),
            DictionaryQuery(surface = "食べました", lemmas = listOf("食べました", "食べる"), partOfSpeech = PartOfSpeech.VERB),
        )
        assertEquals("食べる", ranked.first().expression)
    }

    @Test
    fun `part of speech compatibility breaks homograph ties`() {
        val ranked = DictionaryRanker.rank(
            listOf(
                hit(1, "行く", "いく", PartOfSpeech.NOUN),
                hit(2, "行く", "いく", PartOfSpeech.VERB),
            ),
            DictionaryQuery(surface = "行く", lemmas = listOf("行く"), partOfSpeech = PartOfSpeech.VERB),
        )
        assertEquals(PartOfSpeech.VERB, ranked.first().partOfSpeech)
    }

    @Test
    fun `frequency then priority order the remainder`() {
        val ranked = DictionaryRanker.rank(
            listOf(
                hit(1, "日本", "にほん", frequency = 5000, priority = 50),
                hit(2, "日本", "にほん", frequency = 100, priority = 10),
                hit(3, "日本", "にほん", frequency = 100, priority = 90, dictionary = "High"),
            ),
            DictionaryQuery(surface = "日本", lemmas = listOf("日本")),
        )
        assertEquals(listOf(3L, 2L, 1L), ranked.map { it.termId })
    }

    @Test
    fun `result list is bounded by the limit`() {
        val hits = (1L..40L).map { hit(it, "語", "ご") }
        assertEquals(25, DictionaryRanker.rank(hits, DictionaryQuery("語", listOf("語"))).size)
    }

    @Test
    fun `common words outrank rare homographs with identical match`() {
        val ranked = DictionaryRanker.rank(
            listOf(
                hit(1, "箸", "はし", frequency = 999999),
                hit(2, "箸", "はし", frequency = 3),
            ),
            DictionaryQuery("箸", listOf("箸")),
        )
        assertEquals(2L, ranked.first().termId)
        assertTrue(ranked.first().score > ranked.last().score)
    }
}
