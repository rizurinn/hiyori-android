package dev.rizurinn.hiyori.data.anki

import dev.rizurinn.hiyori.data.vocabulary.VocabularyRecord
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class AnkiNoteBuilderTest {

    private val record = VocabularyRecord(
        expression = "食べる",
        reading = "たべる",
        pitchAccent = listOf(1),
        meaning = "to eat",
        sentence = "ラーメンを食べました。",
        sourceTitle = "Episode 03",
        startMs = 84_000,
        endMs = 87_500,
    )

    @Test
    fun `default mapping fills every field header`() {
        val fields = AnkiNoteBuilder.buildFields(record, AnkiFieldMapping())
        assertEquals("食べる", fields["Word"])
        assertEquals("たべる", fields["Reading"])
        assertEquals("to eat", fields["Meaning"])
        assertEquals("ラーメンを食べました。", fields["Sentence"])
        assertEquals("Episode 03", fields["Source"])
        assertEquals("1:24-1:27", fields["Timestamp"])
        assertTrue(fields.getValue("Pitch Accent").contains("Atamadaka"))
        // Empty extra becomes a zero-width space so Anki accepts the note.
        assertEquals("\u200B", fields["Extra"])
    }

    @Test
    fun `custom field names are honoured`() {
        val mapping = AnkiFieldMapping(
            fields = mapOf(
                AnkiField.WORD to "Expression",
                AnkiField.MEANING to "Back",
                AnkiField.PITCH to "Accent",
            ),
        )
        val fields = AnkiNoteBuilder.buildFields(record, mapping)
        assertEquals("食べる", fields["Expression"])
        assertEquals("to eat", fields["Back"])
        assertEquals("Word" == fields.keys.first(), false)
        assertFalse(fields.containsKey("Word"))
    }

    @Test
    fun `ordered values follow the note type field order`() {
        val mapping = AnkiFieldMapping(
            fields = mapOf(AnkiField.WORD to "Expression", AnkiField.MEANING to "Back"),
        )
        val values = AnkiNoteBuilder.orderedValues(record, mapping, listOf("Expression", "Back", "Unknown"))
        assertEquals("食べる", values[0])
        assertEquals("to eat", values[1])
        assertEquals("only the first field may not be empty", "", values[2])
    }

    @Test
    fun `ordered values fall back to mapping order without a note type`() {
        val values = AnkiNoteBuilder.orderedValues(record, AnkiFieldMapping(), emptyList())
        assertEquals(AnkiField.entries.size, values.size)
        assertEquals("食べる", values.first())
    }

    @Test
    fun `pitch html marks high mora and the accent core`() {
        val mora = AnkiNoteBuilder.moraSplit("たべる")
        assertEquals(listOf("た", "べ", "る"), mora)
        val html = AnkiNoteBuilder.pitchHtml(1, mora)
        assertTrue(html.contains("<span style=\"text-decoration:underline;font-weight:600;\">た</span>"))
        assertTrue(html.contains(">べ</span>"))
    }

    @Test
    fun `small kana merge into the preceding mora`() {
        assertEquals(listOf("きょ", "う"), AnkiNoteBuilder.moraSplit("きょう"))
        assertEquals(listOf("が", "っ", "こ", "う"), AnkiNoteBuilder.moraSplit("がっこう"))
    }

    @Test
    fun `pitch pattern classification covers all four kinds`() {
        assertEquals(PitchPattern.HEIBAN, AnkiNoteBuilder.pitchPattern(0, 3))
        assertEquals(PitchPattern.ATAMADAKA, AnkiNoteBuilder.pitchPattern(1, 3))
        assertEquals(PitchPattern.NAKADAKA, AnkiNoteBuilder.pitchPattern(2, 3))
        assertEquals(PitchPattern.ODAKA, AnkiNoteBuilder.pitchPattern(3, 3))
    }

    @Test
    fun `missing pitch leaves the field empty`() {
        val noPitch = record.copy(pitchAccent = emptyList())
        val fields = AnkiNoteBuilder.buildFields(noPitch, AnkiFieldMapping())
        assertEquals("\u200B", fields["Pitch Accent"])
    }

    @Test
    fun `timestamp renders a single clock when no range is known`() {
        assertEquals("1:24", AnkiNoteBuilder.timestampRange(84_000, 84_000))
        assertEquals("0:00", AnkiNoteBuilder.clock(0))
        assertEquals("12:05", AnkiNoteBuilder.clock(725_000))
    }

    @Test
    fun `tsv fallback has a header and one row per word`() {
        val mapping = AnkiFieldMapping()
        val header = AnkiNoteBuilder.tsvHeader(mapping).split("\t")
        assertEquals(AnkiField.entries.size, header.size)
        assertEquals("Word", header.first())

        val row = AnkiNoteBuilder.tsvRow(record.copy(meaning = "to eat\tverb"), mapping).split("\t")
        assertEquals("to eat verb", row[3])
        assertEquals("食べる", row[0])
    }

    @Test
    fun `field keys map back to enum for stored mapping json`() {
        assertEquals(AnkiField.PITCH, AnkiField.fromKey("pitch"))
        assertEquals(null, AnkiField.fromKey("nope"))
    }

    @Test
    fun `checksum matches the one Anki stores`() {
        // echo -n 映画 | sha1sum, first eight hex digits
        assertEquals(1734158461L, AnkiNoteBuilder.checksum("映画"))
    }

    @Test
    fun `the card templates only use fields Hiyori creates`() {
        val known = AnkiField.entries.map { it.defaultHeader } + "FrontSide"
        val used = Regex("""\{\{[#/]?([^}]+)\}\}""")
            .findAll(AnkiNoteBuilder.CARD_FRONT + AnkiNoteBuilder.CARD_BACK).map { it.groupValues[1] }
        assertEquals(emptyList<String>(), used.filterNot { it in known }.toList())
    }
}
