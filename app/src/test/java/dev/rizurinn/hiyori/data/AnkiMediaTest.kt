package dev.rizurinn.hiyori.data

import dev.rizurinn.hiyori.data.anki.AnkiField
import dev.rizurinn.hiyori.data.anki.AnkiFieldMapping
import dev.rizurinn.hiyori.data.anki.AnkiMediaExtractor
import dev.rizurinn.hiyori.data.anki.AnkiNoteBuilder
import dev.rizurinn.hiyori.data.vocabulary.VocabularyRecord
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class AnkiMediaTest {

    private val record = VocabularyRecord(
        expression = "日和",
        reading = "ひより",
        pitchAccent = listOf(1),
        meaning = "fine weather",
        sentence = "今日はいい日和ですね。",
        sourceTitle = "Episode 01.mkv",
        startMs = 12_000,
        endMs = 16_000,
        aiTranslation = "Hari ini cuacanya bagus.",
    )

    @Test
    fun `cue range is padded on both sides and clamped to the media`() {
        val range = AnkiMediaExtractor.clampedRange(12_000, 16_000, durationMs = 1_500_000)
        assertEquals(11_750L, range.first)
        assertEquals(16_250L, range.last)

        val atZero = AnkiMediaExtractor.clampedRange(100, 900, durationMs = 60_000)
        assertEquals(0L, atZero.first)

        val atEnd = AnkiMediaExtractor.clampedRange(59_900, 60_000, durationMs = 60_000)
        assertEquals(60_000L, atEnd.last)
    }

    @Test
    fun `unknown duration leaves the end unbounded and empty ranges collapse`() {
        val unknown = AnkiMediaExtractor.clampedRange(1_000, 2_000, durationMs = 0)
        assertEquals(750L, unknown.first)
        assertEquals(2_250L, unknown.last)

        assertTrue(AnkiMediaExtractor.clampedRange(0, 0, 0, 0).isEmpty())
    }

    @Test
    fun `padded end never precedes the start`() {
        val inverted = AnkiMediaExtractor.clampedRange(5_000, 2_000, durationMs = 60_000)
        assertEquals(4_750L, inverted.first)
        assertEquals(5_250L, inverted.last)
        assertFalse(inverted.isEmpty())
    }

    @Test
    fun `new media fields carry audio image and ai translation`() {
        assertEquals("ai_translation", AnkiField.AI_TRANSLATION.key)
        assertEquals("audio", AnkiField.AUDIO.key)
        assertEquals("image", AnkiField.IMAGE.key)
        assertTrue(AnkiField.entries.contains(AnkiField.AI_TRANSLATION))

        val mapping = AnkiFieldMapping(
            deckName = "Hiyori",
            noteType = "Hiyori Sentence",
            fields = AnkiField.entries.associateWith { "${it.key}_field" },
        )
        val media = AnkiNoteBuilder.MinedMedia(
            audioFileName = "clip.m4a",
            imageFileName = "frame.jpg",
        )
        val fields = AnkiNoteBuilder.buildFields(record, mapping, media)

        assertEquals("Hari ini cuacanya bagus.", fields["ai_translation_field"])
        assertEquals("[sound:clip.m4a]", fields["audio_field"])
        assertEquals("<img src=\"frame.jpg\">", fields["image_field"])
    }

    @Test
    fun `missing media leaves empty placeholders instead of stale references`() {
        val mapping = AnkiFieldMapping(
            deckName = "Hiyori",
            noteType = "Hiyori Sentence",
            fields = AnkiField.entries.associateWith { it.key },
        )

        val fields = AnkiNoteBuilder.buildFields(record, mapping)

        assertEquals("\u200B", fields["audio"])
        assertEquals("\u200B", fields["image"])
        assertEquals("Hari ini cuacanya bagus.", fields["ai_translation"])
    }

    @Test
    fun `ordered values follow the note type field order with media`() {
        val mapping = AnkiFieldMapping(
            deckName = "Hiyori",
            noteType = "Hiyori Sentence",
            fields = AnkiField.entries.associateWith { it.key },
        )
        val media = AnkiNoteBuilder.MinedMedia(
            audioFileName = "clip.m4a",
            imageFileName = "frame.jpg",
        )

        val values = AnkiNoteBuilder.orderedValues(
            record,
            mapping,
            listOf("word", "sentence", "audio", "image", "ai_translation"),
            media,
        )

        assertEquals(
            listOf("日和", "今日はいい日和ですね。", "[sound:clip.m4a]", "<img src=\"frame.jpg\">", "Hari ini cuacanya bagus."),
            values.toList(),
        )
    }

    @Test
    fun `decoded audio becomes a playable mono wav`() {
        val stereo = java.nio.ByteBuffer.allocate(8).order(java.nio.ByteOrder.LITTLE_ENDIAN)
            .putShort(100).putShort(300).putShort(-32768).putShort(-32768).array()
        val file = java.io.File.createTempFile("clip", ".wav").apply { writeBytes(dev.rizurinn.hiyori.data.anki.AnkiMediaExtractor.monoWav(stereo, 2, 48_000)) }
        javax.sound.sampled.AudioSystem.getAudioInputStream(file).use { audio ->
            assertEquals(1, audio.format.channels)
            assertEquals(48_000f, audio.format.sampleRate)
            assertEquals(2L, audio.frameLength)
            val samples = java.nio.ByteBuffer.wrap(audio.readBytes()).order(java.nio.ByteOrder.LITTLE_ENDIAN).asShortBuffer()
            assertEquals(listOf<Short>(200, -32768), listOf(samples.get(), samples.get()))
        }
        file.delete()
    }
}
