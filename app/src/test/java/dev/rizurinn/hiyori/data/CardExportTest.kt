package dev.rizurinn.hiyori.data

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class CardExportTest {
    private val japaneseCard = MiningCard(
        expression = "日和",
        reading = "ひより",
        meaning = "fine weather",
        sentence = "今日はいい日和です。",
        language = StudyLanguage.JAPANESE,
        sourceTitle = "Episode 1",
        timestampMs = 12_345L,
    )

    private val mandarinCard = MiningCard(
        expression = "学习",
        reading = "xuéxí",
        meaning = "to study, to learn",
        sentence = "我们一起\n学习中文。",
        language = StudyLanguage.MANDARIN,
        sourceTitle = "Lesson \"A\"",
        timestampMs = 9_000L,
    )

    @Test
    fun `JSON round trip preserves cards`() {
        val encoded = CardExport.toJson(listOf(japaneseCard, mandarinCard))
        val result = CardExport.parseJson(encoded)

        assertEquals(listOf(japaneseCard, mandarinCard), result.cards)
        assertEquals(0, result.skipped)
        assertTrue(encoded.contains("\"format\": \"hiyori-cards\""))
        assertTrue(encoded.contains("\"version\": 1"))
    }

    @Test
    fun `JSON accepts root array snake case fields and UTF-8 BOM`() {
        val input = "\uFEFF" + """[
          {
            "expression": "天気",
            "reading": "てんき",
            "meaning": "weather",
            "sentence": "天気です。",
            "language": "japanese",
            "source_title": "Sample",
            "timestamp_ms": 1500
          }
        ]"""

        val card = CardExport.parseJson(input).cards.single()

        assertEquals("天気", card.expression)
        assertEquals(StudyLanguage.JAPANESE, card.language)
        assertEquals("Sample", card.sourceTitle)
        assertEquals(1_500L, card.timestampMs)
    }

    @Test
    fun `JSON skips entries with blank expression and defaults invalid language`() {
        val input = """{
          "cards": [
            {"expression": " ", "language": "MANDARIN"},
            {"expression": "未知", "language": "INVALID"}
          ]
        }"""

        val result = CardExport.parseJson(input)

        assertEquals(1, result.cards.size)
        assertEquals(1, result.skipped)
        assertEquals(StudyLanguage.JAPANESE, result.cards.single().language)
    }

    @Test
    fun `CSV round trip preserves commas quotes multiline text and CRLF`() {
        val encoded = CardExport.toCsv(listOf(mandarinCard))
        val firstBreak = encoded.indexOf('\n')
        val windowsRows = encoded.substring(0, firstBreak) + "\r\n" +
            encoded.substring(firstBreak + 1).removeSuffix("\n") + "\r\n"
        val result = CardExport.parseCsv(windowsRows)

        assertEquals(listOf(mandarinCard), result.cards)
        assertEquals(0, result.skipped)
    }

    @Test
    fun `CSV accepts snake case header and skips blank expressions`() {
        val input = """expression,reading,meaning,sentence,language,source_title,timestamp_ms
        ,none,none,none,JAPANESE,Ignored,1
        学习,xuéxí,learn,学习中文,MANDARIN,Lesson,4200
        """.trimIndent()

        val result = CardExport.parseCsv(input)

        assertEquals(1, result.cards.size)
        assertEquals(1, result.skipped)
        assertEquals("学习", result.cards.single().expression)
        assertEquals("Lesson", result.cards.single().sourceTitle)
        assertEquals(4_200L, result.cards.single().timestampMs)
    }

    @Test(expected = IllegalArgumentException::class)
    fun `CSV rejects an unclosed quote`() {
        CardExport.parseCsv("expression,sentence,language\nword,\"unfinished,JAPANESE")
    }

    @Test
    fun `merge deduplicates by expression sentence language and timestamp with incoming winner`() {
        val edited = japaneseCard.copy(meaning = "pleasant weather")
        val distinctTimestamp = japaneseCard.copy(timestampMs = japaneseCard.timestampMs + 1)

        val merged = CardExport.merge(
            existing = listOf(japaneseCard),
            incoming = listOf(edited, edited, distinctTimestamp),
        )

        assertEquals(2, merged.size)
        assertEquals("pleasant weather", merged.first().meaning)
        assertEquals(1, CardExport.countNewCards(listOf(japaneseCard), listOf(edited, distinctTimestamp)))
    }

    @Test
    fun `empty JSON and CSV return no cards`() {
        assertEquals(CardExport.ParseResult(emptyList(), 0), CardExport.parseJson(" \n"))
        assertEquals(CardExport.ParseResult(emptyList(), 0), CardExport.parseCsv("\uFEFF\r\n"))
    }
}
