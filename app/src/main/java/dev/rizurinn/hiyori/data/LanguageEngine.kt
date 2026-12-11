package dev.rizurinn.hiyori.data

enum class StudyLanguage(val label: String, val nativeLabel: String) {
    JAPANESE("Japanese", "日本語"),
    MANDARIN("Mandarin", "中文"),
    ;

    companion object {
        fun fromWire(value: String?): StudyLanguage =
            if (value == "mandarin") MANDARIN else JAPANESE
    }
}

/** Ruby run as sent to Flutter (`text` is the surface slice). */
data class RubyRunPayload(
    val text: String,
    val reading: String,
    val start: Int,
    val end: Int,
)

/**
 * A tokenised word as the Flutter reader consumes it: the surface span, its kana
 * reading, the dictionary lemma behind an inflected surface, ruby runs over the kanji
 * only, and pitch accent when the dictionary has it.
 */
data class WordToken(
    val surface: String,
    val reading: String = "",
    val baseForm: String = "",
    val partOfSpeech: String = "other",
    val startOffset: Int = 0,
    val endOffset: Int = 0,
    val pitchAccent: List<Int> = emptyList(),
    val ruby: List<RubyRunPayload> = emptyList(),
    val deinflectionDepth: Int = 0,
)

/** One dictionary's grouped definitions for the tapped word. */
data class LookupEntry(
    val dictionary: String,
    val tags: List<String>,
    val meanings: List<String>,
)

/** Everything the instant-lookup sheet renders for one tap. */
data class LookupResult(
    val surface: String,
    val reading: String,
    val baseForm: String,
    val partOfSpeech: String,
    val pitchAccent: List<Int>,
    val frequencyRank: Int,
    val entries: List<LookupEntry>,
)
