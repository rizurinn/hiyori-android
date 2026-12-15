package dev.rizurinn.hiyori.hybrid

import java.util.concurrent.ConcurrentHashMap

/** One remembered playback position, captured before a player view is torn down. */
data class PlayerStateSnapshot(
    val uri: String,
    val positionMs: Long,
    val playWhenReady: Boolean,
    val savedAtMs: Long,
)

/**
 * Remembers where each video was playing so a recreated player view (view re-attach,
 * orientation rebuild) resumes seamlessly instead of restarting at 00:00 paused.
 *
 * In-process only: a cold app start intentionally ignores these and defers to the
 * persisted progress in [dev.rizurinn.hiyori.data.LocalStore].
 */
class PlayerStatePreserver(
    private val clock: () -> Long = System::currentTimeMillis,
    private val maxAgeMs: Long = DEFAULT_MAX_AGE_MS,
) {
    private val snapshots = ConcurrentHashMap<String, PlayerStateSnapshot>()

    fun remember(uri: String, positionMs: Long, playWhenReady: Boolean) {
        if (uri.isBlank()) return
        snapshots[uri] = PlayerStateSnapshot(
            uri = uri,
            positionMs = positionMs.coerceAtLeast(0L),
            playWhenReady = playWhenReady,
            savedAtMs = clock(),
        )
    }

    /** The snapshot for [uri], or null when missing, stale, or paused at the very start. */
    fun resumePointFor(uri: String): PlayerStateSnapshot? {
        val snapshot = snapshots[uri] ?: return null
        if (clock() - snapshot.savedAtMs > maxAgeMs) {
            snapshots.remove(uri)
            return null
        }
        if (snapshot.positionMs <= 0L && !snapshot.playWhenReady) return null
        return snapshot
    }

    fun clear(uri: String) {
        snapshots.remove(uri)
    }

    private companion object {
        const val DEFAULT_MAX_AGE_MS = 10L * 60 * 1000
    }
}
