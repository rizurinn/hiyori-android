package dev.rizurinn.hiyori.hybrid

import dev.rizurinn.hiyori.data.dictionary.DictionaryHit
import dev.rizurinn.hiyori.data.dictionary.DictionaryInfo
import dev.rizurinn.hiyori.data.LookupEntry
import dev.rizurinn.hiyori.data.LookupResult
import dev.rizurinn.hiyori.data.MiningCard
import dev.rizurinn.hiyori.data.MorphemeToken
import dev.rizurinn.hiyori.data.RubyRunPayload
import dev.rizurinn.hiyori.data.StudyLanguage
import dev.rizurinn.hiyori.data.SubtitleCue
import dev.rizurinn.hiyori.data.WordToken
import dev.rizurinn.hiyori.data.wireName
import dev.rizurinn.hiyori.data.vocabulary.VocabularyRecord
import io.flutter.plugin.common.MethodCall

internal fun MethodCall.argumentsMap(): Map<*, *> = arguments as? Map<*, *> ?: emptyMap<String, Any?>()
internal fun MethodCall.string(key: String): String = argumentsMap()[key]?.toString().orEmpty()
internal fun MethodCall.long(key: String): Long = (argumentsMap()[key] as? Number)?.toLong() ?: 0L
internal fun MethodCall.bool(key: String): Boolean = argumentsMap()[key] as? Boolean ?: false
internal fun MethodCall.language(): StudyLanguage =
    runCatching { StudyLanguage.valueOf(string("language")) }.getOrDefault(StudyLanguage.JAPANESE)
internal val StudyLanguage.displayName: String
    get() = if (this == StudyLanguage.JAPANESE) "Jepang" else "Mandarin"
internal val StudyLanguage.bcp47: String
    get() = if (this == StudyLanguage.JAPANESE) "ja" else "zh"

internal fun MethodCall.toVocabularyRecord(): VocabularyRecord {
    val map = argumentsMap()
    return VocabularyRecord(
        id = long("id"),
        expression = string("expression"),
        reading = string("reading"),
        pitchAccent = (map["pitchAccent"] as? List<*>)?.mapNotNull { (it as? Number)?.toInt() }.orEmpty(),
        meaning = string("meaning"),
        sentence = string("sentence"),
        sourceTitle = string("sourceTitle"),
        startMs = long("startMs"),
        endMs = long("endMs"),
        language = string("language").ifBlank { "JAPANESE" },
        learningState = (map["learningState"] as? Number)?.toInt() ?: 0,
        aiTranslation = string("aiTranslation"),
    )
}

internal fun MethodCall.toMiningCard(): MiningCard = MiningCard(
    expression = string("expression"),
    reading = string("reading"),
    meaning = string("meaning"),
    sentence = string("sentence"),
    language = language(),
    sourceTitle = string("sourceTitle"),
    timestampMs = long("timestampMs"),
)

internal fun SubtitleCue.toPayload(): Map<String, Any?> = mapOf(
    "index" to index,
    "startMs" to startMs,
    "endMs" to endMs,
    "text" to text,
)

internal fun MorphemeToken.toWordToken(): WordToken = WordToken(
    surface = surface,
    reading = reading,
    baseForm = baseForm,
    partOfSpeech = partOfSpeech.wireName(),
    startOffset = startOffset,
    endOffset = endOffset,
    pitchAccent = pitchAccent,
    ruby = ruby.map { RubyRunPayload(it.text, it.reading, it.startOffset, it.endOffset) },
    deinflectionDepth = deinflectionDepth,
)

internal fun WordToken.toPayload(): Map<String, Any?> = mapOf(
    "surface" to surface,
    "reading" to reading,
    "baseForm" to baseForm,
    "partOfSpeech" to partOfSpeech,
    "startOffset" to startOffset,
    "endOffset" to endOffset,
    "pitchAccent" to pitchAccent,
    "ruby" to ruby.map(RubyRunPayload::toPayload),
    "deinflectionDepth" to deinflectionDepth,
)

internal fun RubyRunPayload.toPayload(): Map<String, Any?> = mapOf(
    "text" to text,
    "reading" to reading,
    "start" to start,
    "end" to end,
)

internal fun LookupResult.toPayload(): Map<String, Any?> = mapOf(
    "surface" to surface,
    "reading" to reading,
    "baseForm" to baseForm,
    "partOfSpeech" to partOfSpeech,
    "pitchAccent" to pitchAccent,
    "frequencyRank" to frequencyRank,
    "entries" to entries.map(LookupEntry::toPayload),
)

internal fun LookupEntry.toPayload(): Map<String, Any?> = mapOf(
    "dictionary" to dictionary,
    "tags" to tags,
    "meanings" to meanings,
)

internal fun DictionaryInfo.toPayload(): Map<String, Any?> = mapOf(
    "id" to id,
    "title" to title,
    "revision" to revision,
    "priority" to priority,
    "enabled" to enabled,
    "termCount" to termCount,
)

internal fun DictionaryHit.toPayload(): Map<String, Any?> = mapOf(
    "termId" to termId,
    "expression" to expression,
    "reading" to reading,
    "meanings" to meanings,
)

internal fun MiningCard.toPayload(): Map<String, Any?> = mapOf(
    "expression" to expression,
    "reading" to reading,
    "meaning" to meaning,
    "sentence" to sentence,
    "language" to language.name,
    "sourceTitle" to sourceTitle,
    "timestampMs" to timestampMs,
)
