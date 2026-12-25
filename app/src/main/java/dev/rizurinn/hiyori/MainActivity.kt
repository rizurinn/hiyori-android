package dev.rizurinn.hiyori

import android.app.PictureInPictureParams
import android.content.Intent
import android.content.pm.ActivityInfo
import android.content.res.Configuration
import android.util.Rational
import android.view.WindowInsets
import android.view.WindowInsetsController
import dev.rizurinn.hiyori.hybrid.HiyoriNativeBridge
import dev.rizurinn.hiyori.hybrid.HiyoriPlayerViewFactory
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/** Flutter is the presentation layer. Android hosts media playback, document access,
 * local persistence, subtitle parsing, and the fallback language engine.
 */
class MainActivity : FlutterActivity() {
    private var nativeBridge: HiyoriNativeBridge? = null
    private var systemChannel: MethodChannel? = null

    /// Mirrors the player's playing state so auto-PiP only fires for active video.
    private var playbackActive = false

    /// Mirrors the active video's aspect ratio so the PiP window never letterboxes or tears.
    private var videoAspectRatio: Rational? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val bridge = HiyoriNativeBridge(
            activity = this,
            messenger = flutterEngine.dartExecutor.binaryMessenger,
            initialVideoUri = intent?.takeIf { it.action == Intent.ACTION_VIEW }?.data,
        )
        nativeBridge = bridge
        systemChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SYSTEM_CHANNEL).also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "setFullscreen" -> {
                        applyImmersive(call.argument<Boolean>("enabled") == true)
                        result.success(null)
                    }
                    "setPreferredOrientation" -> {
                        requestedOrientation = when (call.argument<String>("mode")) {
                            "portrait" -> ActivityInfo.SCREEN_ORIENTATION_PORTRAIT
                            "landscape" -> ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE
                            else -> ActivityInfo.SCREEN_ORIENTATION_UNSPECIFIED
                        }
                        result.success(null)
                    }
                    "enterPipMode" -> result.success(enterPipMode())
                    "setPlaybackActive" -> {
                        playbackActive = call.argument<Boolean>("active") == true
                        refreshPipParams()
                        result.success(null)
                    }
                    "updatePipAspectRatio" -> {
                        val width = call.argument<Int>("width") ?: 0
                        val height = call.argument<Int>("height") ?: 0
                        videoAspectRatio = if (width > 0 && height > 0) Rational(width, height) else null
                        refreshPipParams()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }
        flutterEngine.platformViewsController.registry.registerViewFactory(
            HiyoriPlayerViewFactory.VIEW_TYPE,
            HiyoriPlayerViewFactory(this, flutterEngine.dartExecutor.binaryMessenger),
        )
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        nativeBridge?.dispose()
        nativeBridge = null
        systemChannel?.setMethodCallHandler(null)
        systemChannel = null
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SYSTEM_CHANNEL).setMethodCallHandler(null)
        super.cleanUpFlutterEngine(flutterEngine)
    }

    /// Android 12+ auto-enter PiP: params are rebuilt whenever playback state or the video
    /// aspect ratio changes, so leaving the app drops a playing video into the floating
    /// window natively (no onUserLeaveHint) and resizes without tearing.
    private fun pipParams(): PictureInPictureParams = PictureInPictureParams.Builder()
        .setAutoEnterEnabled(playbackActive)
        .setSeamlessResizeEnabled(true)
        .apply { videoAspectRatio?.let { setAspectRatio(it) } }
        .build()

    private fun refreshPipParams() {
        runCatching { setPictureInPictureParams(pipParams()) }
    }

    /** Floating-window playback; false when the device lacks PiP. */
    private fun enterPipMode(): Boolean {
        if (isInPictureInPictureMode) return false
        return try {
            enterPictureInPictureMode(pipParams())
        } catch (error: IllegalStateException) {
            false
        }
    }

    override fun onPictureInPictureModeChanged(isInPictureInPictureMode: Boolean, newConfig: Configuration) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        systemChannel?.invokeMethod(
            "onPipModeChanged",
            mapOf("isInPip" to isInPictureInPictureMode),
        )
    }

    private fun applyImmersive(enabled: Boolean) {
        window.insetsController?.apply {
            if (enabled) {
                hide(WindowInsets.Type.statusBars() or WindowInsets.Type.navigationBars())
                systemBarsBehavior = WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
            } else {
                show(WindowInsets.Type.statusBars() or WindowInsets.Type.navigationBars())
            }
        }
    }

    @Deprecated("Required for the Storage Access Framework result bridge")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (nativeBridge?.onActivityResult(requestCode, resultCode, data) == true) return
        super.onActivityResult(requestCode, resultCode, data)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (intent.action == Intent.ACTION_VIEW) intent.data?.let { nativeBridge?.receiveExternalVideo(it, intent.flags) }
    }

    private companion object {
        const val SYSTEM_CHANNEL = "dev.rizurinn.hiyori/system"
    }
}
