package dev.rizurinn.hiyori.data.vocabulary

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class VocabularyCodecTest {

    private val legacyJson = """
        [
          {
            "expression": "食べる",
            "reading": "たべる",
            "meaning": "to eat",
            "sentence": "彼女は昨日ラーメンを食べました。",
            "language": "JAPANESE",
            "sourceTitle": "Episode 03.mkv",
            "timestampMs": 83400
          },
          {
            "expression": "日本",
            "reading": "にほん",
            "meaning": "Japan",
            "sentence": "日本へ行きたい。",
            "language": "JAPANESE",
            "sourceTitle": "Episode 04.mkv",
            "timestampMs": 12000
          }
        ]
    """.trimIndent()

    @Test
    fun `migrates legacy cards without losing context`() {
        val records = VocabularyCodec.fromLegacyCards(legacyJson)
        assertEquals(2, records.size)
        val first = records.first()
        assertEquals("食べる", first.expression)
        assertEquals("たべる", first.reading)
        assertEquals("to eat", first.meaning)
        assertEquals("彼女は昨日ラーメンを食べました。", first.sentence)
        assertEquals("Episode 03.mkv", first.sourceTitle)
        assertEquals(83400, first.startMs)
        assertEquals(83400, first.endMs)
        assertEquals(LearningState.NEW, first.learningState)
        assertEquals("JAPANESE", first.language)
    }

    @Test
    fun `legacy migration ignores unreadable rows and blank input`() {
        assertTrue(VocabularyCodec.fromLegacyCards(null).isEmpty())
        assertTrue(VocabularyCodec.fromLegacyCards("not json").isEmpty())
        val partial = VocabularyCodec.fromLegacyCards("""[{"reading":"たべる"},{"expression":"語"}]""")
        assertEquals(1, partial.size)
        assertEquals("語", partial.first().expression)
    }

    @Test
    fun `backup round trips every field`() {
        val record = VocabularyRecord(
            id = 7,
            expression = "勉強",
            reading = "べんきょう",
            pitchAccent = listOf(0),
            meaning = "study \"hard\"\nwith newline",
            sentence = "日本語を勉強します。",
            sourceTitle = "Lesson 1",
            startMs = 1000,
            endMs = 2500,
            language = "JAPANESE",
            learningState = LearningState.LEARNING,
            createdAt = 55,
            updatedAt = 66,
        )
        val restored = VocabularyCodec.fromJson(VocabularyCodec.toJson(listOf(record)))
        assertEquals(1, restored.size)
        val copy = restored.first()
        assertEquals("勉強", copy.expression)
        assertEquals("べんきょう", copy.reading)
        assertEquals(listOf(0), copy.pitchAccent)
        assertEquals("study \"hard\"\nwith newline", copy.meaning)
        assertEquals("日本語を勉強します。", copy.sentence)
        assertEquals(1000, copy.startMs)
        assertEquals(2500, copy.endMs)
        assertEquals(LearningState.LEARNING, copy.learningState)
        assertEquals(55, copy.createdAt)
    }

    @Test
    fun `backup accepts a bare array from the alpha export`() {
        val restored = VocabularyCodec.fromJson("""[{"expression":"食べる","meaning":"to eat"}]""")
        assertEquals(1, restored.size)
        assertEquals("to eat", restored.first().meaning)
    }

    @Test
    fun `map payload round trips for the bridge`() {
        val record = VocabularyRecord(expression = "食べる", reading = "たべる", meaning = "to eat")
        val copy = VocabularyCodec.fromMap(VocabularyCodec.toMap(record))
        requireNotNull(copy)
        assertEquals("食べる", copy.expression)
        assertEquals("たべる", copy.reading)
        assertEquals(LearningState.NEW, copy.learningState)
    }

    @Test
    fun `map without an expression is rejected`() {
        assertNull(VocabularyCodec.fromMap(mapOf("reading" to "たべる")))
    }

    @Test
    fun `search matches word reading meaning and sentence`() {
        val records = listOf(
            VocabularyRecord(expression = "食べる", reading = "たべる", meaning = "to eat"),
            VocabularyRecord(expression = "日本", reading = "にほん", meaning = "Japan", sentence = "日本へ行く"),
        )
        assertEquals(listOf("食べる"), VocabularyCodec.search(records, "たべ").map { it.expression })
        assertEquals(listOf("日本"), VocabularyCodec.search(records, "japan").map { it.expression })
        assertEquals(listOf("日本"), VocabularyCodec.search(records, "行く").map { it.expression })
        assertEquals(2, VocabularyCodec.search(records, "").size)
    }

    @Test
    fun `search filters by learning state`() {
        val records = listOf(
            VocabularyRecord(expression = "食べる", learningState = LearningState.NEW),
            VocabularyRecord(expression = "日本", learningState = LearningState.KNOWN),
        )
        val known = VocabularyCodec.search(records, "", LearningState.KNOWN)
        assertEquals(listOf("日本"), known.map { it.expression })
    }

    @Test
    fun `learning state is clamped to the three states`() {
        assertEquals(LearningState.KNOWN, LearningState.clamp(9))
        assertEquals(LearningState.NEW, LearningState.clamp(-3))
        assertEquals("learning", LearningState.label(LearningState.LEARNING))
    }
}
