package dev.rizurinn.hiyori.hybrid

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Pins rotation/re-attach resume: a recreated player view must continue, not restart. */
class PlayerStatePreservationTest {

    @Test
    fun `remembers and returns the resume point for a uri`() {
        val preserver = PlayerStatePreserver(clock = { 1_000L })
        preserver.remember("content://video/a.mp4", positionMs = 92_500L, playWhenReady = true)
        val snapshot = preserver.resumePointFor("content://video/a.mp4")
        assertEquals(92_500L, snapshot?.positionMs)
        assertTrue(snapshot?.playWhenReady == true)
    }

    @Test
    fun `unknown uri has no resume point`() {
        val preserver = PlayerStatePreserver(clock = { 0L })
        assertNull(preserver.resumePointFor("content://video/never-seen.mp4"))
    }

    @Test
    fun `paused at the very start is not worth resuming`() {
        val preserver = PlayerStatePreserver(clock = { 0L })
        preserver.remember("content://video/a.mp4", positionMs = 0L, playWhenReady = false)
        assertNull(preserver.resumePointFor("content://video/a.mp4"))
    }

    @Test
    fun `paused mid-video still resumes position`() {
        val preserver = PlayerStatePreserver(clock = { 0L })
        preserver.remember("content://video/a.mp4", positionMs = 45_000L, playWhenReady = false)
        val snapshot = preserver.resumePointFor("content://video/a.mp4")
        assertEquals(45_000L, snapshot?.positionMs)
        assertFalse(snapshot?.playWhenReady == true)
    }

    @Test
    fun `blank uris are never stored`() {
        val preserver = PlayerStatePreserver(clock = { 0L })
        preserver.remember("", positionMs = 10_000L, playWhenReady = true)
        assertNull(preserver.resumePointFor(""))
        assertNull(preserver.resumePointFor("   "))
    }

    @Test
    fun `negative positions are clamped to zero`() {
        val preserver = PlayerStatePreserver(clock = { 1_000L })
        preserver.remember("content://video/a.mp4", positionMs = -5L, playWhenReady = false)
        assertNull(preserver.resumePointFor("content://video/a.mp4"))
    }

    @Test
    fun `snapshots expire after the max age so a cold return starts fresh`() {
        val clock = arrayOf(0L)
        val preserver = PlayerStatePreserver(clock = { clock[0] })
        preserver.remember("content://video/a.mp4", positionMs = 30_000L, playWhenReady = true)
        clock[0] = 10L * 60 * 1000 + 1
        assertNull(preserver.resumePointFor("content://video/a.mp4"))
    }

    @Test
    fun `newest snapshot per uri wins`() {
        val preserver = PlayerStatePreserver(clock = { 0L })
        preserver.remember("content://video/a.mp4", positionMs = 10_000L, playWhenReady = true)
        preserver.remember("content://video/a.mp4", positionMs = 99_999L, playWhenReady = false)
        val snapshot = preserver.resumePointFor("content://video/a.mp4")
        assertEquals(99_999L, snapshot?.positionMs)
        assertFalse(snapshot?.playWhenReady == true)
    }

    @Test
    fun `clear drops the remembered position`() {
        val preserver = PlayerStatePreserver(clock = { 0L })
        preserver.remember("content://video/a.mp4", positionMs = 10_000L, playWhenReady = true)
        preserver.clear("content://video/a.mp4")
        assertNull(preserver.resumePointFor("content://video/a.mp4"))
    }
}
