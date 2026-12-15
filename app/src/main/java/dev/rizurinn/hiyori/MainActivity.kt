package dev.rizurinn.hiyori

import android.app.PictureInPictureParams
import android.content.Intent
import android.content.pm.ActivityInfo
import android.content.res.Configuration
import android.os.Build
import android.view.View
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

    /** Floating-window playback; false when the device or Android version lacks PiP. */
    private fun enterPipMode(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O || isInPictureInPictureMode) return false
        return try {
            enterPictureInPictureMode(PictureInPictureParams.Builder().build())
        } catch (error: IllegalStateException) {
            false
        }
    }

    /// Home button while a video plays drops into the floating window instead of
    /// pausing immersion.
    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        if (playbackActive) enterPipMode()
    }

    override fun onPictureInPictureModeChanged(isInPictureInPictureMode: Boolean, newConfig: Configuration) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        systemChannel?.invokeMethod(
            "onPipModeChanged",
            mapOf("isInPip" to isInPictureInPictureMode),
        )
    }

    @Suppress("DEPRECATION")
    private fun applyImmersive(enabled: Boolean) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            window.insetsController?.apply {
                if (enabled) {
                    hide(WindowInsets.Type.statusBars() or WindowInsets.Type.navigationBars())
                    systemBarsBehavior = WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
                } else {
                    show(WindowInsets.Type.statusBars() or WindowInsets.Type.navigationBars())
                }
            }
        } else {
            window.decorView.systemUiVisibility = if (enabled) {
                View.SYSTEM_UI_FLAG_FULLSCREEN or
                    View.SYSTEM_UI_FLAG_HIDE_NAVIGATION or
                    View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY or
                    View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN or
                    View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION or
                    View.SYSTEM_UI_FLAG_LAYOUT_STABLE
            } else {
                View.SYSTEM_UI_FLAG_VISIBLE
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
        if (intent.action == Intent.ACTION_VIEW) intent.data?.let { nativeBridge?.receiveExternalVideo(it) }
    }

    private companion object {
        const val SYSTEM_CHANNEL = "dev.rizurinn.hiyori/system"
    }
}
