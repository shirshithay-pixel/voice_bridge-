/// Text-to-Speech Service for voice feedback.
/// Handles all spoken output for the voice-first assistant using flutter_tts,
/// with centralized rate configuration and inter-segment pauses.
library;

import 'dart:async';

import 'package:flutter_tts/flutter_tts.dart';

import 'voice_config.dart';

/// Text-to-Speech Service for voice feedback
/// Handles all spoken output for the voice-first assistant
class TTSService {
  final VoiceConfig _config;
  FlutterTts? _tts;
  bool _isInitialized = false;
  bool _isSpeaking = false;
  bool _stopRequested = false;
  double _speechRate;
  double? _appliedRate;
  Completer<void>? _speakCompleter;

  TTSService({VoiceConfig config = const VoiceConfig()})
      : _config = config,
        _speechRate = config.ttsSpeechRate;

  /// Current configured default speech rate
  double get speechRate => _speechRate;

  /// Update the default speech rate (0.0 slowest to 1.0 fastest)
  Future<void> setSpeechRate(double rate) async {
    _speechRate = rate.clamp(0.1, 1.0);
    if (_isInitialized && _tts != null) {
      await _applyRateIfNeeded(_speechRate);
    }
  }

  /// Initialize the TTS engine.
  /// Sets up language support for Indian English / US English, with Hindi fallback.
  Future<void> initialize() async {
    final tts = _tts ??= FlutterTts();
    try {
      await _configureEngine(tts, 'en-IN');
      _isInitialized = true;
    } catch (_) {
      try {
        await _configureEngine(tts, 'en-US');
        _isInitialized = true;
      } catch (_) {
        try {
          await _configureEngine(tts, 'hi-IN');
          _isInitialized = true;
        } catch (_) {
          _isInitialized = false;
        }
      }
    }
  }

  Future<void> _configureEngine(FlutterTts tts, String language) async {
    await tts.setLanguage(language);
    await tts.setVolume(_config.ttsVolume);
    await tts.setSpeechRate(_speechRate);
    _appliedRate = _speechRate;
    await tts.setPitch(_config.ttsPitch);
    await tts.awaitSpeakCompletion(true);

    tts.setStartHandler(() {
      _isSpeaking = true;
    });

    tts.setCompletionHandler(() {
      _completeSpeaking();
    });

    tts.setCancelHandler(() {
      _completeSpeaking();
    });

    tts.setErrorHandler((msg) {
      _completeSpeaking();
    });
  }

  Future<void> _applyRateIfNeeded(double targetRate) async {
    final tts = _tts;
    if (tts == null || _appliedRate == targetRate) return;
    await tts.setSpeechRate(targetRate);
    _appliedRate = targetRate;
  }

  void _completeSpeaking() {
    _isSpeaking = false;
    final completer = _speakCompleter;
    if (completer != null && !completer.isCompleted) {
      completer.complete();
    }
    _speakCompleter = null;
  }

  /// Speak a message through TTS without blocking caller on completion handlers
  Future<void> speak(String message, {bool slow = false}) async {
    final tts = _tts;
    if (!_isInitialized || tts == null || message.trim().isEmpty) return;

    try {
      _stopRequested = false;
      await _applyRateIfNeeded(
        slow ? _config.ttsSlowReadbackRate : _speechRate,
      );
      _isSpeaking = true;
      await tts.speak(message);
    } catch (e) {
      _completeSpeaking();
    }
  }

  /// Speak a message and wait until speaking finishes.
  /// Use this when TTS must finish completely before starting STT.
  Future<void> speakAndWait(String message, {bool slow = false}) async {
    final tts = _tts;
    if (!_isInitialized || tts == null || message.trim().isEmpty) return;

    if (_isSpeaking) {
      await stop();
    }

    _stopRequested = false;
    final completer = Completer<void>();
    _speakCompleter = completer;
    _isSpeaking = true;

    try {
      await _applyRateIfNeeded(
        slow ? _config.ttsSlowReadbackRate : _speechRate,
      );
      final result = await tts.speak(message);
      if (result == 0) {
        _completeSpeaking();
        return;
      }
      if (!completer.isCompleted) {
        await completer.future.timeout(
          const Duration(seconds: 60),
          onTimeout: () {
            _completeSpeaking();
          },
        );
      }
    } catch (e) {
      _completeSpeaking();
    } finally {
      _isSpeaking = false;
      if (_speakCompleter == completer) {
        _speakCompleter = null;
      }
    }
  }

  /// Speak multiple segments with clear short pauses between them.
  Future<void> speakSegmentsAndWait(
    List<String> segments, {
    Duration? pauseBetween,
    bool slow = false,
  }) async {
    final nonEmpty =
        segments.map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
    if (nonEmpty.isEmpty) return;

    final gap = pauseBetween ?? _config.ttsShortPause;
    _stopRequested = false;

    for (int i = 0; i < nonEmpty.length; i++) {
      if (!_isInitialized || _stopRequested) break;
      await speakAndWait(nonEmpty[i], slow: slow);
      if (_stopRequested) break;
      if (i < nonEmpty.length - 1 && gap > Duration.zero) {
        await Future.delayed(gap);
      }
    }
  }

  /// Check if currently speaking
  bool get isSpeaking => _isSpeaking;

  /// Stop any ongoing speech
  Future<void> stop() async {
    _stopRequested = true;
    final tts = _tts;
    if (!_isInitialized || tts == null) {
      _completeSpeaking();
      return;
    }

    try {
      await tts.stop();
    } catch (_) {
      // Ignore platform stop errors while resetting local speaking state
    } finally {
      _completeSpeaking();
    }
  }

  /// Check if initialized
  bool get initialized => _isInitialized;

  /// Dispose resources
  void dispose() {
    _stopRequested = true;
    try {
      _tts?.stop();
    } catch (_) {
      // Ignore dispose stop errors
    }
    _completeSpeaking();
    _isInitialized = false;
  }
}