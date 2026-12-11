package dev.rizurinn.hiyori.data

import dev.rizurinn.hiyori.data.lexicon.Lexicon

/**
 * Offline Japanese segmenter.
 *
 * A cue or paragraph is segmented by longest dictionary match, with Yomichan
 * deinflection used only to reach inflected forms (`食べさせられなかった` resolves to
 * `食べる`). Every step reads the memory-mapped lexicon, so a 10 000 line subtitle
 * track costs nothing until it is actually scrolled.
 *
 * Results are memoised in a bounded LRU ([cacheSize] sentences) so re-rendering a
 * subtitle list never re-tokenises. Thread-safe: the bridge calls it from one IO
 * thread, widget rebuilds may read the cache from another.
 */
class JapaneseSegmenter(
    private val lexicon: Lexicon,
    private val cacheSize: Int = 256,
    private val maxChars: Int = 12,
) {
    private val cache = object : LinkedHashMap<String, List<MorphemeToken>>(64, 0.75f, true) {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<String, List<MorphemeToken>>?) =
            size > cacheSize
    }

    /** Last characters any deinflection rule can match; prunes futile span probing. */
    private val ruleEndChars: Set<Char> = buildSet {
        DeinflectRules.reasons.forEach { reason ->
            reason.variants.forEach { variant -> variant.kanaIn.lastOrNull()?.let(::add) }
        }
    }

    fun tokenize(text: String): List<MorphemeToken> {
        if (text.isBlank()) return emptyList()
        synchronized(cache) { cache[text]?.let { return it } }
        val tokens = segment(text)
        synchronized(cache) { cache[text] = tokens }
        return tokens
    }

    fun cacheSize(): Int = synchronized(cache) { cache.size }

    private fun segment(text: String): List<MorphemeToken> {
        val tokens = ArrayList<MorphemeToken>(text.length / 2 + 1)
        var cursor = 0
        while (cursor < text.length) {
            val char = text[cursor]
            if (char.isWhitespace()) {
                cursor++
                continue
            }
            if (isAsciiWord(char)) {
                val start = cursor
                while (cursor < text.length && isAsciiWord(text[cursor])) cursor++
                val surface = text.substring(start, cursor)
                tokens += MorphemeToken(
                    surface = surface,
                    reading = surface,
                    baseForm = surface,
                    partOfSpeech = PartOfSpeech.OTHER,
                    startOffset = start,
                    endOffset = cursor,
                )
                continue
            }

            val match = longestMatch(text, cursor)
            if (match != null) {
                tokens += tokenFor(text, cursor, match)
                cursor = match.end
                continue
            }

            // Unknown single character: kanji reads as itself, punctuation is a symbol.
            val end = cursor + 1
            val surface = text.substring(cursor, end)
            tokens += MorphemeToken(
                surface = surface,
                reading = surface,
                baseForm = surface,
                partOfSpeech = if (RubyAligner.isKanji(char)) PartOfSpeech.NOUN else PartOfSpeech.SYMBOL,
                startOffset = cursor,
                endOffset = end,
            )
            cursor = end
        }
        return tokens
    }

    private class Match(val end: Int, val key: String, val depth: Int)

    /**
     * Longest span starting at [start] that resolves to a dictionary key: first the
     * plain lexicon walk, then deinflected spans longer than that walk.
     */
    private fun longestMatch(text: String, start: Int): Match? {
        val hardLimit = minOf(text.length, start + maxChars)
        val exactEnd = lexicon.longestMatch(text, start, maxChars)
        var best: Match? = null

        if (exactEnd > start) best = Match(exactEnd, text.substring(start, exactEnd), 0)

        for (end in hardLimit downTo start + 2) {
            if (best != null && end <= best.end) break
            if (!ruleEndChars.contains(text[end - 1])) continue
            val span = text.substring(start, end)
            val candidate = firstDictionaryForm(span) ?: continue
            best = Match(end, candidate.key, candidate.depth)
            break
        }
        return best
    }

    private class Candidate(val key: String, val depth: Int)

    private fun firstDictionaryForm(span: String): Candidate? {
        for (candidate in Deinflector.deinflect(span)) {
            if (candidate.depth == 0) continue
            if (lexicon.hasKey(candidate.term)) return Candidate(candidate.term, candidate.depth)
        }
        return null
    }

    private fun tokenFor(text: String, start: Int, match: Match): MorphemeToken {
        val surface = text.substring(start, match.end)
        val indexes = lexicon.lookup(match.key)
        val term = pickTerm(indexes, match)
        val reading = if (match.depth == 0 && surface == match.key) {
            term?.reading ?: surface
        } else {
            Deinflector.readingFor(surface, match.key, term?.reading ?: surface)
        }
        return MorphemeToken(
            surface = surface,
            reading = reading,
            baseForm = match.key,
            partOfSpeech = term?.partOfSpeech ?: PartOfSpeech.OTHER,
            startOffset = start,
            endOffset = match.end,
            pitchAccent = term?.pitchAccent ?: emptyList(),
            ruby = RubyAligner.align(surface, reading),
            deinflectionDepth = match.depth,
        )
    }

    private fun pickTerm(
        indexes: IntArray,
        match: Match,
    ): dev.rizurinn.hiyori.data.lexicon.LexiconTerm? {
        if (indexes.isEmpty()) return null
        val terms = indexes.map { lexicon.term(it) }.filterNotNull()
        if (terms.isEmpty()) return null
        if (match.depth == 0) return terms.first()
        // An inflected surface must land on a verb/adjective entry, not a homograph noun.
        return terms.firstOrNull { PartOfSpeech.deinflectionFlags(it.partOfSpeech) != 0 }
            ?: terms.first()
    }

    private fun isAsciiWord(char: Char): Boolean =
        char in 'a'..'z' || char in 'A'..'Z' || char in '0'..'9' || char == '\'' || char == '-'
}
