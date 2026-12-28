// Copyright (C) 2016-2022 Yomichan Authors, and the jidoujisho authors. GPL-3.0, see LICENSE.
package dev.rizurinn.hiyori.data

/**
 * Yomichan-compatible Japanese deinflector.
 *
 * Ported from `jidoujisho/yuuna/lib/src/language/implementations/japanese_language.dart`
 * (`Deinflector.deinflect`), which is itself a port of Yomichan's
 * `ext/js/language/deinflector.js`. The rules come from [DeinflectRules].
 *
 * Expansion is breadth-first over a growing list, exactly like the reference: every
 * variant that applies to an already-produced candidate is appended, with the
 * outermost suffix (the most recent person/tense marker) recorded first.
 */
object Deinflector {

    /** One deinflected candidate together with the chain that produced it. */
    data class Deinflection(
        val term: String,
        val rules: Int,
        val reasons: List<String>,
        val depth: Int,
    )

    private class NormalizedVariant(
        val kanaIn: String,
        val kanaOut: String,
        val rulesIn: Int,
        val rulesOut: Int,
    )

    private class NormalizedReason(val name: String, val variants: List<NormalizedVariant>)

    private val reasons: List<NormalizedReason> = DeinflectRules.reasons.map { reason ->
        NormalizedReason(
            reason.name,
            reason.variants.map { NormalizedVariant(it.kanaIn, it.kanaOut, it.rulesIn, it.rulesOut) },
        )
    }

    /**
     * All candidates for [source], the source itself first (`rules == 0`, empty reasons).
     *
     * The result is bounded: Yomichan chains rarely go deeper than five steps and we
     * stop at [maxDepth]; duplicates are removed so dictionary probing stays linear.
     */
    fun deinflect(source: String, maxDepth: Int = 5): List<Deinflection> {
        val results = ArrayList<Deinflection>(24)
        // Yomichan dedupes on term *and* rule set: the same surface reached by a
        // different inflection path can unlock a further step (られる -> v1 vs v5).
        val seen = HashSet<String>()
        results += Deinflection(source, 0, emptyList(), 0)
        seen += source + "|0"
        var index = 0
        while (index < results.size) {
            val current = results[index++]
            if (current.depth >= maxDepth) continue
            for (reason in reasons) {
                for (variant in reason.variants) {
                    if ((current.rules != 0 && (current.rules and variant.rulesIn) == 0) ||
                        !current.term.endsWith(variant.kanaIn)
                    ) {
                        continue
                    }
                    val nextLength =
                        current.term.length - variant.kanaIn.length + variant.kanaOut.length
                    if (nextLength <= 0) continue
                    val term = current.term.substring(0, current.term.length - variant.kanaIn.length) +
                        variant.kanaOut
                    if (!seen.add(term + "|" + variant.rulesOut)) continue
                    results += Deinflection(
                        term = term,
                        rules = variant.rulesOut,
                        reasons = listOf(reason.name) + current.reasons,
                        depth = current.depth + 1,
                    )
                }
            }
        }
        return results
    }

    /**
     * The reading of an inflected [surface] given its dictionary form [expression]
     * and that form's [reading].
     *
     * Conjugation only rewrites the kana tail of a word, so the kana before that tail
     * is stable: `食べる / たべる` plus `食べました` yields `たべました`, and
     * `行く / いく` plus `行った` yields `いった`.
     */
    fun readingFor(surface: String, expression: String, reading: String): String {
        if (surface == expression) return reading
        if (reading.isBlank()) return surface
        // Kana-only words read as themselves; only kanji stems need the lemma reading.
        if (surface.none { isKanji(it) }) return surface
        val surfaceKana = surface.takeLastWhile { !isKanji(it) }
        if (surfaceKana.isEmpty()) return reading
        val lemmaKana = expression.takeLastWhile { !isKanji(it) }
        val stable = reading.dropLast(lemmaKana.length.coerceAtMost(reading.length))
        return stable + surfaceKana
    }

    internal fun isKanji(char: Char): Boolean {
        val code = char.code
        return code in 0x4E00..0x9FFF || code in 0x3400..0x4DBF || code == 0x3005 || code == 0x3007
    }
}
