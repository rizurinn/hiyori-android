package dev.rizurinn.hiyori.data

/** Splits a token's reading onto its kanji runs so furigana never sits over kana. */
object RubyAligner {

    /** Characters that take furigana; the mirror of [Deinflector.isKanji]. */
    fun isKanji(char: Char): Boolean = Deinflector.isKanji(char)

    /**
     * Returns the ruby runs of [surface] with [reading] distributed over the kanji
     * runs only. Kana runs come back with a blank reading, which the Flutter
     * renderer draws without ruby. A surface without kanji returns an empty list.
     */
    fun align(surface: String, reading: String): List<RubyRun> {
        if (surface.isEmpty() || reading.isEmpty()) return emptyList()
        if (surface.none { isKanji(it) }) return emptyList()
        if (surface.all { isKanji(it) }) {
            return listOf(RubyRun(surface, reading, 0, surface.length))
        }

        val runs = splitRuns(surface)
        val out = ArrayList<RubyRun>(runs.size)
        var readingCursor = 0
        var pendingKanji = runs.count { it.kanji }

        for ((index, run) in runs.withIndex()) {
            if (!run.kanji) {
                val match = reading.indexOf(run.text, readingCursor)
                if (match >= 0) readingCursor = match + run.text.length
                else readingCursor = (readingCursor + run.text.length).coerceAtMost(reading.length)
                out += RubyRun(run.text, "", run.start, run.end)
                continue
            }

            pendingKanji--
            val next = runs.drop(index + 1).firstOrNull { !it.kanji }
            val boundary = if (next == null) {
                reading.length
            } else {
                val match = reading.indexOf(next.text, readingCursor)
                when {
                    match >= 0 -> match
                    pendingKanji == 0 -> reading.length
                    else -> (readingCursor + (reading.length - readingCursor) / (pendingKanji + 1))
                        .coerceAtMost(reading.length)
                }
            }
            val slice = reading.substring(readingCursor, boundary.coerceAtLeast(readingCursor))
            readingCursor = boundary.coerceAtLeast(readingCursor)
            out += RubyRun(run.text, slice, run.start, run.end)
        }
        return out
    }

    private class Run(val text: String, val kanji: Boolean, val start: Int, val end: Int)

    private fun splitRuns(surface: String): List<Run> {
        val runs = ArrayList<Run>(4)
        var start = 0
        var current = isKanji(surface[0])
        for (index in 1 until surface.length) {
            val kanji = isKanji(surface[index])
            if (kanji != current) {
                runs += Run(surface.substring(start, index), current, start, index)
                start = index
                current = kanji
            }
        }
        runs += Run(surface.substring(start), current, start, surface.length)
        return runs
    }
}
