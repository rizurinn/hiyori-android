package dev.rizurinn.hiyori.data

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class RubyAlignerTest {

    @Test
    fun `kana only surfaces carry no ruby`() {
        assertTrue(RubyAligner.align("べんきょう", "べんきょう").isEmpty())
    }

    @Test
    fun `all kanji takes the whole reading`() {
        val runs = RubyAligner.align("日本語", "にほんご")
        assertEquals(1, runs.size)
        assertEquals("日本語", runs[0].text)
        assertEquals("にほんご", runs[0].reading)
    }

    @Test
    fun `reading is split over the kanji run only`() {
        val runs = RubyAligner.align("食べる", "たべる")
        assertEquals(2, runs.size)
        assertEquals("食", runs[0].text)
        assertEquals("た", runs[0].reading)
        assertEquals("べる", runs[1].text)
        assertEquals("", runs[1].reading)
    }

    @Test
    fun `inflected surface keeps kana tail without ruby`() {
        val runs = RubyAligner.align("食べました", "たべました")
        assertEquals("食", runs[0].text)
        assertEquals("た", runs[0].reading)
        assertEquals("べました", runs[1].text)
        assertEquals("", runs[1].reading)
    }

    @Test
    fun `surugan compounds split both kanji runs`() {
        val runs = RubyAligner.align("勉強する", "べんきょうする")
        assertEquals("勉強", runs[0].text)
        assertEquals("べんきょう", runs[0].reading)
        assertEquals("する", runs[1].text)
        assertEquals("", runs[1].reading)
    }

    @Test
    fun `two kanji groups with a kana bridge`() {
        val runs = RubyAligner.align("お茶を飲む", "おちゃをのむ")
        assertEquals("お", runs[0].text)
        assertEquals("茶", runs[1].text)
        assertEquals("ちゃ", runs[1].reading)
        assertEquals("を", runs[2].text)
        assertEquals("飲", runs[3].text)
        assertEquals("の", runs[3].reading)
        assertEquals("む", runs[4].text)
    }
}
