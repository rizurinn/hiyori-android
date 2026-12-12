package dev.rizurinn.hiyori.data

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test
import java.util.regex.PatternSyntaxException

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
    fun stripsAssOverrideTagsWithoutFailingClassInitialization() {
        val source = """
            [Script Info]
            ScriptType: v4.00+

            [Events]
            Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
            Dialogue: 0,0:00:01.00,0:00:03.50,Default,,0,0,0,,{\i1}日本語{\i0}の{\an8}字幕{\pos(100,200)}です
            Dialogue: 0,0:00:04.00,0:00:06.00,Default,,0,0,0,,{\fnArial\{x\}}入れ子{\b1}の{\u1}タグ
        """.trimIndent()

        val cues = SubtitleParser.parse(source, "override-tags.ass")

        assertEquals(2, cues.size)
        assertEquals("日本語の字幕です", cues[0].text)
        assertEquals("入れ子のタグ", cues[1].text)
        assertEquals(1_000L, cues[0].startMs)
        assertEquals(3_500L, cues[0].endMs)
    }

    @Test
    fun assOverrideTagPatternsCompileWithoutPatternSyntaxException() {
        try {
            Class.forName("dev.rizurinn.hiyori.data.SubtitleParser", true, javaClass.classLoader)
            SubtitleParser.parse(ASS_WITH_DRAWING_TAG, "drawing.ass")
        } catch (error: ExceptionInInitializerError) {
            fail("SubtitleParser initializer threw: ${error.cause}")
        } catch (error: PatternSyntaxException) {
            fail("Subtitle pattern failed to compile: ${error.message}")
        }
    }

    private companion object {
        val ASS_WITH_DRAWING_TAG = """
            [Script Info]
            ScriptType: v4.00+

            [Events]
            Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
            Dialogue: 0,0:00:01.00,0:00:02.00,Default,,0,0,0,,{\p1}m 0 0 l 100 0{\p0}
            Dialogue: 0,0:00:03.00,0:00:04.00,Default,,0,0,0,,{\an8}{\bord2}{\c&HFFFFFF&}縁取り
        """.trimIndent()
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
