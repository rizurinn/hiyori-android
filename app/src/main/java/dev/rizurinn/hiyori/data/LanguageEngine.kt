package dev.rizurinn.hiyori.data

import java.text.BreakIterator
import java.util.Locale

enum class StudyLanguage(val label: String, val nativeLabel: String) {
    JAPANESE("Japanese", "日本語"),
    MANDARIN("Mandarin", "中文"),
}

data class WordToken(
    val surface: String,
    val reading: String = "",
    val shortMeaning: String = "",
)

data class DictionaryEntry(
    val surface: String,
    val reading: String,
    val meanings: List<String>,
    val tags: List<String> = emptyList(),
    val note: String = "",
)

/**
 * Boundary interface for future native tokenizers and downloaded dictionary packs.
 * The MVP uses deterministic on-device fallbacks so UI, subtitles and mining work
 * without a server. Replace FallbackLanguageEngine without touching the player UI.
 */
interface LanguageEngine {
    fun tokenize(text: String, language: StudyLanguage): List<WordToken>
    fun lookup(surface: String, language: StudyLanguage): DictionaryEntry?
}

class FallbackLanguageEngine : LanguageEngine {
    private val japanese = mapOf(
        "今日" to DictionaryEntry("今日", "きょう", listOf("today", "this day"), listOf("noun", "JLPT N5")),
        "天気" to DictionaryEntry("天気", "てんき", listOf("weather"), listOf("noun", "JLPT N5")),
        "いい" to DictionaryEntry("いい", "いい", listOf("good", "fine", "pleasant"), listOf("i-adjective")),
        "ですね" to DictionaryEntry("ですね", "ですね", listOf("isn't it?", "right?"), listOf("expression")),
        "勉強" to DictionaryEntry("勉強", "べんきょう", listOf("study", "diligence"), listOf("noun", "suru verb")),
        "日本語" to DictionaryEntry("日本語", "にほんご", listOf("Japanese language"), listOf("noun")),
        "一緒に" to DictionaryEntry("一緒に", "いっしょに", listOf("together"), listOf("adverb")),
        "頑張りましょう" to DictionaryEntry("頑張りましょう", "がんばりましょう", listOf("let's do our best"), listOf("expression")),
    )
    private val mandarin = mapOf(
        "今天" to DictionaryEntry("今天", "jīntiān", listOf("today"), listOf("HSK 1")),
        "天气" to DictionaryEntry("天气", "tiānqì", listOf("weather"), listOf("HSK 2")),
        "很好" to DictionaryEntry("很好", "hěn hǎo", listOf("very good", "fine"), listOf("HSK 1")),
        "我们" to DictionaryEntry("我们", "wǒmen", listOf("we", "us"), listOf("HSK 1")),
        "一起" to DictionaryEntry("一起", "yìqǐ", listOf("together"), listOf("HSK 1")),
        "学习" to DictionaryEntry("学习", "xuéxí", listOf("to study", "to learn"), listOf("HSK 1")),
        "中文" to DictionaryEntry("中文", "Zhōngwén", listOf("Chinese language"), listOf("HSK 1")),
    )

    override fun tokenize(text: String, language: StudyLanguage): List<WordToken> {
        val dictionary = if (language == StudyLanguage.JAPANESE) japanese else mandarin
        val tokens = mutableListOf<WordToken>()
        var cursor = 0
        val keys = dictionary.keys.sortedByDescending { it.length }
        while (cursor < text.length) {
            val char = text[cursor]
            if (char.isWhitespace()) {
                cursor++
                continue
            }
            val match = keys.firstOrNull { text.startsWith(it, cursor) }
            if (match != null) {
                val entry = dictionary.getValue(match)
                tokens += WordToken(match, entry.reading, entry.meanings.first())
                cursor += match.length
                continue
            }
            if (char.isLetterOrDigit() && char.code < 128) {
                val end = text.indexOfFirstFrom(cursor) { !it.isLetterOrDigit() && it != '\'' }
                val token = text.substring(cursor, if (end == -1) text.length else end)
                tokens += WordToken(token)
                cursor += token.length
                continue
            }
            tokens += WordToken(char.toString())
            cursor++
        }
        return tokens
    }

    override fun lookup(surface: String, language: StudyLanguage): DictionaryEntry? {
        val dictionary = if (language == StudyLanguage.JAPANESE) japanese else mandarin
        return dictionary[surface] ?: dictionary.entries.firstOrNull {
            surface.contains(it.key) || it.key.contains(surface)
        }?.value
    }

    private fun String.indexOfFirstFrom(start: Int, predicate: (Char) -> Boolean): Int {
        for (index in start until length) if (predicate(this[index])) return index
        return -1
    }
}
