/// Text-to-Speech Service for voice feedback.
/// Handles all spoken output for the voice-first assistant using flutter_tts.
library;

import 'dart:async';

import 'package:flutter_tts/flutter_tts.dart';

/// Text-to-Speech Service for voice feedback
/// Handles all spoken output for the voice-first assistant
class TTSService {
  final FlutterTts _tts = FlutterTts();
  bool _isInitialized = false;
  bool _isSpeaking = false;
  Completer<void>? _speakCompleter;

  /// Initialize the TTS engine
  /// Sets up language support for English and Hindi
  Future<void> initialize() async {
    try {
      await _configureEngine('en-US');
      _isInitialized = true;
    } catch (e) {
      // If primary language fails, try Hindi as backup
      try {
        await _configureEngine('hi-IN');
        _isInitialized = true;
      } catch (e2) {
        _isInitialized = false;
      }
    }
  }

  Future<void> _configureEngine(String language) async {
    await _tts.setLanguage(language);
    await _tts.setVolume(1.0);
    await _tts.setSpeechRate(0.5);
    await _tts.setPitch(1.0);
    await _tts.awaitSpeakCompletion(true);

    _tts.setStartHandler(() {
      _isSpeaking = true;
    });

    _tts.setCompletionHandler(() {
      _completeSpeaking();
    });

    _tts.setCancelHandler(() {
      _completeSpeaking();
    });

    _tts.setErrorHandler((msg) {
      _completeSpeaking();
    });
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
  Future<void> speak(String message) async {
    if (!_isInitialized || message.trim().isEmpty) return;

    try {
      _isSpeaking = true;
      await _tts.speak(message);
    } catch (e) {
      _completeSpeaking();
    }
  }

  /// Speak a message and wait until speaking finishes.
  /// Use this when TTS must finish completely before starting STT.
  Future<void> speakAndWait(String message) async {
    if (!_isInitialized || message.trim().isEmpty) return;

    if (_isSpeaking) {
      await stop();
    }

    final completer = Completer<void>();
    _speakCompleter = completer;
    _isSpeaking = true;

    try {
      final result = await _tts.speak(message);
      if (result == 0) {
        _completeSpeaking();
        return;
      }
      if (!completer.isCompleted) {
        // awaitSpeakCompletion(true) normally waits until done, and the
        // completion/cancel/error handlers also resolve this completer.
        // The timeout protects against platform handler misses.
        await completer.future.timeout(
          const Duration(seconds: 45),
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

  /// Check if currently speaking
  bool get isSpeaking => _isSpeaking;

  /// Stop any ongoing speech
  Future<void> stop() async {
    if (!_isInitialized) return;

    try {
      await _tts.stop();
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
    _tts.stop();
    _completeSpeaking();
    _isInitialized = false;
  }
}