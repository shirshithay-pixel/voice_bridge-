/// Vibration Service for non-blocking tactile feedback when listening starts.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Triggers device vibration via native Android Vibrator/VibratorManager channel.
class VibrationService {
  static const MethodChannel _channel =
      MethodChannel('com.voicefirst.voice_first_assistant/haptics');

  final Future<void> Function(int durationMs)? _customHandler;

  VibrationService({Future<void> Function(int durationMs)? customHandler})
      : _customHandler = customHandler;

  /// Triggers a one-shot vibration of [durationMs] milliseconds (default 1000 ms)
  /// without blocking microphone startup.
  Future<void> vibrate({int durationMs = 1000}) async {
    debugPrint(
      '[VOICE][${DateTime.now().toIso8601String()}] Vibration trigger (${durationMs}ms)',
    );
    try {
      if (_customHandler != null) {
        await _customHandler(durationMs);
        return;
      }
      await _channel.invokeMethod<bool>(
        'vibrate',
        <String, dynamic>{'durationMs': durationMs},
      );
    } catch (_) {
      // Gracefully ignore on platforms/tests without native haptics channel.
    }
  }
}
