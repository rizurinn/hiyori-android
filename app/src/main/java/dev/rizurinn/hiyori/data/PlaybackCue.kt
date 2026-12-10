package dev.rizurinn.hiyori.data

/** Returns the cue that is active at [positionMs], after applying a subtitle offset.
 * A positive offset delays subtitles. Gaps intentionally return -1.
 */
fun findActiveCueIndex(
    cues: List<SubtitleCue>,
    positionMs: Long,
    subtitleOffsetMs: Long = 0L,
): Int {
    if (cues.isEmpty()) return -1
    val subtitleTime = positionMs - subtitleOffsetMs
    var low = 0
    var high = cues.lastIndex
    var candidate = -1
    while (low <= high) {
        val middle = (low + high).ushr(1)
        if (cues[middle].startMs <= subtitleTime) {
            candidate = middle
            low = middle + 1
        } else {
            high = middle - 1
        }
    }
    return candidate.takeIf { it >= 0 && subtitleTime < cues[it].endMs } ?: -1
}
