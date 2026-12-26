package dev.rizurinn.hiyori.hybrid

import android.content.Context
import android.content.ContextWrapper
import android.graphics.Color
import android.graphics.Typeface
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.util.TypedValue
import android.view.View
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.common.PlaybackException
import androidx.media3.common.PlaybackParameters
import androidx.media3.common.Player
import androidx.media3.common.TrackSelectionOverride
import androidx.media3.common.Tracks
import androidx.media3.common.VideoSize
import androidx.media3.common.util.UnstableApi
import androidx.media3.common.util.Util
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.ui.AspectRatioFrameLayout
import androidx.media3.ui.CaptionStyleCompat
import androidx.media3.ui.PlayerView
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.LifecycleOwner
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory

@androidx.annotation.OptIn(UnstableApi::class)
class HiyoriPlayerViewFactory(
    private val context: Context,
    private val messenger: BinaryMessenger,
) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView = HiyoriPlayerView(
        context = context,
        messenger = messenger,
        viewId = viewId,
        creationParams = args as? Map<*, *>,
    )

    companion object {
        const val VIEW_TYPE = "dev.rizurinn.hiyori/player"
    }
}

@UnstableApi
private class HiyoriPlayerView(
    context: Context,
    messenger: BinaryMessenger,
    private val viewId: Int,
    creationParams: Map<*, *>?,
) : PlatformView, MethodChannel.MethodCallHandler {
    private val hostContext = context
    private val player = ExoPlayer.Builder(context).build()
    private val playerView = PlayerView(context).apply {
        player = this@HiyoriPlayerView.player
        useController = false
        // PlayerView's default surface is SURFACE_TYPE_SURFACE_VIEW; it is private API to set it
        // from code, so the decoder keeps writing straight to a Surface instead of compositing
        // through the view hierarchy the way a TextureView would.
        // Hiyori renders subtitles in Flutter so embedded MKV softsubs never double-render.
        subtitleView?.visibility = View.GONE
        setShowBuffering(PlayerView.SHOW_BUFFERING_WHEN_PLAYING)
        resizeMode = AspectRatioFrameLayout.RESIZE_MODE_FIT
        keepScreenOn = true
    }
    private val channel = MethodChannel(messenger, "dev.rizurinn.hiyori/player/$viewId")
    private var currentUri: String? = null
    private var externalSubtitle: SubtitleSource? = null
    private var resizeMode = AspectRatioFrameLayout.RESIZE_MODE_FIT
    private var selectedTextTrack: TrackKey? = null
    private var textTracksDisabled = false
    private var subtitleScale = DEFAULT_SUBTITLE_SCALE
    private var subtitleBottomPadding = DEFAULT_SUBTITLE_BOTTOM_PADDING
    private var playbackSpeed = 1f
    private val resumeGate = PlaybackResumeGate()
    private val progressHandler = Handler(Looper.getMainLooper())
    private val progressTicker = object : Runnable {
        override fun run() {
            emitProgress()
            progressHandler.postDelayed(this, PROGRESS_INTERVAL_MS)
        }
    }

    // Position memory shared by every player view instance of this process: the
    // whole point is to hand state from a dying instance to its replacement.
    private val statePreserver = SHARED_STATE_PRESERVER

    private val lifecycleObserver = LifecycleEventObserver { _, event ->
        when (event) {
            Lifecycle.Event.ON_STOP -> {
                resumeGate.onStop(isPlaying())
                if (isPlaying()) player.playWhenReady = false
            }
            Lifecycle.Event.ON_START -> if (resumeGate.onStart()) {
                player.playWhenReady = true
            }
            else -> Unit
        }
    }

    init {
        channel.setMethodCallHandler(this)
        applySubtitleStyle()
        hostLifecycle()?.addObserver(lifecycleObserver)
        player.addListener(
            object : Player.Listener {
                override fun onTracksChanged(tracks: Tracks) {
                    selectedTextTrack = findSelectedTextTrack()
                    updateSubtitleViewVisibility()
                }

                // Flutter's HUD mirrors ExoPlayer instead of guessing: every play/pause, buffering
                // or ended transition is pushed so the button never shows a stale icon.
                override fun onIsPlayingChanged(isPlaying: Boolean) {
                    emitPlaybackState()
                    emitProgress()
                }

                override fun onPlayWhenReadyChanged(playWhenReady: Boolean, reason: Int) = emitPlaybackState()

                override fun onPlaybackStateChanged(playbackState: Int) {
                    emitPlaybackState()
                    emitProgress()
                }

                override fun onPositionDiscontinuity(
                    oldPosition: Player.PositionInfo,
                    newPosition: Player.PositionInfo,
                    reason: Int,
                ) = emitProgress()

                override fun onPlaybackParametersChanged(playbackParameters: PlaybackParameters) =
                    emitPlaybackState()

                override fun onPlayerError(error: PlaybackException) {
                    emitPlayerEvent(
                        "playerError",
                        mapOf(
                            "code" to error.errorCodeName,
                            "message" to (error.message ?: "Video tidak dapat diputar."),
                        ),
                    )
                }

                // Auto-PiP needs the video's aspect ratio so the floating window never
                // letterboxes; also pushed on every size change for seamless resize.
                override fun onVideoSizeChanged(videoSize: VideoSize) {
                    emitPlayerEvent(
                        "videoSizeChanged",
                        mapOf(
                            "width" to videoSize.width,
                            "height" to videoSize.height,
                        ),
                    )
                }
            },
        )
        creationParams?.get("uri")?.toString()?.takeIf(String::isNotBlank)?.let { uri ->
            val saved = statePreserver.resumePointFor(uri)
            setMedia(uri, saved?.positionMs ?: 0L)
            saved?.let { player.playWhenReady = it.playWhenReady }
        }
        progressHandler.post(progressTicker)
    }

    private fun emitProgress() {
        emitPlayerEvent(
            "playbackProgress",
            mapOf(
                "positionMs" to player.currentPosition.coerceAtLeast(0L),
                "durationMs" to if (player.duration == C.TIME_UNSET || player.duration < 0L) {
                    0L
                } else {
                    player.duration
                },
                "isPlaying" to isPlaying(),
                "playbackState" to player.playbackState,
            ),
        )
    }

    private fun emitPlaybackState() {
        emitPlayerEvent(
            "playbackStateChanged",
            mapOf(
                "isPlaying" to isPlaying(),
                "playbackState" to player.playbackState,
                "speed" to player.playbackParameters.speed,
            ),
        )
    }

    private fun emitPlayerEvent(event: String, payload: Map<String, Any?>) {
        playerView.post {
            channel.invokeMethod(event, mapOf("viewId" to viewId) + payload)
        }
    }

    override fun getView(): View = playerView

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        runCatching {
            val args = call.arguments as? Map<*, *> ?: emptyMap<String, Any?>()
            when (call.method) {
                "setMedia" -> setMedia(
                    args["uri"]?.toString().orEmpty(),
                    (args["resumeMs"] as? Number)?.toLong() ?: 0L,
                )
                "setExternalSubtitle" -> setExternalSubtitle(
                    uri = args["uri"]?.toString(),
                    mimeType = args["mimeType"]?.toString(),
                    language = args["language"]?.toString(),
                    label = args["label"]?.toString(),
                )
                "clearExternalSubtitle" -> {
                    externalSubtitle = null
                    selectedTextTrack = null
                    textTracksDisabled = false
                    updateSubtitleViewVisibility()
                    rebuildMedia(player.currentPosition, player.playWhenReady)
                }
                "play" -> player.play()
                "pause" -> player.pause()
                "togglePlayPause" -> Util.handlePlayPauseButtonAction(player)
                "seekTo" -> player.seekTo((args["positionMs"] as? Number)?.toLong()?.coerceAtLeast(0L) ?: 0L)
                "seekBy" -> player.seekTo(
                    (player.currentPosition + ((args["deltaMs"] as? Number)?.toLong() ?: 0L))
                        .coerceIn(0L, safeDuration()),
                )
                "setSpeed", "setPlaybackSpeed" -> {
                    val speed = ((args["speed"] as? Number)?.toFloat() ?: 1f).coerceIn(0.25f, 3f)
                    playbackSpeed = speed
                    player.playbackParameters = PlaybackParameters(speed)
                }
                "setVolume" -> player.volume = ((args["volume"] as? Number)?.toFloat() ?: 1f).coerceIn(0f, 1f)
                "cycleResizeMode" -> {
                    resizeMode = when (resizeMode) {
                        AspectRatioFrameLayout.RESIZE_MODE_FIT -> AspectRatioFrameLayout.RESIZE_MODE_ZOOM
                        AspectRatioFrameLayout.RESIZE_MODE_ZOOM -> AspectRatioFrameLayout.RESIZE_MODE_FILL
                        else -> AspectRatioFrameLayout.RESIZE_MODE_FIT
                    }
                    playerView.resizeMode = resizeMode
                    resizeModeName()
                }
                "setResizeMode" -> {
                    resizeMode = when (args["mode"]?.toString()?.uppercase()) {
                        "ZOOM" -> AspectRatioFrameLayout.RESIZE_MODE_ZOOM
                        "FILL" -> AspectRatioFrameLayout.RESIZE_MODE_FILL
                        else -> AspectRatioFrameLayout.RESIZE_MODE_FIT
                    }
                    playerView.resizeMode = resizeMode
                }
                "getTextTracks" -> textTracksPayload()
                "selectTextTrack" -> selectTextTrack(
                    (args["groupIndex"] as? Number)?.toInt() ?: -1,
                    (args["trackIndex"] as? Number)?.toInt() ?: -1,
                )
                "disableTextTracks" -> {
                    textTracksDisabled = true
                    player.trackSelectionParameters = player.trackSelectionParameters
                        .buildUpon()
                        .setTrackTypeDisabled(C.TRACK_TYPE_TEXT, true)
                        .clearOverridesOfType(C.TRACK_TYPE_TEXT)
                        .build()
                    selectedTextTrack = null
                    updateSubtitleViewVisibility()
                }
                // Landscape shows its own seek feedback instead of the spinner.
                "setShowBuffering" -> playerView.setShowBuffering(
                    if (args["enabled"] != false) PlayerView.SHOW_BUFFERING_WHEN_PLAYING else PlayerView.SHOW_BUFFERING_NEVER,
                )
                "setSubtitleViewEnabled" -> {
                    // Kept for channel compatibility. Visibility is derived from the selected source:
                    // embedded tracks use Media3, while parsed external files use Hiyori's overlay.
                    updateSubtitleViewVisibility(args["enabled"] != false)
                }
                "setSubtitleStyle" -> {
                    subtitleScale = ((args["scale"] as? Number)?.toFloat() ?: DEFAULT_SUBTITLE_SCALE)
                        .coerceIn(0.75f, 2f)
                    subtitleBottomPadding =
                        ((args["bottomPadding"] as? Number)?.toFloat() ?: DEFAULT_SUBTITLE_BOTTOM_PADDING)
                            .coerceIn(0.02f, 0.45f)
                    applySubtitleStyle()
                }
                "getState" -> statePayload()
                else -> return result.notImplemented()
            }
        }.onSuccess { reply ->
            // StandardMessageCodec has no Kotlin Unit type: all void commands must return null.
            result.success(if (reply === Unit) null else reply)
        }.onFailure {
            result.error("PLAYER", it.message ?: it.javaClass.simpleName, null)
        }
    }

    private fun setMedia(uri: String, resumeMs: Long) {
        require(uri.isNotBlank()) { "URI video kosong." }
        if (uri == currentUri) {
            if (resumeMs > 0L) player.seekTo(resumeMs)
            return
        }
        // Switching videos: remember where the old one stopped so a rebuild can resume.
        currentUri?.takeIf(String::isNotBlank)?.let { oldUri ->
            runCatching { statePreserver.remember(oldUri, player.currentPosition, player.playWhenReady) }
        }
        currentUri = uri
        rebuildMedia(resumeMs.coerceAtLeast(0L), false)
    }

    private fun setExternalSubtitle(uri: String?, mimeType: String?, language: String?, label: String?) {
        externalSubtitle = uri?.takeIf(String::isNotBlank)?.let {
            SubtitleSource(
                uri = it,
                mimeType = mimeType?.takeIf(String::isNotBlank) ?: inferSubtitleMimeType(it),
                language = language,
                label = label,
            )
        }
        selectedTextTrack = null
        textTracksDisabled = false
        updateSubtitleViewVisibility()
        rebuildMedia(player.currentPosition, player.playWhenReady)
    }

    private fun rebuildMedia(positionMs: Long, playWhenReady: Boolean) {
        val videoUri = currentUri ?: return
        val builder = MediaItem.Builder().setUri(Uri.parse(videoUri))
        externalSubtitle?.let { source ->
            val config = MediaItem.SubtitleConfiguration.Builder(Uri.parse(source.uri))
                .setId(EXTERNAL_SUBTITLE_ID)
                .setMimeType(source.mimeType)
                .setLanguage(source.language)
                .setLabel(source.label ?: "External subtitle")
                .setSelectionFlags(C.SELECTION_FLAG_DEFAULT)
                .build()
            builder.setSubtitleConfigurations(listOf(config))
        }
        selectedTextTrack = null
        textTracksDisabled = false
        player.trackSelectionParameters = player.trackSelectionParameters
            .buildUpon()
            .setTrackTypeDisabled(C.TRACK_TYPE_TEXT, false)
            .build()
        updateSubtitleViewVisibility()
        player.setMediaItem(builder.build(), positionMs.coerceAtLeast(0L))
        player.prepare()
        // The chosen speed survives cue jumps and a new subtitle track.
        player.playbackParameters = PlaybackParameters(playbackSpeed)
        player.playWhenReady = playWhenReady
    }

    private fun selectTextTrack(groupIndex: Int, trackIndex: Int): Boolean {
        val group = player.currentTracks.groups.getOrNull(groupIndex) ?: return false
        if (group.type != C.TRACK_TYPE_TEXT || trackIndex !in 0 until group.length) return false
        textTracksDisabled = false
        player.trackSelectionParameters = player.trackSelectionParameters
            .buildUpon()
            .setTrackTypeDisabled(C.TRACK_TYPE_TEXT, false)
            .clearOverridesOfType(C.TRACK_TYPE_TEXT)
            .addOverride(TrackSelectionOverride(group.mediaTrackGroup, trackIndex))
            .build()
        selectedTextTrack = TrackKey(groupIndex, trackIndex)
        updateSubtitleViewVisibility()
        return true
    }

    private fun textTracksPayload(): List<Map<String, Any?>> = buildList {
        player.currentTracks.groups.forEachIndexed { groupIndex, group ->
            if (group.type != C.TRACK_TYPE_TEXT) return@forEachIndexed
            repeat(group.length) { trackIndex ->
                val format = group.getTrackFormat(trackIndex)
                val isExternal = format.id == EXTERNAL_SUBTITLE_ID || externalSubtitle?.let { source ->
                    format.label == (source.label ?: "External subtitle") &&
                        format.sampleMimeType == source.mimeType
                } == true
                add(
                    mapOf(
                        "groupIndex" to groupIndex,
                        "trackIndex" to trackIndex,
                        "label" to (format.label ?: format.language ?: "Subtitle ${size + 1}"),
                        "language" to format.language,
                        "mimeType" to format.sampleMimeType,
                        "selected" to group.isTrackSelected(trackIndex),
                        "supported" to group.isTrackSupported(trackIndex),
                        "external" to isExternal,
                    ),
                )
            }
        }
    }

    private fun findSelectedTextTrack(): TrackKey? {
        player.currentTracks.groups.forEachIndexed { groupIndex, group ->
            if (group.type == C.TRACK_TYPE_TEXT) {
                repeat(group.length) { trackIndex ->
                    if (group.isTrackSelected(trackIndex)) return TrackKey(groupIndex, trackIndex)
                }
            }
        }
        return null
    }

    private fun updateSubtitleViewVisibility(@Suppress("UNUSED_PARAMETER") enabled: Boolean = true) {
        // External text comes from the Flutter parser. Only embedded tracks use SubtitleView.
        playerView.subtitleView?.visibility = if (subtitleModeName() == "INTERNAL") View.VISIBLE else View.GONE
    }

    private fun applySubtitleStyle() {
        playerView.subtitleView?.apply {
            setFixedTextSize(TypedValue.COMPLEX_UNIT_SP, 20f * subtitleScale)
            setBottomPaddingFraction(subtitleBottomPadding)
            setStyle(
                CaptionStyleCompat(
                    Color.WHITE,
                    Color.TRANSPARENT,
                    Color.TRANSPARENT,
                    CaptionStyleCompat.EDGE_TYPE_OUTLINE,
                    Color.BLACK,
                    Typeface.DEFAULT_BOLD,
                ),
            )
        }
    }

    private fun statePayload(): Map<String, Any?> = mapOf(
        "positionMs" to player.currentPosition.coerceAtLeast(0L),
        "durationMs" to if (player.duration == C.TIME_UNSET) 0L else player.duration.coerceAtLeast(0L),
        "isPlaying" to isPlaying(),
        "playbackState" to player.playbackState,
        "speed" to player.playbackParameters.speed,
        "volume" to player.volume,
        "resizeMode" to resizeModeName(),
        // Decoded frame size: the Flutter box uses it for `auto` aspect and the
        // activity needs it for the PiP Rational.
        "videoWidth" to player.videoSize.width,
        "videoHeight" to player.videoSize.height,
        "subtitleMode" to subtitleModeName(),
        "textTracks" to textTracksPayload(),
    )


    private fun subtitleModeName(): String {
        if (textTracksDisabled) return "OFF"
        val selected = selectedTextTrack ?: return "NONE"
        val group = player.currentTracks.groups.getOrNull(selected.groupIndex) ?: return "NONE"
        if (selected.trackIndex !in 0 until group.length) return "NONE"
        val format = group.getTrackFormat(selected.trackIndex)
        val isExternal = format.id == EXTERNAL_SUBTITLE_ID || externalSubtitle?.let { source ->
            format.label == (source.label ?: "External subtitle") &&
                format.sampleMimeType == source.mimeType
        } == true
        return if (isExternal) "EXTERNAL" else "INTERNAL"
    }

    private fun safeDuration(): Long = if (player.duration == C.TIME_UNSET || player.duration < 0) {
        Long.MAX_VALUE
    } else {
        player.duration
    }

    /** Stays true while a seek buffers, so the controls do not pop up on every jump. */
    private fun isPlaying(): Boolean = !Util.shouldShowPlayButton(player)

    private fun resizeModeName(): String = when (resizeMode) {
        AspectRatioFrameLayout.RESIZE_MODE_ZOOM -> "ZOOM"
        AspectRatioFrameLayout.RESIZE_MODE_FILL -> "FILL"
        else -> "FIT"
    }

    override fun dispose() {
        // Rotation / re-attach tears this view down; leave the resume point behind so the
        // next instance continues instead of restarting at 00:00 paused.
        runCatching {
            currentUri?.let { statePreserver.remember(it, player.currentPosition, player.playWhenReady) }
        }
        channel.setMethodCallHandler(null)
        progressHandler.removeCallbacks(progressTicker)
        hostLifecycle()?.removeObserver(lifecycleObserver)
        playerView.keepScreenOn = false
        playerView.player = null
        player.release()
    }

    /** The activity behind this platform view, reached through any context wrappers. */
    private fun hostLifecycle(): Lifecycle? {
        var current: Context? = hostContext
        while (current is ContextWrapper) {
            if (current is LifecycleOwner) return current.lifecycle
            current = current.baseContext
        }
        return (current as? LifecycleOwner)?.lifecycle
    }

    private data class SubtitleSource(
        val uri: String,
        val mimeType: String,
        val language: String?,
        val label: String?,
    )

    private data class TrackKey(val groupIndex: Int, val trackIndex: Int)

    private companion object {
        const val EXTERNAL_SUBTITLE_ID = "hiyori-external-subtitle"
        const val DEFAULT_SUBTITLE_SCALE = 1f
        const val DEFAULT_SUBTITLE_BOTTOM_PADDING = 0.08f
        const val PROGRESS_INTERVAL_MS = 200L

        /** One resume-point store for the whole process, across view recreations. */
        val SHARED_STATE_PRESERVER = PlayerStatePreserver()

        fun inferSubtitleMimeType(uri: String): String = when (uri.substringBefore('?').substringAfterLast('.').lowercase()) {
            "ass", "ssa" -> MimeTypes.TEXT_SSA
            "vtt" -> MimeTypes.TEXT_VTT
            else -> MimeTypes.APPLICATION_SUBRIP
        }
    }
}
