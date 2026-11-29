package app.streamtv.streamtv

import android.app.PictureInPictureParams
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.database.ContentObserver
import android.media.AudioManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.util.Rational
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import kotlin.math.roundToInt

class MainActivity : FlutterActivity() {
    private var pipAutoEnter = false
    private var pipChannel: MethodChannel? = null

    private var volumeSink: EventChannel.EventSink? = null
    private var volumeObserver: ContentObserver? = null
    private var volumeReceiver: BroadcastReceiver? = null

    private val pipSupported: Boolean
        get() = Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            packageManager.hasSystemFeature(PackageManager.FEATURE_PICTURE_IN_PICTURE)

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        pipChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "app.streamtv/pip",
        ).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "available" -> result.success(pipSupported)
                    "setAutoEnter" -> {
                        pipAutoEnter = (call.arguments as? Boolean ?: false) && pipSupported
                        if (pipSupported && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                            try {
                                setPictureInPictureParams(pipParams())
                            } catch (error: Exception) {
                                // 个别设备声明支持却没有可用的 PiP 参数，不让它影响播放。
                            }
                        }
                        result.success(pipSupported)
                    }
                    "enter" -> result.success(enterPip())
                    else -> result.notImplemented()
                }
            }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "app.streamtv/tv",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "isTv" -> result.success(isTelevision())
                else -> result.notImplemented()
            }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "app.streamtv/volume",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "get" -> result.success(volumeState())
                "set" -> {
                    val percent = (call.arguments as? Number)?.toDouble() ?: 0.0
                    try {
                        setSystemVolume(percent)
                        result.success(volumeState())
                    } catch (error: Exception) {
                        result.error("volume", "无法调整系统音量：${error.message}", null)
                    }
                }
                "toggleMute" -> {
                    try {
                        toggleSystemMute()
                        result.success(volumeState())
                    } catch (error: Exception) {
                        result.error("volume", "无法切换系统静音：${error.message}", null)
                    }
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "app.streamtv/brightness",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "get" -> result.success(window.attributes.screenBrightness)
                "set" -> {
                    val value = ((call.arguments as? Number)?.toDouble()
                        ?: 1.0).toFloat().coerceIn(0.01f, 1.0f)
                    window.attributes = window.attributes.apply {
                        screenBrightness = value
                    }
                    result.success(value.toDouble())
                }
                // BRIGHTNESS_OVERRIDE_NONE：交还系统亮度，本窗口不再覆盖。
                "restore" -> {
                    window.attributes = window.attributes.apply {
                        screenBrightness = WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "app.streamtv/volumeChanges",
        ).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                volumeSink = events
                ensureVolumeObserver()
                events?.success(volumeState())
            }

            override fun onCancel(arguments: Any?) {
                volumeSink = null
            }
        })
    }

    private fun audioManager(): AudioManager =
        getSystemService(Context.AUDIO_SERVICE) as AudioManager

    /// Android TV 上 leanback 特征与电视 UI 模式通常同时成立；少数盒子只给其中一个。
    private fun isTelevision(): Boolean {
        val uiMode = resources.configuration.uiMode and Configuration.UI_MODE_TYPE_MASK
        return uiMode == Configuration.UI_MODE_TYPE_TELEVISION ||
            packageManager.hasSystemFeature(PackageManager.FEATURE_LEANBACK) ||
            packageManager.hasSystemFeature(PackageManager.FEATURE_TELEVISION)
    }

    private fun volumeState(): Map<String, Any> {
        val manager = audioManager()
        val max = manager.getStreamMaxVolume(AudioManager.STREAM_MUSIC).coerceAtLeast(1)
        val index = manager.getStreamVolume(AudioManager.STREAM_MUSIC)
        return mapOf(
            "percent" to index * 100.0 / max,
            "index" to index,
            "max" to max,
            "muted" to manager.isStreamMute(AudioManager.STREAM_MUSIC),
        )
    }

    private fun setSystemVolume(percent: Double) {
        val manager = audioManager()
        val max = manager.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
        val index = (percent.coerceIn(0.0, 100.0) / 100.0 * max)
            .roundToInt()
            .coerceIn(0, max)
        if (manager.isStreamMute(AudioManager.STREAM_MUSIC)) {
            manager.adjustStreamVolume(
                AudioManager.STREAM_MUSIC,
                AudioManager.ADJUST_UNMUTE,
                AudioManager.FLAG_SHOW_UI,
            )
        }
        // 带 FLAG_SHOW_UI：应用内滑条与系统音量面板显示的是同一个档位，用户能立刻核对。
        manager.setStreamVolume(
            AudioManager.STREAM_MUSIC,
            index,
            AudioManager.FLAG_SHOW_UI,
        )
    }

    /// 不能直接用 ADJUST_TOGGLE_MUTE：系统音量为 0 但没挂静音标志时，它会把「恢复声音」
    /// 也当成一次静音。这里按用户看到的状态判断，恢复时若仍是 0 档就补到 60%。
    private fun toggleSystemMute() {
        val manager = audioManager()
        val silent = manager.isStreamMute(AudioManager.STREAM_MUSIC) ||
            manager.getStreamVolume(AudioManager.STREAM_MUSIC) == 0
        if (silent) {
            manager.adjustStreamVolume(
                AudioManager.STREAM_MUSIC,
                AudioManager.ADJUST_UNMUTE,
                AudioManager.FLAG_SHOW_UI,
            )
            if (manager.getStreamVolume(AudioManager.STREAM_MUSIC) == 0) {
                val max = manager.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
                manager.setStreamVolume(
                    AudioManager.STREAM_MUSIC,
                    (max * 0.6).roundToInt().coerceIn(1, max),
                    AudioManager.FLAG_SHOW_UI,
                )
            }
        } else {
            manager.adjustStreamVolume(
                AudioManager.STREAM_MUSIC,
                AudioManager.ADJUST_MUTE,
                AudioManager.FLAG_SHOW_UI,
            )
        }
    }

    private fun ensureVolumeObserver() {
        if (volumeObserver == null) {
            val observer = object : ContentObserver(Handler(Looper.getMainLooper())) {
                override fun onChange(selfChange: Boolean) {
                    volumeSink?.success(volumeState())
                }
            }
            contentResolver.registerContentObserver(Settings.System.CONTENT_URI, true, observer)
            volumeObserver = observer
        }
        // 系统音量键会发这个广播（带 STREAM_MUSIC 类型）；ContentObserver 在部分 ROM
        // 上收不到音量键，广播补上，界面不必等两秒轮询。
        if (volumeReceiver == null) {
            val receiver = object : BroadcastReceiver() {
                override fun onReceive(context: Context?, intent: Intent?) {
                    val stream = intent?.getIntExtra(
                        "android.media.EXTRA_VOLUME_STREAM_TYPE", -1)
                    if (stream == -1 || stream == AudioManager.STREAM_MUSIC) {
                        volumeSink?.success(volumeState())
                    }
                }
            }
            val filter = IntentFilter("android.media.VOLUME_CHANGED_ACTION")
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                registerReceiver(receiver, filter, Context.RECEIVER_NOT_EXPORTED)
            } else {
                registerReceiver(receiver, filter)
            }
            volumeReceiver = receiver
        }
    }

    override fun onDestroy() {
        volumeObserver?.let { contentResolver.unregisterContentObserver(it) }
        volumeObserver = null
        volumeReceiver?.let { unregisterReceiver(it) }
        volumeReceiver = null
        volumeSink = null
        super.onDestroy()
    }

    private fun pipParams(): PictureInPictureParams {
        val builder = PictureInPictureParams.Builder()
            .setAspectRatio(Rational(16, 9))
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            builder.setAutoEnterEnabled(pipAutoEnter)
        }
        return builder.build()
    }

    private fun enterPip(): Boolean {
        if (!pipSupported) return false
        return try {
            enterPictureInPictureMode(pipParams())
        } catch (error: Exception) {
            false
        }
    }

    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        // Android 12 起由 setAutoEnterEnabled 接管；这里补 8–11 的按 Home 进入。
        if (pipAutoEnter && pipSupported && Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            enterPip()
        }
    }

    override fun onPictureInPictureModeChanged(
        isInPictureInPictureMode: Boolean,
        newConfig: Configuration,
    ) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        pipChannel?.invokeMethod("pipChanged", isInPictureInPictureMode)
    }
}
