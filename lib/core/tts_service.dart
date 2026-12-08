/// Text-to-Speech Service for voice feedback
/// Handles all spoken output for the voice-first assistant
/// Uses flutter_tts which provides native text-to-speech on both iOS and Android
import 'package:flutter_tts/flutter_tts.dart';

/// Text-to-Speech Service for voice feedback
/// Handles all spoken output for the voice-first assistant
class TTSService {
  final FlutterTts _tts = FlutterTts();
  bool _isInitialized = false;
  bool _isSpeaking = false;

  /// Initialize the TTS engine
  /// Sets up language support for English and Hindi
  Future<void> initialize() async {
    try {
      // Try to set language to English first
      await _tts.setLanguage('en-US');

      // Set volume to maximum for clear audio
      await _tts.setVolume(1.0);

      // Set speech rate - 0.5 is moderate speed for clear communication
      await _tts.setSpeechRate(0.5);

      // Set pitch for clearer voice
      await _tts.setPitch(1.0);

      // Listen for speech start/stop events
      _tts.setStartHandler(() {
        _isSpeaking = true;
      });

      _tts.setCompletionHandler(() {
        _isSpeaking = false;
      });

      _tts.setCancelHandler(() {
        _isSpeaking = false;
      });

      _isInitialized = true;
    } catch (e) {
      // If primary language fails, try Hindi as backup
      try {
        await _tts.setLanguage('hi-IN');
        await _tts.setVolume(1.0);
        await _tts.setSpeechRate(0.5);
        await _tts.setPitch(1.0);
        _isInitialized = true;
      } catch (e2) {
        _isInitialized = false;
      }
    }
  }

  /// Speak a message through TTS
  /// This method blocks until speaking completes (for synchronization)
  Future<void> speak(String message) async {
    if (!_isInitialized) return;

    try {
      _isSpeaking = true;
      await _tts.speak(message);
    } catch (e) {
      _isSpeaking = false;
    }
  }

  /// Speak a message and wait for completion
  /// Use this when you need TTS to finish before starting STT
  Future<void> speakAndWait(String message) async {
    if (!_isInitialized) return;

    try {
      await _tts.speak(message);
      // Ensure speaking has completed
      while (_isSpeaking) {
        await Future.delayed(const Duration(milliseconds: 100));
      }
    } catch (e) {
      _isSpeaking = false;
    }
  }

  /// Check if currently speaking
  bool get isSpeaking => _isSpeaking;

  /// Stop any ongoing speech
  Future<void> stop() async {
    if (!_isInitialized) return;

    try {
      await _tts.stop();
      _isSpeaking = false;
    } catch (e) {
      _isSpeaking = false;
    }
  }

  /// Check if initialized
  bool get initialized => _isInitialized;

  /// Dispose resources
  void dispose() {
    _tts.stop();
    _isInitialized = false;
    _isSpeaking = false;
  }
}