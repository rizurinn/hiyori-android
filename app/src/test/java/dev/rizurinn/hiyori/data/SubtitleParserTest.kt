package dev.rizurinn.hiyori.data

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class SubtitleParserTest {
    @Test
    fun parsesSrtAndRemovesBasicMarkup() {
        val source = """
            1
            00:00:01,250 --> 00:00:03,800
            <i>今日の天気はいいですね。</i>

            2
            00:00:04.000 --> 00:00:06.500
            我们一起学习中文。
        """.trimIndent()

        val cues = SubtitleParser.parseSrt(source)

        assertEquals(2, cues.size)
        assertEquals(1_250L, cues[0].startMs)
        assertEquals("今日の天気はいいですね。", cues[0].text)
        assertEquals(6_500L, cues[1].endMs)
    }

    @Test
    fun supportsWindowsLineEndingsAndMultilineText() {
        val source = "1\r\n00:01:02,003 --> 00:01:04,500\r\n第一行\r\n第二行\r\n"

        val cues = SubtitleParser.parseSrt(source)

        assertEquals(1, cues.size)
        assertEquals(62_003L, cues.single().startMs)
        assertEquals("第一行 第二行", cues.single().text)
    }

    @Test
    fun ignoresMalformedBlocksAndSortsByStartTime() {
        val source = """
            7
            00:00:08,000 --> 00:00:09,000
            Later

            malformed block
            without timing

            3
            00:00:01,000 --> 00:00:02,000
            Earlier
        """.trimIndent()

        val cues = SubtitleParser.parseSrt(source)

        assertEquals(listOf("Earlier", "Later"), cues.map { it.text })
        assertEquals(listOf(3, 7), cues.map { it.index })
    }

    @Test
    fun dropsInvalidSrtRanges() {
        val source = """
            1
            00:00:05,000 --> 00:00:04,000
            Bad

            2
            00:00:04,000 --> 00:00:05,000
            Good
        """.trimIndent()

        val cues = SubtitleParser.parseSrt(source)

        assertEquals(listOf("Good"), cues.map { it.text })
    }

    @Test
    fun parsesWebVttWithCueIdsAndNotes() {
        val source = """
            WEBVTT

            NOTE This should be ignored

            intro
            00:00:01.000 --> 00:00:02.500 align:start
            <v Speaker>今天天气很好。</v>

            00:00:03.250 --> 00:00:04.000
            &lt;学习&gt;中文
        """.trimIndent()

        val cues = SubtitleParser.parse(source, "episode.vtt")

        assertEquals(2, cues.size)
        assertEquals(1_000L, cues[0].startMs)
        assertEquals("今天天气很好。", cues[0].text)
        assertEquals("<学习>中文", cues[1].text)
    }

    @Test
    fun parsesJpscAssAndSelectsJapaneseDialogueStyles() {
        // Build separately so this fixture starts with a real UTF-8 BOM without indent ambiguity.
        val ass = "\uFEFF" + """
            [Script Info]
            ScriptType: v4.00+
            PlayResX: 1920
            PlayResY: 1080

            [Events]
            Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
            Dialogue: 0,0:00:01.20,0:00:03.45,JP,,0,0,0,,{\fad(100,100)}今日は、いい天気です。\N散歩しましょう。
            Dialogue: 0,0:00:01.20,0:00:03.45,CN,,0,0,0,,今天天气很好。
            Dialogue: 0,0:00:04.00,0:00:05.00,JP-Screen,,0,0,0,karaoke,{\pos(960,900)}画面の台詞
            Dialogue: 0,0:00:06.00,0:00:07.00,STAFF,,0,0,0,,翻译：某人
        """.trimIndent()

        val cues = SubtitleParser.parse(ass, "Episode 01 JPSC.ass", StudyLanguage.JAPANESE)

        assertEquals(2, cues.size)
        assertEquals(1_200L, cues[0].startMs)
        assertEquals(3_450L, cues[0].endMs)
        assertEquals("今日は、いい天気です。 散歩しましょう。", cues[0].text)
        assertEquals("画面の台詞", cues[1].text)
    }

    @Test
    fun switchesTheSameJpscAssToMandarinStyles() {
        val source = """
            [Events]
            Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
            Dialogue: 0,0:00:01.00,0:00:02.00,ED-JP,,0,0,0,,終わりです。
            Dialogue: 0,0:00:01.00,0:00:02.00,ED-CH,,0,0,0,,结束了。
            Dialogue: 0,0:00:03.00,0:00:04.00,CN-Screen,,0,0,0,,屏幕文字
        """.trimIndent()

        val cues = SubtitleParser.parse(source, "dual.ass", StudyLanguage.MANDARIN)

        assertEquals(listOf("结束了。", "屏幕文字"), cues.map { it.text })
    }

    @Test
    fun supportsAlternativeAssFormatOrderAndCommasInText() {
        val source = """
            [Events]
            Format: Start, End, Text, Style
            Dialogue: 0:00:12.34,0:00:14.56,你好，世界,Default
        """.trimIndent()

        val cues = SubtitleParser.parseAss(source)

        assertEquals(1, cues.size)
        assertEquals(12_340L, cues.single().startMs)
        assertEquals("你好，世界", cues.single().text)
    }

    @Test
    fun doesNotFallBackToOppositeExplicitLanguage() {
        val source = """
            [Events]
            Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
            Dialogue: 0,0:00:01.00,0:00:02.00,CN,,0,0,0,,只有中文
        """.trimIndent()

        assertTrue(SubtitleParser.parse(source, "cn.ass", StudyLanguage.JAPANESE).isEmpty())
    }

    @Test
    fun returnsEmptyListForBlankInput() {
        assertTrue(SubtitleParser.parseSrt("   \n\r\n").isEmpty())
    }

    @Test
    fun `caption rows with the same times become one sentence unless the speaker changes`() {
        fun row(start: String, end: String, text: String) = "Dialogue: 0,$start,$end,Default,,0,0,0,,$text"
        val ass = listOf(
            "[Events]",
            "Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text",
            row("0:14:20.10", "0:14:24.00", "あんなふうに本気を"),
            row("0:14:20.10", "0:14:24.00", "ささげている人たちなんだ。"),
            row("0:14:30.00", "0:14:32.00", "さ ﾒｼ行くか｡"),
            row("0:14:30.00", "0:14:32.00", "《絵に描いたような家族団らん！"),
            row("0:14:32.00", "0:14:34.00", "うん"),
        ).joinToString("\n")
        assertEquals(
            listOf("あんなふうに本気を ささげている人たちなんだ。", "さ ﾒｼ行くか｡", "《絵に描いたような家族団らん！", "うん"),
            SubtitleParser.parse(ass, "a.ass").map { it.text },
        )
    }
}
