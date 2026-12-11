package dev.rizurinn.hiyori.data

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class SubtitleEdgeCaseTest {
    @Test
    fun returnsNoCuesForBinaryGarbage() {
        val garbage = "\u0000\u0001\uFFFD\uFFFD\u0002 not a subtitle at all"

        assertTrue(SubtitleParser.parse(garbage, "broken.srt").isEmpty())
        assertTrue(SubtitleParser.parse(garbage, "broken.vtt").isEmpty())
    }

    @Test
    fun returnsNoCuesForBlankDocuments() {
        assertTrue(SubtitleParser.parse("   \n\n\t\n", "empty.srt").isEmpty())
        assertTrue(SubtitleParser.parse("", "empty.txt").isEmpty())
    }

    @Test
    fun dropsBlocksWithBrokenTimestamps() {
        val source = """
            1
            00:00:xx,000 --> 00:00:03,000
            壊れた行

            2
            00:00:05,000 --> 00:00:07,000
            正常な行
        """.trimIndent()

        val cues = SubtitleParser.parseSrt(source)

        assertEquals(1, cues.size)
        assertEquals("正常な行", cues.single().text)
    }

    @Test
    fun dropsZeroLengthAndBlankCues() {
        val source = """
            1
            00:00:05,000 --> 00:00:05,000
            同じ時刻

            2
            00:00:06,000 --> 00:00:08,000
            <i></i>
        """.trimIndent()

        assertTrue(SubtitleParser.parseSrt(source).isEmpty())
    }

    @Test
    fun keepsDecodedReplacementCharactersWithoutCrashing() {
        val source = "1\n00:00:01,000 --> 00:00:02,000\n\uFFFD\uFFFD語"

        val cues = SubtitleParser.parseSrt(source)

        assertEquals("\uFFFD\uFFFD語", cues.single().text)
    }

    @Test
    fun handlesAssScriptsWithoutDialogueRows() {
        val source = """
            [Script Info]
            Title: Broken
            ScriptType: v4.00+
        """.trimIndent()

        assertTrue(SubtitleParser.parse(source, "broken.ass").isEmpty())
    }

    @Test
    fun parsesTwoThousandCuesWithinALinearBudget() {
        val source = buildString {
            for (index in 1..2_000) {
                append(index).append('\n')
                val start = index * 2_000L
                append(format(start)).append(" --> ").append(format(start + 1_800)).append('\n')
                append("第").append(index).append("番目の字幕です。\n\n")
            }
        }

        val began = System.nanoTime()
        val cues = SubtitleParser.parse(source, "long.srt")
        val elapsedMs = (System.nanoTime() - began) / 1_000_000

        assertEquals(2_000, cues.size)
        assertEquals(2_000 * 2_000L, cues.last().startMs)
        assertTrue("Parsing 2 000 cues took ${elapsedMs}ms", elapsedMs < 5_000)
    }

    private fun format(valueMs: Long): String {
        val hours = valueMs / 3_600_000
        val minutes = valueMs % 3_600_000 / 60_000
        val seconds = valueMs % 60_000 / 1_000
        val millis = valueMs % 1_000
        return "%02d:%02d:%02d,%03d".format(hours, minutes, seconds, millis)
    }
}
