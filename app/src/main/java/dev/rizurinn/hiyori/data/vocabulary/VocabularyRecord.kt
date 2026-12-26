package dev.rizurinn.hiyori.data.vocabulary

import dev.rizurinn.hiyori.data.dictionary.MiniJson

/**
 * Learning state, matching `miteiru`'s `state0`/`state1`/`state2` triad:
 * `0` still unknown, `1` learning, `2` known.
 */
object LearningState {
    const val NEW = 0
    const val LEARNING = 1
    const val KNOWN = 2

    fun label(state: Int): String = when (state) {
        LEARNING -> "learning"
        KNOWN -> "known"
        else -> "new"
    }

    fun clamp(state: Int): Int = state.coerceIn(NEW, KNOWN)

    /**
     * The state after AnkiDroid reports [anki], where [lastAnki] is what it reported before. Progress in
     * Anki raises the word and a lapse lowers it again, but a state the learner chose by hand stays.
     */
    fun afterReview(current: Int, lastAnki: Int, anki: Int): Int = when {
        anki > lastAnki -> maxOf(current, anki)
        anki < lastAnki && current == lastAnki -> anki
        else -> current
    }
}

/**
 * A mined word together with the subtitle line it came from.
 *
 * [startMs]/[endMs] are the cue boundaries of the source sentence, so a card can
 * be replayed, screenshotted or clipped later; [sourceTitle] names the media.
 */
data class VocabularyRecord(
    val id: Long = 0,
    val expression: String,
    val reading: String = "",
    val pitchAccent: List<Int> = emptyList(),
    val meaning: String = "",
    val sentence: String = "",
    val sourceTitle: String = "",
    val startMs: Long = 0,
    val endMs: Long = 0,
    val language: String = "JAPANESE",
    val learningState: Int = LearningState.NEW,
    val createdAt: Long = 0,
    val updatedAt: Long = 0,
    /** Optional cached AI contextual translation attached at mining time. */
    val aiTranslation: String = "",
)

/** Pure (de)serialisation so migration and backup can be tested off-device. */
object VocabularyCodec {

    fun toMap(record: VocabularyRecord): Map<String, Any?> = mapOf(
        "id" to record.id,
        "expression" to record.expression,
        "reading" to record.reading,
        "pitchAccent" to record.pitchAccent,
        "meaning" to record.meaning,
        "sentence" to record.sentence,
        "sourceTitle" to record.sourceTitle,
        "startMs" to record.startMs,
        "endMs" to record.endMs,
        "language" to record.language,
        "learningState" to record.learningState,
        "createdAt" to record.createdAt,
        "updatedAt" to record.updatedAt,
        "aiTranslation" to record.aiTranslation,
    )

    fun fromMap(map: Map<*, *>): VocabularyRecord? {
        val expression = map["expression"]?.toString().orEmpty()
        if (expression.isBlank()) return null
        return VocabularyRecord(
            id = (map["id"] as? Number)?.toLong() ?: 0,
            expression = expression,
            reading = map["reading"]?.toString().orEmpty(),
            pitchAccent = (map["pitchAccent"] as? List<*>)
                ?.mapNotNull { (it as? Number)?.toInt() }
                .orEmpty(),
            meaning = map["meaning"]?.toString().orEmpty(),
            sentence = map["sentence"]?.toString().orEmpty(),
            sourceTitle = map["sourceTitle"]?.toString().orEmpty(),
            startMs = (map["startMs"] as? Number)?.toLong() ?: 0,
            endMs = (map["endMs"] as? Number)?.toLong() ?: 0,
            language = map["language"]?.toString() ?: "JAPANESE",
            learningState = LearningState.clamp((map["learningState"] as? Number)?.toInt() ?: 0),
            createdAt = (map["createdAt"] as? Number)?.toLong() ?: 0,
            updatedAt = (map["updatedAt"] as? Number)?.toLong() ?: 0,
            aiTranslation = map["aiTranslation"]?.toString().orEmpty(),
        )
    }

    /** Portable backup format: `{"version":1,"cards":[...]}`. */
    fun toJson(records: List<VocabularyRecord>): String {
        val cards = records.joinToString(",") { record ->
            val pitch = record.pitchAccent.joinToString(",")
            buildString {
                append('{')
                append("\"expression\":").append(quote(record.expression)).append(',')
                append("\"reading\":").append(quote(record.reading)).append(',')
                append("\"pitchAccent\":[").append(pitch).append("],")
                append("\"meaning\":").append(quote(record.meaning)).append(',')
                append("\"sentence\":").append(quote(record.sentence)).append(',')
                append("\"sourceTitle\":").append(quote(record.sourceTitle)).append(',')
                append("\"startMs\":").append(record.startMs).append(',')
                append("\"endMs\":").append(record.endMs).append(',')
                append("\"language\":").append(quote(record.language)).append(',')
                append("\"learningState\":").append(record.learningState).append(',')
                append("\"createdAt\":").append(record.createdAt).append(',')
                append("\"aiTranslation\":").append(quote(record.aiTranslation))
                append('}')
            }
        }
        return """{"version":1,"cards":[$cards]}"""
    }

    fun fromJson(json: String): List<VocabularyRecord> {
        val root = MiniJson.objectOrNull(json) ?: run {
            // Also accept a bare array (older exports).
            val array = MiniJson.arrayOrNull(json) ?: return emptyList()
            return array.mapNotNull { (it as? Map<*, *>)?.let(::fromMap) }
        }
        val cards = root["cards"] as? List<*> ?: return emptyList()
        return cards.mapNotNull { (it as? Map<*, *>)?.let(::fromMap) }
    }

    /**
     * Migrates the pre-M4 `LocalStore` cards (`MiningCard` JSON) without loss.
     * `timestampMs` becomes the cue start, the state starts unknown.
     */
    fun fromLegacyCards(json: String?): List<VocabularyRecord> {
        if (json.isNullOrBlank()) return emptyList()
        val array = MiniJson.arrayOrNull(json) ?: return emptyList()
        return array.mapNotNull { item ->
            val map = item as? Map<*, *> ?: return@mapNotNull null
            val expression = map["expression"]?.toString().orEmpty()
            if (expression.isBlank()) return@mapNotNull null
            val timestamp = (map["timestampMs"] as? Number)?.toLong() ?: 0
            VocabularyRecord(
                expression = expression,
                reading = map["reading"]?.toString().orEmpty(),
                meaning = map["meaning"]?.toString().orEmpty(),
                sentence = map["sentence"]?.toString().orEmpty(),
                sourceTitle = map["sourceTitle"]?.toString().orEmpty(),
                startMs = timestamp,
                endMs = timestamp,
                language = map["language"]?.toString() ?: "JAPANESE",
                learningState = LearningState.NEW,
            )
        }
    }

    /** Case-insensitive search over word, reading, meaning and sentence. */
    fun search(
        records: List<VocabularyRecord>,
        query: String,
        state: Int? = null,
    ): List<VocabularyRecord> {
        val needle = query.trim().lowercase()
        return records.filter { record ->
            (state == null || record.learningState == state) &&
                (needle.isEmpty() ||
                    record.expression.lowercase().contains(needle) ||
                    record.reading.lowercase().contains(needle) ||
                    record.meaning.lowercase().contains(needle) ||
                    record.sentence.lowercase().contains(needle))
        }
    }

    private fun quote(value: String): String = buildString {
        append('"')
        for (char in value) {
            when (char) {
                '"' -> append("\\\"")
                '\\' -> append("\\\\")
                '\n' -> append("\\n")
                '\r' -> append("\\r")
                '\t' -> append("\\t")
                else -> append(char)
            }
        }
        append('"')
    }
}
