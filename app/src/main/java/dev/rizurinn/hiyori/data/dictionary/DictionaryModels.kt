package dev.rizurinn.hiyori.data.dictionary

import dev.rizurinn.hiyori.data.PartOfSpeech

/** A dictionary registered in the offline store. */
data class DictionaryInfo(
    val id: Long,
    val title: String,
    val revision: String?,
    val priority: Int,
    val enabled: Boolean,
    val termCount: Int = 0,
)

/** One dictionary row returned for a tapped token. */
data class DictionaryHit(
    val termId: Long,
    val dictionaryId: Long,
    val dictionaryTitle: String,
    val expression: String,
    val reading: String,
    val partOfSpeech: PartOfSpeech,
    val tags: List<String>,
    val pitchAccent: List<Int>,
    val meanings: List<String>,
    val frequencyRank: Int,
    val dictionaryPriority: Int,
    val score: Int = 0,
)

/**
 * What the reader asked the dictionary for: the tapped [surface], every deinflected
 * lemma that resolves to a dictionary form, and the token's POS (used as a soft
 * constraint, never as a filter: a homograph noun is still worth showing).
 */
data class DictionaryQuery(
    val surface: String,
    val lemmas: List<String>,
    val partOfSpeech: PartOfSpeech? = null,
)

/**
 * Ranking, kept as pure Kotlin so it can be tested without Android.
 *
 * Order (highest first):
 * 1. exact expression / reading match on the surface or a deinflected lemma,
 * 2. part-of-speech compatibility with the tokenizer,
 * 3. lower `frequency_rank` (more common words first),
 * 4. higher dictionary priority,
 * 5. stable term id.
 */
object DictionaryRanker {

    fun rank(hits: List<DictionaryHit>, query: DictionaryQuery, limit: Int = 25): List<DictionaryHit> {
        val surface = query.surface
        val lemmas = query.lemmas.filter { it.isNotBlank() }
        val scored = hits.map { hit -> hit.copy(score = score(hit, surface, lemmas, query.partOfSpeech)) }
        return scored.sortedWith(
            compareByDescending<DictionaryHit> { it.score }
                .thenBy { it.frequencyRank }
                .thenByDescending { it.dictionaryPriority }
                .thenBy { it.termId },
        ).take(limit)
    }

    fun score(
        hit: DictionaryHit,
        surface: String,
        lemmas: List<String>,
        pos: PartOfSpeech?,
    ): Int {
        var score = 0
        if (hit.expression == surface) score += 1000
        if (lemmas.any { it == hit.expression }) score += 850
        if (hit.reading == surface) score += 700
        if (lemmas.any { it == hit.reading }) score += 500
        if (surface.isNotEmpty() && hit.expression.startsWith(surface)) score += 220
        if (lemmas.any { surface.isNotEmpty() && it.startsWith(surface) }) score += 150
        if (surface.isNotEmpty() && hit.reading.startsWith(surface)) score += 120

        if (pos != null && pos != PartOfSpeech.OTHER) {
            if (hit.partOfSpeech == pos) score += 120
            else if (PartOfSpeech.deinflectionFlags(hit.partOfSpeech) and
                PartOfSpeech.deinflectionFlags(pos) != 0
            ) {
                score += 90
            }
        }
        // Nudge very common words above rare homographs even when the match is equal.
        score += when {
            hit.frequencyRank <= 3 -> 40
            hit.frequencyRank <= 100 -> 20
            else -> 0
        }
        return score
    }
}
