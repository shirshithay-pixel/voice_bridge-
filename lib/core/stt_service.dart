/// Speech-to-Text Service for voice command recognition.
/// Manages microphone access and single-session speech recognition state.
library;

import 'package:speech_to_text/speech_to_text.dart';

/// Typedef for no-argument callbacks
typedef VoidCallback = void Function();

/// Speech-to-Text Service for voice command recognition
class STTService {
  final SpeechToText _speech = SpeechToText();
  bool _isListening = false;
  bool _isInitialized = false;
  bool _sessionSettled = false;
  int _sessionId = 0;
  String _currentWords = '';
  String _listenedText = '';
  String _lastError = '';
  VoidCallback? _onError;
  void Function(String)? _onResult;
  VoidCallback? _onListeningDone;

  /// Initialize the speech recognition service
  Future<void> initialize() async {
    try {
      final bool available = await _speech.initialize(
        onError: (error) {
          final activeSession = _sessionId;
          _lastError = error.errorMsg;
          _isListening = false;
          if (_sessionSettled || activeSession != _sessionId) return;
          _sessionSettled = true;
          final errorMsg = error.errorMsg.toLowerCase();
          if ((errorMsg.contains('no_match') ||
                  errorMsg.contains('speech_timeout')) &&
              _currentWords.trim().isNotEmpty) {
            _listenedText = _currentWords.trim();
            _onResult?.call(_listenedText);
            return;
          }
          _onError?.call();
        },
        onStatus: (state) {
          if (state == 'notListening' || state == 'done') {
            final activeSession = _sessionId;
            _isListening = false;
            if (_sessionSettled || activeSession != _sessionId) return;
            _sessionSettled = true;
            if (_currentWords.trim().isNotEmpty) {
              _listenedText = _currentWords.trim();
              _onResult?.call(_listenedText);
            } else {
              _onListeningDone?.call();
            }
          }
        },
      );
      _isInitialized = available;
    } catch (e) {
      _isInitialized = false;
    }
  }

  /// Start listening for speech with single-session ownership
  Future<void> startListening({
    Duration timeout = const Duration(seconds: 10),
    Duration pauseFor = const Duration(seconds: 2),
    void Function(String)? onResult,
    VoidCallback? onError,
    VoidCallback? onListeningDone,
  }) async {
    if (_isListening && _speech.isListening) {
      await stopListening();
    }
    if (!_isInitialized) {
      await initialize();
      if (!_isInitialized) {
        _lastError = 'Speech recognition unavailable';
        onError?.call();
        return;
      }
    }

    final sessionId = ++_sessionId;
    _sessionSettled = false;
    _currentWords = '';
    _lastError = '';
    _onResult = onResult;
    _onError = onError;
    _onListeningDone = onListeningDone;
    _isListening = true;

    try {
      await _speech.listen(
        listenOptions: SpeechListenOptions(
          listenFor: timeout,
          pauseFor: pauseFor,
          cancelOnError: true,
          partialResults: true,
        ),
        onResult: (result) {
          if (sessionId != _sessionId || _sessionSettled) return;
          _currentWords = result.recognizedWords;
          if (result.finalResult) {
            _sessionSettled = true;
            _listenedText = result.recognizedWords.trim();
            _isListening = false;
            if (_listenedText.isEmpty) {
              _onListeningDone?.call();
            } else {
              _onResult?.call(_listenedText);
            }
          }
        },
      );
    } catch (e) {
      if (sessionId == _sessionId && !_sessionSettled) {
        _sessionSettled = true;
        _isListening = false;
        _lastError = e.toString();
        onError?.call();
      }
    }
  }

  /// Stop listening for speech immediately and invalidate the active session
  Future<void> stopListening() async {
    _sessionId++;
    _sessionSettled = true;
    _onResult = null;
    _onError = null;
    _onListeningDone = null;
    if (_isListening || _speech.isListening) {
      try {
        await _speech.stop();
      } catch (_) {
        // Ignore platform stop errors during teardown
      }
    }
    _isListening = false;
  }

  /// Get current recognized words (streaming - interim results)
  String get currentWords => _currentWords;

  /// Get the last listened text (final result)
  String get listenedText => _listenedText;

  /// Get the most recent STT error message
  String get lastError => _lastError;

  /// Check if the last error was a silence / no-match condition
  bool get isLastErrorSilence {
    final lower = _lastError.toLowerCase();
    return lower.contains('no_match') || lower.contains('speech_timeout');
  }

  /// Check if currently listening
  bool get isListening => _isListening;

  /// Check if initialized
  bool get initialized => _isInitialized;

  /// Set error callback
  void setErrorCallback(VoidCallback callback) {
    _onError = callback;
  }

  /// Set result callback
  void setResultCallback(void Function(String) callback) {
    _onResult = callback;
  }

  /// Dispose resources
  void dispose() {
    _sessionId++;
    _sessionSettled = true;
    _onResult = null;
    _onError = null;
    _onListeningDone = null;
    try {
      _speech.stop();
    } catch (_) {
      // Ignore platform errors on dispose
    }
    _isListening = false;
    _isInitialized = false;
  }
}
