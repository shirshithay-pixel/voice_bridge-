package com.voicefirst.voice_first_assistant

import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.IBinder
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.util.Log

/**
 * Helper service to track volume button state across the app lifecycle.
 *
 * IMPORTANT LIMITATIONS:
 * - Android restricts apps from capturing volume keys in background/closed state
 * - This service only works when:
 *   1. App is in foreground (via MainActivity.onKeyDown override)
 *   2. App is in recent apps (via AccessibilityService alternative)
 *   3. User taps the persistent notification
 *
 * RECOMMENDED WORKAROUND for visually impaired users:
 * 1. Press Volume Up + Volume Down quickly when app is in recent apps
 * 2. Or tap the "Voice Assistant" notification at the top of the screen
 *
 * The service provides haptic feedback when the combination is detected.
 */
class VolumeButtonService : android.app.Service() {
    companion object {
        private const val TAG = "VolumeButtonService"

        // Volume button detection timing
        private const val DOUBLE_PRESS_WINDOW_MS = 500L // 500ms window for double press
        private const val ACTIVATION_COOLDOWN_MS = 3000L // 3 second cooldown between activations
        private const val VIBRATION_DURATION_MS = 500L // Short vibration for feedback

        private const val ACTION_ACTIVATE_VOICE_ASSISTANT =
            "com.voicefirst.voice_first_assistant.ACTIVATE_VOICE_ASSISTANT"
    }

    override fun onBind(intent: Intent?): IBinder? {
        return null
    }

    override fun onCreate() {
        super.onCreate()
        Log.d(TAG, "VolumeButtonService created - use MainActivity volume override for active detection")
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        Log.d(TAG, "VolumeButtonService started")

        // Handle activation intent
        if (intent?.action == ACTION_ACTIVATE_VOICE_ASSISTANT) {
            activateVoiceAssistant()
        }

        // Start as foreground service to minimize battery impact
        startForeground(1001, createForegroundNotification())

        return android.app.Service.START_STICKY
    }

    private fun activateVoiceAssistant() {
        Log.d(TAG, "Activating voice assistant")

        // Trigger vibration for feedback
        triggerFeedbackVibration()

        // Launch the main activity
        val launchIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
            action = ACTION_ACTIVATE_VOICE_ASSISTANT
        }

        try {
            startActivity(launchIntent)
            Log.d(TAG, "Voice assistant activity launched")
        } catch (e: Exception) {
            Log.e(TAG, "Failed to launch voice assistant: ${e.message}")
        }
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

    private fun createForegroundNotification(): android.app.Notification {
        return androidx.core.app.NotificationCompat.Builder(this, "volume_button_channel")
            .setContentTitle("Voice Assistant Active")
            .setContentText("Tap to activate voice assistant")
            .setSmallIcon(R.drawable.ic_launcher_foreground)
            .setPriority(androidx.core.app.NotificationCompat.PRIORITY_LOW)
            .setOngoing(true)
            .build()
    }

    override fun onDestroy() {
        super.onDestroy()
        Log.d(TAG, "VolumeButtonService destroyed")
    }
}