package org.hancel.echo

import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.view.WindowManager
import com.ryanheise.audioservice.AudioServiceActivity
import com.ryanheise.audioservice.EchoAudioServiceBridge
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

private object PlaybackCpuWakeLock {
    private const val LOCK_TAG = "echo:live_tts_cpu_wakelock"
    private const val LOCK_TIMEOUT_MS = 15 * 60 * 1000L

    @Volatile
    private var wakeLock: PowerManager.WakeLock? = null

    fun acquire(context: Context) {
        synchronized(this) {
            try {
                if (wakeLock == null) {
                    val pm = context.applicationContext.getSystemService(Context.POWER_SERVICE) as? PowerManager
                    wakeLock = pm?.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, LOCK_TAG)?.apply {
                        setReferenceCounted(false)
                    }
                }
                // 每次调用刷新 15 分钟滚动超时，既保活长时后台合成又避免异常退出后漏电。
                wakeLock?.acquire(LOCK_TIMEOUT_MS)
            } catch (_: Exception) {
            }
        }
    }

    fun release() {
        synchronized(this) {
            try {
                if (wakeLock?.isHeld == true) {
                    wakeLock?.release()
                }
            } catch (_: Exception) {
            }
        }
    }
}

class MainActivity : AudioServiceActivity() {
    private val encoderExecutor = Executors.newSingleThreadExecutor()
    private val recorderExecutor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())
    private lateinit var systemTtsBridge: SystemTtsBridge
    private lateinit var voiceRecorderBridge: VoiceRecorderBridge

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        systemTtsBridge = SystemTtsBridge(applicationContext)
        voiceRecorderBridge = VoiceRecorderBridge(applicationContext)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "org.hancel.echo/audio_encoder"
        ).setMethodCallHandler { call, result ->
            if (call.method == "encodePcmToM4a") {
                val pcmPath = call.argument<String>("pcmPath")
                val m4aPath = call.argument<String>("m4aPath")
                val sampleRate = call.argument<Int>("sampleRate") ?: 24000
                val channels = call.argument<Int>("channels") ?: 1
                val bitRate = call.argument<Int>("bitRate") ?: 64000

                if (pcmPath.isNullOrEmpty() || m4aPath.isNullOrEmpty()) {
                    result.error("INVALID_ARGS", "pcmPath 和 m4aPath 不能为空", null)
                    return@setMethodCallHandler
                }

                encoderExecutor.execute {
                    try {
                        M4aEncoder.encodePcmToM4a(
                            pcmPath = pcmPath,
                            m4aPath = m4aPath,
                            sampleRate = sampleRate,
                            channels = channels,
                            bitRate = bitRate
                        )
                        mainHandler.post { result.success(m4aPath) }
                    } catch (e: Exception) {
                        mainHandler.post {
                            result.error("ENCODE_FAILED", e.message ?: "M4A 编码失败", null)
                        }
                    }
                }
            } else {
                result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "org.hancel.echo/download_keepalive"
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "startOrUpdate" -> {
                    val title = call.argument<String>("title") ?: "正在下载离线语音模型"
                    val text = call.argument<String>("text") ?: "下载中..."
                    val progress = call.argument<Int>("progress") ?: 0
                    val max = call.argument<Int>("max") ?: 100
                    try {
                        val intent = Intent(this, ModelDownloadForegroundService::class.java).apply {
                            action = ModelDownloadForegroundService.ACTION_START_OR_UPDATE
                            putExtra(ModelDownloadForegroundService.EXTRA_TITLE, title)
                            putExtra(ModelDownloadForegroundService.EXTRA_TEXT, text)
                            putExtra(ModelDownloadForegroundService.EXTRA_PROGRESS, progress)
                            putExtra(ModelDownloadForegroundService.EXTRA_MAX, max)
                        }
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            startForegroundService(intent)
                        } else {
                            startService(intent)
                        }
                    } catch (_: Exception) {
                        // 某些国产 ROM 若限制后台拉起前台服务，降级为无保活下载，避免崩溃
                    }
                    result.success(null)
                }
                "stop" -> {
                    try {
                        stopService(Intent(this, ModelDownloadForegroundService::class.java))
                    } catch (_: Exception) {
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "org.hancel.echo/wakelock"
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "setKeepScreenOn" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    mainHandler.post {
                        try {
                            if (enabled) {
                                window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                            } else {
                                window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                            }
                            result.success(null)
                        } catch (e: Exception) {
                            result.error("WAKELOCK_FAILED", e.message, null)
                        }
                    }
                }
                "setCpuWakeLock" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    if (enabled) {
                        PlaybackCpuWakeLock.acquire(applicationContext)
                    } else {
                        PlaybackCpuWakeLock.release()
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "org.hancel.echo/system_tts"
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "listEngines" -> {
                    systemTtsBridge.listEngines(
                        onSuccess = { engines -> result.success(engines) },
                        onError = { err -> result.error("SYSTEM_TTS_ENGINES_ERROR", err, null) }
                    )
                }
                "listVoices" -> {
                    val pkg = call.argument<String>("enginePackage") ?: ""
                    systemTtsBridge.listVoices(
                        enginePackage = pkg,
                        onSuccess = { voices -> result.success(voices) },
                        onError = { err -> result.error("SYSTEM_TTS_VOICES_ERROR", err, null) }
                    )
                }
                "synthesizeToFile" -> {
                    val pkg = call.argument<String>("enginePackage") ?: ""
                    val voiceName = call.argument<String>("voiceName") ?: ""
                    val text = call.argument<String>("text") ?: ""
                    val speed = call.argument<Double>("speed") ?: 1.0
                    val outputPath = call.argument<String>("outputPath") ?: ""
                    if (outputPath.isEmpty()) {
                        result.error("INVALID_ARGS", "outputPath 不能为空", null)
                        return@setMethodCallHandler
                    }
                    systemTtsBridge.synthesizeToFile(
                        enginePackage = pkg,
                        voiceName = voiceName,
                        text = text,
                        speed = speed,
                        outputPath = outputPath,
                        onSuccess = { path -> result.success(path) },
                        onError = { err -> result.error("SYSTEM_TTS_SYNTH_ERROR", err, null) }
                    )
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "org.hancel.echo/media_notification"
        ).setMethodCallHandler { call, result ->
            if (call.method == "cancelPlaybackNotification") {
                mainHandler.post {
                    try {
                        EchoAudioServiceBridge.stopForegroundAndRemoveNotification()
                    } catch (_: Exception) {
                    }
                    try {
                        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
                        manager?.cancel(1124)
                    } catch (_: Exception) {
                    }
                    result.success(null)
                }
            } else {
                result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "org.hancel.echo/voice_recorder"
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> {
                    val outputPath = call.argument<String>("outputPath")
                    val sampleRate = call.argument<Int>("sampleRate") ?: 24000
                    if (outputPath.isNullOrEmpty()) {
                        result.error("INVALID_ARGS", "outputPath 不能为空", null)
                        return@setMethodCallHandler
                    }
                    recorderExecutor.execute {
                        try {
                            val info = voiceRecorderBridge.start(outputPath, sampleRate)
                            mainHandler.post { result.success(info) }
                        } catch (e: SecurityException) {
                            mainHandler.post {
                                result.error("PERMISSION_DENIED", e.message ?: "缺少麦克风录音权限", null)
                            }
                        } catch (e: Exception) {
                            mainHandler.post {
                                result.error("RECORDER_START_FAILED", e.message ?: "启动录音失败", null)
                            }
                        }
                    }
                }
                "getStatus" -> {
                    result.success(voiceRecorderBridge.getStatus())
                }
                "stop" -> {
                    recorderExecutor.execute {
                        try {
                            val res = voiceRecorderBridge.stop()
                            mainHandler.post { result.success(res) }
                        } catch (e: Exception) {
                            mainHandler.post {
                                result.error("RECORDER_STOP_FAILED", e.message ?: "停止录音失败", null)
                            }
                        }
                    }
                }
                "cancel" -> {
                    recorderExecutor.execute {
                        try {
                            voiceRecorderBridge.cancel()
                            mainHandler.post { result.success(null) }
                        } catch (_: Exception) {
                            mainHandler.post { result.success(null) }
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onDestroy() {
        encoderExecutor.shutdown()
        recorderExecutor.shutdown()
        if (isFinishing) {
            PlaybackCpuWakeLock.release()
        }
        if (::voiceRecorderBridge.isInitialized) {
            voiceRecorderBridge.dispose()
        }
        if (::systemTtsBridge.isInitialized) {
            systemTtsBridge.dispose()
        }
        super.onDestroy()
    }
}
