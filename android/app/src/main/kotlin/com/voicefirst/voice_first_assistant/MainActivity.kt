package com.voicefirst.voice_first_assistant

import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.view.KeyEvent
import android.util.Log
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Main Activity for VoiceFirst Assistant.
 *
 * VOLUME BUTTON ACTIVATION:
 * - When app is in foreground or recent apps, press Volume UP + Volume DOWN quickly
 * - The app will vibrate and restart the voice assistant flow
 * - A 3-second cooldown prevents accidental repeated activations
 *
 * LIMITATIONS:
 * - Android 10+ restricts volume key capture when app is completely closed
 * - For truly closed app: Use widget tap or notification button
 * - The notification button provides an alternative activation method
 */
class MainActivity : FlutterActivity() {
    companion object {
        private const val TAG = "MainActivity"
        private const val HAPTICS_CHANNEL = "com.voicefirst.voice_first_assistant/haptics"
        private const val CHANNEL = "com.voicefirst.voice_first_assistant/volume_buttons"

        // Volume button double-press detection
        private const val DOUBLE_PRESS_WINDOW_MS = 500L
        private const val ACTIVATION_COOLDOWN_MS = 3000L
        private const val VIBRATION_DURATION_MS = 500L

        private var lastVolumeUpTime: Long = 0
        private var lastVolumeDownTime: Long = 0
        private var lastActivationTime: Long = 0
        private var isActivationInCooldown = false
    }

    private var volumeChannel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // Haptics channel for Flutter -> native vibration
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, HAPTICS_CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method == "vibrate") {
                    val durationMs = (call.argument<Number>("durationMs")?.toLong() ?: 1000L)
                        .coerceIn(50L, 5000L)
                    val vibrated = triggerVibration(durationMs)
                    result.success(vibrated)
                } else {
                    result.notImplemented()
                }
            }

        // Volume button channel for Flutter -> native communication
        volumeChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        volumeChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "checkVolumeButtonActivation" -> {
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onKeyDown(keyCode: Int, event: android.view.KeyEvent): Boolean {
        when (keyCode) {
            android.view.KeyEvent.KEYCODE_VOLUME_UP -> {
                handleVolumeUpPress()
                return true // Consume the event
            }
            android.view.KeyEvent.KEYCODE_VOLUME_DOWN -> {
                handleVolumeDownPress()
                return true // Consume the event
            }
        }
        return super.onKeyDown(keyCode, event)
    }

    private fun handleVolumeUpPress() {
        lastVolumeUpTime = System.currentTimeMillis()
        checkAndHandleDoublePress()
    }

    private fun handleVolumeDownPress() {
        lastVolumeDownTime = System.currentTimeMillis()
        checkAndHandleDoublePress()
    }

    private fun checkAndHandleDoublePress() {
        val now = System.currentTimeMillis()

        // Check if we're in cooldown
        if (isActivationInCooldown && now - lastActivationTime < ACTIVATION_COOLDOWN_MS) {
            return
        }

        // Check for double press: both buttons pressed within the window
        val timeDiffUp = Math.abs(now - lastVolumeUpTime)
        val timeDiffDown = Math.abs(now - lastVolumeDownTime)

        if (timeDiffUp <= DOUBLE_PRESS_WINDOW_MS && timeDiffDown <= DOUBLE_PRESS_WINDOW_MS) {
            activateVoiceAssistant()
        }
    }

    private fun activateVoiceAssistant() {
        if (isActivationInCooldown) {
            Log.d(TAG, "Activation in cooldown, ignoring")
            return
        }

        val now = System.currentTimeMillis()
        if (now - lastActivationTime < ACTIVATION_COOLDOWN_MS) {
            Log.d(TAG, "Activation recent, ignoring")
            return
        }

        lastActivationTime = now
        isActivationInCooldown = true

        Log.d(TAG, "Volume button double-press detected, activating voice assistant")

        // Trigger haptic feedback
        triggerFeedbackVibration()

        // Notify Flutter about activation
        volumeChannel?.invokeMethod("onVolumeButtonActivated", null)

        // Reset cooldown after 3 seconds
        android.os.Handler(android.os.Looper.getMainLooper()).postDelayed({
            isActivationInCooldown = false
        }, ACTIVATION_COOLDOWN_MS)
    }

    private fun triggerFeedbackVibration() {
        val vibrator: Vibrator? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val manager = getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as VibratorManager
            manager.defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
        }

        if (vibrator != null && vibrator.hasVibrator()) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                vibrator.vibrate(
                    VibrationEffect.createOneShot(
                        VIBRATION_DURATION_MS,
                        VibrationEffect.DEFAULT_AMPLITUDE
                    )
                )
            } else {
                @Suppress("DEPRECATION")
                vibrator.vibrate(VIBRATION_DURATION_MS)
            }
        }
    }

    private fun triggerVibration(durationMs: Long): Boolean {
        return try {
            val vibrator: Vibrator? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val manager = getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as VibratorManager
                manager.defaultVibrator
            } else {
                @Suppress("DEPRECATION")
                getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
            }

            if (vibrator == null || !vibrator.hasVibrator()) {
                return false
            }

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                vibrator.vibrate(
                    VibrationEffect.createOneShot(
                        durationMs,
                        VibrationEffect.DEFAULT_AMPLITUDE
                    )
                )
            } else {
                @Suppress("DEPRECATION")
                vibrator.vibrate(durationMs)
            }
            true
        } catch (_: Exception) {
            false
        }
    }

    override fun onDestroy() {
        super.onDestroy()
        volumeChannel?.setMethodCallHandler(null)
    }
}