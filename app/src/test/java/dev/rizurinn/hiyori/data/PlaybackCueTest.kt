package dev.rizurinn.hiyori.data

import dev.rizurinn.hiyori.hybrid.PlaybackResumeGate
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class PlaybackCueTest {
    private val cues = listOf(
        SubtitleCue(1, 1_000L, 2_000L, "one"),
        SubtitleCue(2, 3_000L, 4_000L, "two"),
        SubtitleCue(3, 4_000L, 5_000L, "three"),
    )

    @Test
    fun returnsMinusOneBeforeFirstCueAndInsideGap() {
        assertEquals(-1, findActiveCueIndex(cues, 500L))
        assertEquals(-1, findActiveCueIndex(cues, 2_500L))
    }

    @Test
    fun usesStartInclusiveAndEndExclusiveRanges() {
        assertEquals(0, findActiveCueIndex(cues, 1_000L))
        assertEquals(-1, findActiveCueIndex(cues, 2_000L))
        assertEquals(2, findActiveCueIndex(cues, 4_000L))
    }

    @Test
    fun positiveOffsetDelaysSubtitle() {
        assertEquals(-1, findActiveCueIndex(cues, 1_000L, subtitleOffsetMs = 500L))
        assertEquals(0, findActiveCueIndex(cues, 1_500L, subtitleOffsetMs = 500L))
    }

    @Test
    fun negativeOffsetAdvancesSubtitle() {
        assertEquals(0, findActiveCueIndex(cues, 500L, subtitleOffsetMs = -500L))
    }

    @Test
    fun emptyInputReturnsMinusOne() {
        assertEquals(-1, findActiveCueIndex(emptyList(), 1_000L))
    }

    @Test
    fun leavingTheAppResumesOnlyPlaybackThatWasRunning() {
        val gate = PlaybackResumeGate()
        gate.onStop(isPlaying = true)
        assertTrue(gate.onStart())
        assertFalse("the resume is consumed once", gate.onStart())

        gate.onStop(isPlaying = false)
        assertFalse("a video the user paused stays paused", gate.onStart())
    }
}
