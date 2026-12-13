package dev.rizurinn.hiyori.hybrid

/**
 * Decides whether playback should start again when the activity returns to the foreground.
 *
 * Leaving the app pauses the player. Coming back must not un-pause a video the user paused
 * themselves, so only a run that was actually playing before the stop is resumed, once.
 */
internal class PlaybackResumeGate {
    private var resumePending = false

    fun onStop(isPlaying: Boolean) {
        resumePending = isPlaying
    }

    /** @return true when the caller should set `playWhenReady = true`. */
    fun onStart(): Boolean {
        val resume = resumePending
        resumePending = false
        return resume
    }
}
