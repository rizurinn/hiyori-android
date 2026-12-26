package dev.rizurinn.hiyori.data.anki

import dev.rizurinn.hiyori.data.vocabulary.VocabularyRecord

/** The note fields Hiyori can fill, mirroring jidoujisho's export field set. */
enum class AnkiField(val key: String, val defaultHeader: String, val description: String) {
    WORD("word", "Word", "Target expression"),
    READING("reading", "Reading", "Kana reading"),
    PITCH("pitch", "Pitch Accent", "Mora contour (HTML) + pattern"),
    MEANING("meaning", "Meaning", "Dictionary definition"),
    SENTENCE("sentence", "Sentence", "Full source line"),
    SOURCE("source", "Source", "Media title"),
    TIMESTAMP("timestamp", "Timestamp", "Cue start-end, e.g. 01:24-01:27"),
    EXTRA("extra", "Extra", "Context note (ruby / manual note)"),
    AI_TRANSLATION("ai_translation", "AI Translation", "Contextual AI translation of the line"),
    AUDIO("audio", "Audio", "Trimmed cue audio clip ([sound:...])"),
    IMAGE("image", "Image", "Video frame at the cue start (<img ...>)"),
    ;

    companion object {
        fun fromKey(key: String?): AnkiField? = entries.firstOrNull { it.key == key }
    }
}

/** Deck + note type choice plus the Anki field name each value goes to. */
data class AnkiFieldMapping(
    val deckName: String = DEFAULT_DECK,
    val noteType: String = DEFAULT_NOTE_TYPE,
    val fields: Map<AnkiField, String> = emptyMap(),
) {
    fun headerFor(field: AnkiField): String =
        fields[field]?.takeIf { it.isNotBlank() } ?: field.defaultHeader

    companion object {
        const val DEFAULT_DECK = "Hiyori"
        const val DEFAULT_NOTE_TYPE = "Hiyori"
    }
}

sealed interface AnkiStatus {
    data object Ready : AnkiStatus
    data object NotInstalled : AnkiStatus
    data object PermissionMissing : AnkiStatus
    data class Error(val message: String) : AnkiStatus
}

/**
 * Builds the Anki note payload. Pure, so the field mapping and the pitch HTML
 * are unit tested without AnkiDroid or a device.
 *
 * An empty first field becomes a zero-width space because Anki requires one. Other empty
 * fields stay empty in notes, so `{{#Field}}` sections of a template can hide them.
 */
object AnkiNoteBuilder {

    private const val ZERO_WIDTH = "\u200B"

    /** Media files already imported into AnkiDroid's collection, by stored name. */
    data class MinedMedia(val audioFileName: String? = null, val imageFileName: String? = null) {
        val isEmpty: Boolean get() = audioFileName.isNullOrBlank() && imageFileName.isNullOrBlank()
    }

    fun buildFields(
        record: VocabularyRecord,
        mapping: AnkiFieldMapping,
        media: MinedMedia? = null,
    ): Map<String, String> {
        val values = mapOf(
            AnkiField.WORD to record.expression,
            AnkiField.READING to record.reading,
            AnkiField.PITCH to pitchDisplay(record.pitchAccent, record.reading),
            AnkiField.MEANING to record.meaning,
            AnkiField.SENTENCE to record.sentence,
            AnkiField.SOURCE to record.sourceTitle,
            AnkiField.TIMESTAMP to timestampRange(record.startMs, record.endMs),
            AnkiField.EXTRA to "",
            AnkiField.AI_TRANSLATION to record.aiTranslation,
            AnkiField.AUDIO to media?.audioFileName?.takeIf { it.isNotBlank() }
                ?.let { "[sound:$it]" }
                .orEmpty(),
            AnkiField.IMAGE to media?.imageFileName?.takeIf { it.isNotBlank() }
                ?.let { "<img src=\"$it\">" }
                .orEmpty(),
        )
        return AnkiField.entries.associate { field ->
            mapping.headerFor(field) to (values[field].orEmpty().ifBlank { ZERO_WIDTH })
        }
    }

    /** Field values in the note type's own field order. */
    fun orderedValues(
        record: VocabularyRecord,
        mapping: AnkiFieldMapping,
        noteFields: List<String>,
        media: MinedMedia? = null,
    ): Array<String> {
        val byHeader = buildFields(record, mapping, media)
        if (noteFields.isEmpty()) return byHeader.values.toTypedArray()
        return noteFields.mapIndexed { index, header ->
            val value = byHeader[header] ?: ZERO_WIDTH
            if (index > 0 && value == ZERO_WIDTH) "" else value
        }.toTypedArray()
    }

    private val markup = Regex("<[^>]*>|&nbsp;|$ZERO_WIDTH")

    /** A field as the learner reads it; Anki's editor may wrap a word in HTML. */
    fun plainText(field: String): String = field.replace(markup, "").trim()

    /** Anki's `csum`: the first 32 bits of the first field's SHA-1. */
    fun checksum(field: String): Long =
        java.security.MessageDigest.getInstance("SHA-1").digest(field.toByteArray(Charsets.UTF_8))
            .take(4).fold(0L) { sum, byte -> (sum shl 8) or (byte.toLong() and 0xff) }

    const val CARD_CSS = ".card{font-family:sans-serif;font-size:20px;text-align:center;padding:12px}" +
        ".word{font-size:44px}.muted{opacity:.65;font-size:16px}img{max-width:100%;border-radius:8px}"
    const val CARD_FRONT = "<div class=word>{{Word}}</div><p>{{Sentence}}</p>"
    const val CARD_BACK = "{{FrontSide}}<hr id=answer><div>{{Reading}}</div>" +
        "{{#Pitch Accent}}<div>{{Pitch Accent}}</div>{{/Pitch Accent}}<p>{{Meaning}}</p>" +
        "{{#AI Translation}}<p>{{AI Translation}}</p>{{/AI Translation}}" +
        "{{#Audio}}{{Audio}}{{/Audio}}{{#Image}}<div>{{Image}}</div>{{/Image}}" +
        "<p class=muted>{{Source}} {{Timestamp}}</p>"

    /** Human readable pitch: `Heiban 0`, `Atamadaka 1`, ... with HTML contour. */
    fun pitchDisplay(positions: List<Int>, reading: String): String {
        val accent = positions.firstOrNull() ?: return ""
        if (reading.isEmpty()) return accent.toString()
        val mora = moraSplit(reading)
        val pattern = pitchPattern(accent, mora.size)
        return "${pattern.label} ${accent} ${pitchHtml(accent, mora)}".trim()
    }

    fun pitchHtml(accent: Int, mora: List<String>): String {
        if (mora.isEmpty()) return ""
        return mora.mapIndexed { index, char ->
            // Port of miteiru's isMoraHigh: heiban rises after the first mora,
            // atamadaka keeps only the first high, nakadaka/odaka keep 2..accent.
            val high = when {
                accent <= 0 -> index >= 1
                accent == 1 -> index == 0
                else -> index in 1 until accent
            }
            val style = when {
                index == accent - 1 && accent > 0 ->
                    "text-decoration:underline;font-weight:600;"
                high -> "border-top:2px solid #7a7a7a;padding-top:2px;"
                else -> "padding-top:2px;"
            }
            "<span style=\"$style\">$char</span>"
        }.joinToString("")
    }

    /**
     * Splits kana into mora. Small ゃゅょ and ぁぃぅぇぉ merge into the previous mora,
     * but っ/ッ (促音) is a mora of its own, so がっこう has four: が・っ・こ・う.
     * Matches `miteiru/main/language/pitchAccent.ts` (`splitIntoMorae`), whose small
     * kana set deliberately leaves out っ.
     */
    fun moraSplit(reading: String): List<String> {
        val small = "ゃゅょぁぃぅぇぉゎゕゖャュョァィゥェォヮヵヶ"
        val mora = ArrayList<String>()
        for (char in reading) {
            if (mora.isNotEmpty() && small.contains(char)) {
                mora[mora.size - 1] = mora.last() + char
            } else {
                mora += char.toString()
            }
        }
        return mora
    }

    fun pitchPattern(accent: Int, moraCount: Int): PitchPattern = when {
        accent <= 0 -> PitchPattern.HEIBAN
        accent == 1 -> PitchPattern.ATAMADAKA
        accent >= moraCount -> PitchPattern.ODAKA
        else -> PitchPattern.NAKADAKA
    }

    fun timestampRange(startMs: Long, endMs: Long): String =
        if (endMs > startMs) "${clock(startMs)}-${
            clock(endMs)
        }" else clock(startMs)

    fun clock(ms: Long): String {
        val total = (ms / 1000).coerceAtLeast(0)
        val minutes = total / 60
        val seconds = total % 60
        return "%d:%02d".format(minutes, seconds)
    }

    /** TSV row for the CSV/JSON fallback deck; tabs and newlines are flattened. */
    fun tsvRow(record: VocabularyRecord, mapping: AnkiFieldMapping): String =
        AnkiField.entries
            .joinToString("\t") { field ->
                val value = buildFields(record, mapping)[mapping.headerFor(field)].orEmpty()
                value.replace("\t", " ").replace("\n", "<br>")
            }

    fun tsvHeader(mapping: AnkiFieldMapping): String =
        AnkiField.entries.joinToString("\t") { mapping.headerFor(it) }
}

enum class PitchPattern(val label: String) {
    HEIBAN("Heiban"),
    ATAMADAKA("Atamadaka"),
    NAKADAKA("Nakadaka"),
    ODAKA("Odaka"),
}
