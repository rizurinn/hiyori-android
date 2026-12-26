package dev.rizurinn.hiyori.data

import java.util.Locale
import kotlin.math.abs

data class SubtitleCue(
    val index: Int,
    val startMs: Long,
    val endMs: Long,
    val text: String,
)

/**
 * Parses subtitle text for Hiyori's interactive transcript.
 *
 * ASS styling remains in the original file and is rendered by Media3. This parser extracts clean
 * dialogue for lookup, transcript navigation, and sentence mining. JPSC/JPCH scripts commonly put
 * Japanese and Chinese dialogue in styles such as JP, JP-Screen, CN, or CHS; when a preferred
 * language is supplied only that language is exposed in the interactive transcript.
 */
object SubtitleParser {
    // ART turns a PatternSyntaxException raised while a class initializer runs into
    // ExceptionInInitializerError for the whole file, which killed playback on device whenever an
    // .ass file was opened. Every pattern is therefore compiled on first use inside runCatching and
    // falls back to a never-matching pattern, so a hostile pattern can never fail class loading.
    // Literal braces are always escaped (`\{`, `\}`) instead of relying on lenient brace parsing.
    private val srtTimePattern by lazy { safeRegex("(\\d{1,3}):(\\d{2}):(\\d{2})[,.](\\d{3})") }
    private val vttTimePattern by lazy { safeRegex("(?:(\\d{1,3}):)?(\\d{2}):(\\d{2})[.](\\d{3})") }
    private val assTimePattern by lazy { safeRegex("(\\d{1,3}):(\\d{2}):(\\d{2})(?:[.](\\d{1,3}))?") }
    // Decode entities after removing real subtitle tags so literal escaped text such as
    // &lt;学習&gt; remains visible instead of being mistaken for markup.
    private val markupPattern by lazy {
        safeRegex(
            "<(?:(?:/?(?:i|b|u|font|ruby|rt|c)(?:\\s+[^>]*)?)|(?:/?v(?:\\s+[^>]+)?))>",
            setOf(RegexOption.IGNORE_CASE),
        )
    }
    // {\i1}, {\pos(100,200)}, {\an8} and nested {\fnArial\{x\}} override blocks. Escaped braces
    // inside a block are consumed too, so a lone "}" never leaks into the transcript.
    private val assOverridePattern by lazy { safeRegex("\\{(?:\\\\[{}]|[^}])*\\}") }
    private val blockSeparator by lazy { safeRegex("\\n{2,}") }
    private val asciiSeparator by lazy { safeRegex("[^a-z0-9]+") }
    private val eventsHeaderPattern by lazy {
        safeRegex("^\\s*\\[Events\\]\\s*$", setOf(RegexOption.IGNORE_CASE, RegexOption.MULTILINE))
    }
    private val dialogueHeaderPattern by lazy {
        safeRegex("^\\s*Dialogue:", setOf(RegexOption.IGNORE_CASE, RegexOption.MULTILINE))
    }

    private val neverMatch by lazy { "(?!)".toRegex() }

    private fun safeRegex(source: String, options: Set<RegexOption> = emptySet()): Regex =
        runCatching { Regex(source, options) }.getOrElse { neverMatch }

    fun parse(
        input: String,
        fileName: String? = null,
        preferredLanguage: StudyLanguage? = null,
    ): List<SubtitleCue> {
        val format = when {
            fileName.hasExtension("ass", "ssa") || looksLikeAss(input) -> "ASS/SSA"
            fileName.hasExtension("vtt") || input.trimStart('\uFEFF', ' ', '\r', '\n')
                .startsWith("WEBVTT", ignoreCase = true) -> "VTT"
            else -> "SRT"
        }
        return runCatching {
            when (format) {
                "ASS/SSA" -> parseAss(input, preferredLanguage)
                "VTT" -> parseVtt(input)
                else -> parseSrt(input)
            }.joinSplitLines()
        }.getOrElse { error ->
            // Malformed files still parse to an empty transcript; an internal failure (a broken
            // pattern or a wildly malformed file) is reported instead of taking down the process.
            throw IllegalArgumentException(
                "Subtitle $format tidak dapat dibaca: ${error.message ?: error.javaClass.simpleName}",
                error,
            )
        }
    }

    /**
     * Broadcast ASS files store the two rows of one caption as two events with the same times, which
     * cuts sentences in half for translation and mining. A second row that opens with a speaker or
     * thought mark belongs to someone else and stays separate.
     */
    private fun List<SubtitleCue>.joinSplitLines(): List<SubtitleCue> =
        fold(ArrayList<SubtitleCue>(size)) { joined, cue ->
            val last = joined.lastOrNull()
            if (last != null && abs(cue.startMs - last.startMs) <= SAME_TIME_MS &&
                abs(cue.endMs - last.endMs) <= SAME_TIME_MS && cue.text.first() !in NEW_SPEAKER_MARKS
            ) {
                joined[joined.lastIndex] = last.copy(text = "${last.text} ${cue.text}")
            } else {
                joined += cue
            }
            joined
        }

    fun parseSrt(input: String): List<SubtitleCue> = normalise(input)
        .trim()
        .takeIf(String::isNotEmpty)
        ?.split(blockSeparator)
        .orEmpty()
        .mapNotNull(::parseSrtBlock)
        .filter(::isValidCue)
        .sortedBy(SubtitleCue::startMs)
        .withFallbackIndices()

    fun parseVtt(input: String): List<SubtitleCue> {
        val blocks = normalise(input)
            .lineSequence()
            .dropWhile { it.isBlank() || it.trimStart('\uFEFF').startsWith("WEBVTT", ignoreCase = true) }
            .joinToString("\n")
            .trim()
            .takeIf(String::isNotEmpty)
            ?.split(blockSeparator)
            .orEmpty()

        return blocks.mapNotNull { block ->
            val lines = block.lines().filter(String::isNotBlank)
            if (lines.isEmpty() || lines.first().startsWith("NOTE", ignoreCase = true)) return@mapNotNull null
            val timeLineIndex = lines.indexOfFirst { "-->" in it }
            if (timeLineIndex < 0) return@mapNotNull null
            val range = lines[timeLineIndex].split("-->", limit = 2)
            if (range.size != 2) return@mapNotNull null
            val start = parseVttTime(range[0].trim()) ?: return@mapNotNull null
            val end = parseVttTime(range[1].trim().substringBefore(' ')) ?: return@mapNotNull null
            val text = cleanMarkup(lines.drop(timeLineIndex + 1).joinToString("\n"))
            SubtitleCue(0, start, end, text)
        }.filter(::isValidCue).sortedBy(SubtitleCue::startMs).withFallbackIndices()
    }

    /** Parse Advanced SubStation Alpha and legacy SubStation Alpha event sections. */
    fun parseAss(input: String, preferredLanguage: StudyLanguage? = null): List<SubtitleCue> {
        val lines = normalise(input).lines()
        var inEvents = false
        var fields = DEFAULT_ASS_FIELDS
        val rows = mutableListOf<AssRow>()

        for (rawLine in lines) {
            val line = rawLine.trimStart('\uFEFF').trim()
            if (line.startsWith("[")) {
                inEvents = line.equals("[Events]", ignoreCase = true)
                continue
            }
            if (!inEvents) continue
            when {
                line.startsWith("Format:", ignoreCase = true) -> {
                    fields = line.substringAfter(':').split(',').map { it.trim().lowercase(Locale.ROOT) }
                }
                line.startsWith("Dialogue:", ignoreCase = true) -> {
                    parseAssRow(line.substringAfter(':'), fields)?.let(rows::add)
                }
            }
        }

        return selectLanguageRows(rows, preferredLanguage)
            .map { row -> SubtitleCue(0, row.startMs, row.endMs, cleanAssText(row.text)) }
            .filter(::isValidCue)
            .distinctBy { Triple(it.startMs, it.endMs, it.text) }
            .sortedWith(compareBy<SubtitleCue> { it.startMs }.thenBy { it.endMs })
            .withFallbackIndices()
    }

    private fun parseSrtBlock(block: String): SubtitleCue? {
        val lines = block.lines().filter(String::isNotBlank)
        if (lines.isEmpty()) return null
        val timeLineIndex = lines.indexOfFirst { "-->" in it }
        if (timeLineIndex < 0) return null
        val range = lines[timeLineIndex].split("-->", limit = 2)
        if (range.size != 2) return null
        val start = parseSrtTime(range[0].trim()) ?: return null
        val end = parseSrtTime(range[1].trim().substringBefore(' ')) ?: return null
        val index = lines.getOrNull(timeLineIndex - 1)?.trim()?.toIntOrNull() ?: 0
        val text = cleanMarkup(lines.drop(timeLineIndex + 1).joinToString("\n"))
        return SubtitleCue(index, start, end, text)
    }

    private fun parseAssRow(value: String, fields: List<String>): AssRow? {
        if (fields.isEmpty()) return null
        val rawValues = value.trimStart().split(',')
        val textIndex = fields.indexOf("text")
        if (textIndex < 0 || rawValues.size < fields.size) return null
        // Text normally is the final ASS field, but honour the declared Format even when it is not.
        // The number of fields after Text tells us which comma-separated values belong to the suffix;
        // everything in between is dialogue text and may itself contain commas.
        val suffixSize = fields.lastIndex - textIndex
        val textEndExclusive = rawValues.size - suffixSize
        if (textEndExclusive <= textIndex) return null
        fun field(name: String): String {
            val index = fields.indexOf(name)
            if (index < 0) return ""
            return when {
                index < textIndex -> rawValues.getOrNull(index)
                index == textIndex -> rawValues.subList(textIndex, textEndExclusive).joinToString(",")
                else -> rawValues.getOrNull(textEndExclusive + index - textIndex - 1)
            }.orEmpty().trim()
        }
        val start = parseAssTime(field("start")) ?: return null
        val end = parseAssTime(field("end")) ?: return null
        return AssRow(start, end, field("style"), field("effect"), field("text"))
    }

    private fun selectLanguageRows(rows: List<AssRow>, language: StudyLanguage?): List<AssRow> {
        val dialogue = rows.filterNot(::isNonDialogueRow)
        if (language == null || dialogue.isEmpty()) return dialogue
        val matching = dialogue.filter { styleLanguage(it.style) == language }
        if (matching.isNotEmpty()) return matching
        // Ordinary ASS files often only use "Default". Fall back to unclassified rows, but never
        // silently expose the opposite language from an explicitly tagged JP/CN script.
        return dialogue.filter { styleLanguage(it.style) == null }
    }

    internal fun styleLanguage(style: String): StudyLanguage? {
        val raw = style.lowercase(Locale.ROOT)
        val asciiParts = raw.replace(asciiSeparator, "-").trim('-').split('-').filter(String::isNotBlank)
        return when {
            asciiParts.any { it in JAPANESE_STYLE_MARKERS } || JAPANESE_TEXT_MARKERS.any(raw::contains) ->
                StudyLanguage.JAPANESE
            asciiParts.any { it in CHINESE_STYLE_MARKERS } || CHINESE_TEXT_MARKERS.any(raw::contains) ->
                StudyLanguage.MANDARIN
            else -> null
        }
    }

    private fun isNonDialogueRow(row: AssRow): Boolean {
        val key = "${row.style} ${row.effect}".lowercase(Locale.ROOT)
        return NON_DIALOGUE_MARKERS.any(key::contains)
    }

    private fun cleanAssText(value: String): String = value
        .replace(assOverridePattern, "")
        .replace("\\N", "\n")
        .replace("\\n", "\n")
        .replace("\\h", " ")
        .let(::cleanMarkup)

    private fun cleanMarkup(value: String): String = value
        .replace(markupPattern, "")
        .let(::decodeEntities)
        .lines()
        .map(String::trim)
        .filter(String::isNotEmpty)
        .joinToString(" ")

    private fun decodeEntities(value: String): String = value
        .replace("&nbsp;", " ", ignoreCase = true)
        .replace("&amp;", "&", ignoreCase = true)
        .replace("&lt;", "<", ignoreCase = true)
        .replace("&gt;", ">", ignoreCase = true)

    private fun parseSrtTime(value: String): Long? {
        val match = srtTimePattern.matchEntire(value) ?: return null
        return toMs(match.groupValues[1], match.groupValues[2], match.groupValues[3], match.groupValues[4])
    }

    private fun parseVttTime(value: String): Long? {
        val match = vttTimePattern.matchEntire(value) ?: return null
        return toMs(match.groupValues[1].ifBlank { "0" }, match.groupValues[2], match.groupValues[3], match.groupValues[4])
    }

    private fun parseAssTime(value: String): Long? {
        val match = assTimePattern.matchEntire(value) ?: return null
        val fraction = match.groupValues[4].ifBlank { "0" }.padEnd(3, '0').take(3)
        return toMs(match.groupValues[1], match.groupValues[2], match.groupValues[3], fraction)
    }

    private fun toMs(hours: String, minutes: String, seconds: String, millis: String): Long? = runCatching {
        (((hours.toLong() * 60 + minutes.toLong()) * 60 + seconds.toLong()) * 1000 + millis.toLong())
    }.getOrNull()

    private fun isValidCue(cue: SubtitleCue): Boolean = cue.startMs >= 0 && cue.endMs > cue.startMs && cue.text.isNotBlank()
    private fun normalise(input: String): String = input.removePrefix("\uFEFF").replace("\r\n", "\n").replace('\r', '\n')
    private fun looksLikeAss(input: String): Boolean =
        eventsHeaderPattern.containsMatchIn(input) && dialogueHeaderPattern.containsMatchIn(input)
    private fun String?.hasExtension(vararg extensions: String): Boolean {
        val name = this?.lowercase(Locale.ROOT) ?: return false
        return extensions.any { name.endsWith(".$it") }
    }
    private fun List<SubtitleCue>.withFallbackIndices(): List<SubtitleCue> =
        mapIndexed { index, cue -> if (cue.index > 0) cue else cue.copy(index = index + 1) }

    private data class AssRow(
        val startMs: Long,
        val endMs: Long,
        val style: String,
        val effect: String,
        val text: String,
    )

    private const val SAME_TIME_MS = 60L
    private const val NEW_SPEAKER_MARKS = "（(《［[【〈<♪♬-‐–—・➡"

    private val DEFAULT_ASS_FIELDS = listOf(
        "layer", "start", "end", "style", "name", "marginl", "marginr", "marginv", "effect", "text",
    )
    private val JAPANESE_STYLE_MARKERS = setOf("jp", "jpn", "ja", "japanese")
    private val CHINESE_STYLE_MARKERS = setOf("cn", "ch", "chi", "chs", "cht", "sc", "tc", "zh", "zhs", "zht", "chinese")
    private val JAPANESE_TEXT_MARKERS = setOf("日本語", "日文")
    private val CHINESE_TEXT_MARKERS = setOf("中文", "简体", "繁體", "繁体")
    // Do not filter "screen" or "effect" globally: JPSC commonly uses dialogue styles such as
    // JP-Screen and may carry ASS effects while still containing useful spoken dialogue.
    private val NON_DIALOGUE_MARKERS = listOf("staff", "title", "sign", "comment", "note", "logo")
}
