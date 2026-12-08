/// Speech-to-Text Service for voice command recognition
/// Manages microphone access and speech recognition with proper state management
import 'package:speech_to_text/speech_to_text.dart';

/// Typedef for no-argument callbacks
typedef VoidCallback = void Function();

/// Speech-to-Text Service for voice command recognition
class STTService {
  final SpeechToText _speech = SpeechToText();
  bool _isListening = false;
  bool _isInitialized = false;
  String _currentWords = '';
  String _listenedText = '';
  VoidCallback? _onError;
  void Function(String)? _onResult;
  VoidCallback? _onListeningDone;

  /// Initialize the speech recognition service
  Future<void> initialize() async {
    try {
      final bool available = await _speech.initialize(
        onError: (error) {
          _onError?.call();
        },
        onStatus: (state) {
          if (state == 'notListening') {
            _isListening = false;
            _onListeningDone?.call();
          }
        },
      );
      _isInitialized = available;
    } catch (e) {
      _isInitialized = false;
    }
  }

  /// Start listening for speech with timeout
  Future<void> startListening({
    Duration timeout = const Duration(seconds: 10),
    void Function(String)? onResult,
    VoidCallback? onError,
    VoidCallback? onListeningDone,
  }) async {
    if (_isListening && _speech.isListening) {
      return;
    }
    if (!_isInitialized) {
      await initialize();
      if (!_isInitialized) {
        onError?.call();
        return;
      }
    }
    try {
      _onResult = onResult;
      _onError = onError;
      _onListeningDone = onListeningDone;
      _isListening = true;
      await _speech.listen(
        listenFor: timeout,
        pauseFor: const Duration(seconds: 2),
        onResult: (result) {
          _currentWords = result.recognizedWords;
          if (result.finalResult) {
            _listenedText = result.recognizedWords;
            _isListening = false;
            _onResult?.call(_listenedText);
          }
        },
      );
    } catch (e) {
      _isListening = false;
      onError?.call();
    }
  }

  /// Stop listening for speech immediately
  Future<void> stopListening() async {
    if (_isListening) {
      try { await _speech.stop(); } catch (e) {}
      _isListening = false;
    }
  }

  /// Get current recognized words (streaming - interim results)
  String get currentWords => _currentWords;

  /// Get the last listened text (final result)
  String get listenedText => _listenedText;

  /// Check if currently listening
  bool get isListening => _isListening;

  /// Check if initialized
  bool get initialized => _isInitialized;

  /// Set error callback
  void setErrorCallback(VoidCallback callback) { _onError = callback; }

  /// Set result callback
  void setResultCallback(void Function(String) callback) { _onResult = callback; }

  /// Dispose resources
  void dispose() {
    stopListening();
    _speech.stop();
    _isListening = false;
    _isInitialized = false;
  }
}
