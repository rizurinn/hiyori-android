package dev.rizurinn.hiyori.data

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class DeinflectorTest {

    private fun candidates(word: String): Set<String> =
        Deinflector.deinflect(word).map { it.term }.toSet()

    @Test
    fun `strips causative passive negative past chain`() {
        assertTrue(candidates("食べさせられなかった").contains("食べる"))
    }

    @Test
    fun `strips polite past`() {
        assertTrue(candidates("食べました").contains("食べる"))
        assertTrue(candidates("行きました").contains("行く"))
    }

    @Test
    fun `strips te form and negative`() {
        assertTrue(candidates("食べて").contains("食べる"))
        assertTrue(candidates("食べない").contains("食べる"))
        assertTrue(candidates("食べなかった").contains("食べる"))
    }

    @Test
    fun `handles irregular verbs`() {
        assertTrue(candidates("来なかった").contains("来る"))
        assertTrue(candidates("しなかった").contains("する"))
        assertTrue(candidates("した").contains("する"))
    }

    @Test
    fun `handles i-adjectives`() {
        assertTrue(candidates("高かった").contains("高い"))
        assertTrue(candidates("高くなかった").contains("高い"))
    }

    @Test
    fun `keeps the source form first without reasons`() {
        val all = Deinflector.deinflect("食べる")
        assertEquals("食べる", all.first().term)
        assertEquals(0, all.first().depth)
        assertTrue(all.first().reasons.isEmpty())
    }

    @Test
    fun `terminates on very long suffix chains`() {
        val results = Deinflector.deinflect("食べさせられなかったら".repeat(6))
        assertTrue(results.isNotEmpty())
    }

    @Test
    fun `reading follow conjugation kana`() {
        assertEquals("たべました", Deinflector.readingFor("食べました", "食べる", "たべる"))
        assertEquals("たべさせられた", Deinflector.readingFor("食べさせられた", "食べる", "たべる"))
        assertEquals("いった", Deinflector.readingFor("行った", "行く", "いく"))
        assertEquals("たかかった", Deinflector.readingFor("高かった", "高い", "たかい"))
        assertEquals("べんきょうしません", Deinflector.readingFor("勉強しません", "勉強する", "べんきょうする"))
    }
}
