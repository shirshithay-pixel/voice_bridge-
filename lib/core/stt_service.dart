/// Speech-to-Text Service for voice command recognition.
/// Implements a logical listening session with >=5s initial wait, burst recovery
/// across Android recognizer cutoffs, 5-second post-speech silence timer,
/// single-session vibration trigger, and timestamped diagnostic logging.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_to_text.dart';

import 'vibration_service.dart';
import 'voice_config.dart';

/// Typedef for no-argument callbacks
typedef VoidCallback = void Function();

/// Categorized speech recognition error types
enum STTErrorType {
  none,
  silence,
  network,
  permission,
  busy,
  client,
  audio,
  language,
  unavailable,
  unknown,
}

/// Backend abstraction around [SpeechToText] so session timing and burst
/// recovery can be unit-tested deterministically without platform channels.
abstract class SpeechRecognitionBackend {
  bool get isListening;
  Future<bool> get hasPermission;
  Future<bool> initialize({
    required void Function(String errorMsg) onError,
    required void Function(String status) onStatus,
  });
  Future<void> listen({
    required Duration listenFor,
    required Duration pauseFor,
    String? localeId,
    required void Function(String words, bool isFinal) onResult,
  });
  Future<void> stop();
  Future<void> cancel();
  Future<String?> resolveLocale(List<String> preferredLocales);
}

class _PluginSpeechBackend implements SpeechRecognitionBackend {
  final SpeechToText _speech = SpeechToText();

  @override
  bool get isListening => _speech.isListening;

  @override
  Future<bool> get hasPermission => _speech.hasPermission;

  @override
  Future<bool> initialize({
    required void Function(String errorMsg) onError,
    required void Function(String status) onStatus,
  }) {
    return _speech.initialize(
      onError: (error) => onError(error.errorMsg),
      onStatus: onStatus,
    );
  }

  @override
  Future<void> listen({
    required Duration listenFor,
    required Duration pauseFor,
    String? localeId,
    required void Function(String words, bool isFinal) onResult,
  }) {
    return _speech.listen(
      listenOptions: SpeechListenOptions(
        listenFor: listenFor,
        pauseFor: pauseFor,
        localeId: localeId,
        cancelOnError: false,
        partialResults: true,
        listenMode: ListenMode.dictation,
      ),
      onResult: (result) {
        onResult(result.recognizedWords, result.finalResult);
      },
    );
  }

  @override
  Future<void> stop() => _speech.stop();

  @override
  Future<void> cancel() => _speech.cancel();

  @override
  Future<String?> resolveLocale(List<String> preferredLocales) async {
    try {
      final sysLocale = await _speech.systemLocale();
      if (sysLocale != null &&
          sysLocale.localeId.toLowerCase().startsWith('en')) {
        return sysLocale.localeId;
      }
      final available = await _speech.locales();
      for (final preferred in preferredLocales) {
        final normPreferred = preferred.toLowerCase().replaceAll('-', '_');
        for (final loc in available) {
          final normLoc = loc.localeId.toLowerCase().replaceAll('-', '_');
          if (normLoc == normPreferred) {
            return loc.localeId;
          }
        }
      }
      return sysLocale?.localeId;
    } catch (_) {
      return null;
    }
  }
}

/// Speech-to-Text Service for voice command recognition
class STTService {
  final SpeechRecognitionBackend _backend;
  final VibrationService _vibrationService;
  final VoiceConfig _config;

  bool _isListening = false;
  bool _isInitialized = false;
  bool _sessionSettled = true;
  bool _hasDetectedSpeech = false;
  bool _burstInFlight = false;
  bool _cancellingBurst = false;
  int _logicalSessionId = 0;
  int _burstCount = 0;
  int _transientRetryCount = 0;
  DateTime? _sessionStartTime;
  String _voiceStateName = 'unknown';

  String? _selectedLocaleId;
  String _activeBurstWords = '';
  final List<String> _committedSegments = [];
  String _listenedText = '';
  String _lastError = '';
  STTErrorType _lastErrorType = STTErrorType.none;

  Timer? _initialWaitTimer;
  Timer? _silenceTimer;
  Timer? _maxSessionTimer;
  Timer? _restartTimer;

  VoidCallback? _onError;
  void Function(String)? _onResult;
  VoidCallback? _onListeningDone;

  STTService({
    SpeechRecognitionBackend? backend,
    VibrationService? vibrationService,
    VoiceConfig config = const VoiceConfig(),
  })  : _backend = backend ?? _PluginSpeechBackend(),
        _vibrationService = vibrationService ?? VibrationService(),
        _config = config;

  String _redactPartialForLog(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return '<empty>';
    final isSensitiveState = _voiceStateName.contains('email') ||
        _voiceStateName.contains('recipient') ||
        trimmed.contains('@');
    if (!kDebugMode || isSensitiveState) {
      return '<redacted len=${trimmed.length}>';
    }
    return '"$trimmed"';
  }

  void _logEvent(
    int sessionId,
    String eventTag, {
    String? partialText,
    String reason = '',
  }) {
    final now = DateTime.now();
    final elapsedMs = _sessionStartTime == null
        ? 0
        : now.difference(_sessionStartTime!).inMilliseconds;
    final partial = partialText ?? currentWords;
    debugPrint(
      '[$eventTag] ts=${now.toIso8601String()} elapsedMs=$elapsedMs '
      'sessionId=$sessionId voiceState=$_voiceStateName '
      'speechDetected=$_hasDetectedSpeech '
      'partial=${_redactPartialForLog(partial)} '
      'reason=${reason.isEmpty ? "none" : reason}',
    );
  }

  /// Initialize the speech recognition service and resolve recognition locale
  Future<void> initialize() async {
    try {
      final bool available = await _backend.initialize(
        onError: _handleBackendError,
        onStatus: _handleBackendStatus,
      );
      _isInitialized = available;
      if (available) {
        _selectedLocaleId =
            await _backend.resolveLocale(_config.preferredLocales);
      }
    } catch (e) {
      _isInitialized = false;
    }
  }

  /// Selected speech recognition locale (if resolved)
  String? get selectedLocaleId => _selectedLocaleId;

  /// Explicitly override recognition locale (e.g. 'en_IN' or 'en_US')
  void setLocale(String? localeId) {
    _selectedLocaleId = localeId;
  }

  /// Start listening for speech with single-session ownership.
  ///
  /// Guarantees:
  /// - Triggers a single non-blocking 1000ms vibration when the session starts.
  /// - Remains ready for at least [VoiceConfig.initialNoSpeechTimeout] (5s)
  ///   even when no speech is detected.
  /// - Restarts short native recognizer bursts transparently without losing
  ///   partial speech.
  /// - Waits for [VoiceConfig.postSpeechSilenceTimeout] (5s) of continuous
  ///   silence after the last speech event before finalizing the utterance.
  Future<void> startListening({
    Duration? timeout,
    Duration? pauseFor,
    String voiceStateName = 'unknown',
    void Function(String)? onResult,
    VoidCallback? onError,
    VoidCallback? onListeningDone,
  }) async {
    await stopListening(reason: 'new_session_requested');

    if (!_isInitialized) {
      await initialize();
      if (!_isInitialized) {
        _lastError = 'Speech recognition unavailable';
        _lastErrorType = STTErrorType.unavailable;
        _logEvent(
          _logicalSessionId,
          'STT_ERROR',
          reason: 'initialize_failed',
        );
        onError?.call();
        return;
      }
    }

    final hasPerm = await _backend.hasPermission;
    if (!hasPerm) {
      _lastError = 'error_permission';
      _lastErrorType = STTErrorType.permission;
      _logEvent(
        _logicalSessionId,
        'STT_ERROR',
        reason: 'microphone_permission_denied',
      );
      onError?.call();
      return;
    }

    final sessionId = ++_logicalSessionId;
    _sessionStartTime = DateTime.now();
    _voiceStateName = voiceStateName;
    _sessionSettled = false;
    _hasDetectedSpeech = false;
    _burstInFlight = false;
    _cancellingBurst = false;
    _burstCount = 0;
    _transientRetryCount = 0;
    _activeBurstWords = '';
    _committedSegments.clear();
    _lastError = '';
    _lastErrorType = STTErrorType.none;
    _onResult = onResult;
    _onError = onError;
    _onListeningDone = onListeningDone;
    _isListening = true;

    final requestedInitialWait = timeout ?? _config.initialNoSpeechTimeout;
    final effectiveInitialWait =
        requestedInitialWait >= _config.initialNoSpeechTimeout
            ? requestedInitialWait
            : _config.initialNoSpeechTimeout;

    _logEvent(
      sessionId,
      'STT_START',
      reason:
          'initialWait=${effectiveInitialWait.inMilliseconds}ms,silenceWait=${_config.postSpeechSilenceTimeout.inMilliseconds}ms,locale=${_selectedLocaleId ?? "system"}',
    );

    // Fire-and-forget 1000ms vibration once at logical session start.
    unawaited(
      _vibrationService.vibrate(durationMs: _config.listeningVibrationMs),
    );

    _initialWaitTimer = Timer(
      effectiveInitialWait,
      () => _handleInitialWaitExpired(sessionId),
    );
    _maxSessionTimer = Timer(
      _config.maxLogicalSessionDuration,
      () => _handleMaxSessionReached(sessionId),
    );

    await _startNativeBurst(sessionId);
  }

  Future<void> _startNativeBurst(int sessionId) async {
    if (sessionId != _logicalSessionId || _sessionSettled || _burstInFlight) {
      return;
    }

    // Ensure any previous native burst (such as post-onResults Android state
    // waiting on onEndOfSpeech) is cleanly cancelled before starting a new one.
    if (_backend.isListening) {
      await _cancelBurstQuietly();
      if (sessionId != _logicalSessionId || _sessionSettled) return;
    }

    _burstInFlight = true;
    _burstCount++;
    _activeBurstWords = '';
    if (_burstCount > 1) {
      _logEvent(
        sessionId,
        'STT_RESTART',
        reason: 'native_burst_$_burstCount',
      );
    }

    try {
      await _backend.listen(
        listenFor: _config.nativeBurstListenFor,
        pauseFor: _config.nativeBurstPauseFor,
        localeId: _selectedLocaleId,
        onResult: (words, isFinal) {
          _handleBackendResult(sessionId, words, isFinal);
        },
      );

      // On Android, SpeechToTextPlugin.startListening returns false silently if
      // the recognizer had not yet transitioned out of listening; retry shortly.
      if (sessionId == _logicalSessionId &&
          !_sessionSettled &&
          _burstInFlight &&
          !_backend.isListening) {
        _burstInFlight = false;
        _scheduleBurstRestart(
          sessionId,
          delay: const Duration(milliseconds: 250),
          reason: 'backend_did_not_enter_listening',
        );
      }
    } catch (e) {
      _burstInFlight = false;
      if (sessionId == _logicalSessionId && !_sessionSettled) {
        _settleWithError(e.toString(), STTErrorType.unknown);
      }
    }
  }

  Future<void> _cancelBurstQuietly() async {
    _cancellingBurst = true;
    try {
      await _backend.cancel();
    } catch (_) {
      // Ignore backend cancel errors between bursts
    } finally {
      _cancellingBurst = false;
    }
  }

  void _handleBackendResult(int sessionId, String words, bool isFinal) {
    if (sessionId != _logicalSessionId || _sessionSettled) return;

    final trimmed = words.trim();
    if (trimmed.isNotEmpty) {
      _transientRetryCount = 0;

      if (!_hasDetectedSpeech) {
        _hasDetectedSpeech = true;
        _initialWaitTimer?.cancel();
        _initialWaitTimer = null;
        _logEvent(
          sessionId,
          'FIRST_SPEECH',
          partialText: trimmed,
          reason: 'initial_speech_detected',
        );
      }

      if (trimmed != _activeBurstWords || _silenceTimer == null) {
        _activeBurstWords = trimmed;
        _logEvent(
          sessionId,
          'PARTIAL_RESULT',
          reason: isFinal ? 'burst_final_result' : 'interim_result',
        );
        _resetSilenceTimer(sessionId);
      }
    }

    if (isFinal) {
      _commitActiveBurst();
      _burstInFlight = false;
      _logEvent(
        sessionId,
        'STT_DONE',
        reason: 'platform_final_result_received',
      );

      if (_hasDetectedSpeech && _silenceTimer != null && !_sessionSettled) {
        // Cancel the completed Android recognizer immediately (avoiding its
        // 5-second onEndOfSpeech lock) and reopen a fresh listening burst so
        // resumed speech during the 5s silence window is captured seamlessly.
        unawaited(_restartBurstAfterFinal(sessionId));
      }
    }
  }

  Future<void> _restartBurstAfterFinal(int sessionId) async {
    if (sessionId != _logicalSessionId || _sessionSettled) return;
    if (_backend.isListening) {
      await _cancelBurstQuietly();
    }
    if (sessionId == _logicalSessionId && !_sessionSettled) {
      _scheduleBurstRestart(
        sessionId,
        reason: 'keep_alive_during_post_speech_silence_window',
      );
    }
  }

  void _handleBackendStatus(String status) {
    final sessionId = _logicalSessionId;
    if (_sessionSettled || _cancellingBurst) return;

    if (status == 'notListening') {
      _burstInFlight = false;
      _commitActiveBurst();
      _logEvent(
        sessionId,
        'STT_NOT_LISTENING',
        reason: 'platform_status_notListening',
      );
      if (!_sessionSettled) {
        _scheduleBurstRestart(
          sessionId,
          reason: 'recover_after_notListening',
        );
      }
    } else if (status == 'done') {
      _burstInFlight = false;
      _commitActiveBurst();
      _logEvent(
        sessionId,
        'STT_DONE',
        reason: 'platform_status_done',
      );
      if (!_sessionSettled) {
        _scheduleBurstRestart(
          sessionId,
          reason: 'recover_after_done',
        );
      }
    }
  }

  void _handleBackendError(String errorMsg) {
    final sessionId = _logicalSessionId;
    if (_sessionSettled || _cancellingBurst) return;

    _burstInFlight = false;
    final errorType = classifyError(errorMsg);
    _logEvent(
      sessionId,
      'STT_ERROR',
      reason: 'error=$errorMsg,type=$errorType',
    );

    if (errorType == STTErrorType.silence) {
      _commitActiveBurst();
      if (!_sessionSettled) {
        _scheduleBurstRestart(
          sessionId,
          reason: 'recover_after_android_silence_timeout',
        );
      }
      return;
    }

    if ((errorType == STTErrorType.busy || errorType == STTErrorType.client) &&
        _transientRetryCount < 6) {
      _transientRetryCount++;
      _commitActiveBurst();
      unawaited(_cancelBurstAndRestart(sessionId, _transientRetryCount));
      return;
    }

    // Preserve any partial speech already committed before failing
    _commitActiveBurst();
    _settleWithError(errorMsg, errorType);
  }

  Future<void> _cancelBurstAndRestart(int sessionId, int attempt) async {
    await _cancelBurstQuietly();
    if (sessionId == _logicalSessionId && !_sessionSettled) {
      _scheduleBurstRestart(
        sessionId,
        delay: Duration(milliseconds: 250 * attempt),
        reason: 'recover_after_transient_error_attempt_$attempt',
      );
    }
  }

  void _scheduleBurstRestart(
    int sessionId, {
    Duration? delay,
    required String reason,
  }) {
    if (sessionId != _logicalSessionId || _sessionSettled) return;
    _restartTimer?.cancel();
    final effectiveDelay = delay ?? _config.burstRestartDelay;
    _logEvent(
      sessionId,
      'STT_RESTART',
      reason: '$reason (delay=${effectiveDelay.inMilliseconds}ms)',
    );
    _restartTimer = Timer(effectiveDelay, () {
      if (sessionId == _logicalSessionId && !_sessionSettled) {
        _startNativeBurst(sessionId);
      }
    });
  }

  void _resetSilenceTimer(int sessionId) {
    final wasActive = _silenceTimer != null;
    _silenceTimer?.cancel();
    _silenceTimer = Timer(
      _config.postSpeechSilenceTimeout,
      () => _handleSilenceCompleted(sessionId),
    );
    _logEvent(
      sessionId,
      wasActive ? 'SILENCE_TIMER_RESET' : 'SILENCE_TIMER_STARTED',
      reason: 'duration=${_config.postSpeechSilenceTimeout.inMilliseconds}ms',
    );
  }

  void _handleInitialWaitExpired(int sessionId) {
    if (sessionId != _logicalSessionId || _sessionSettled) return;
    if (_hasDetectedSpeech) return;

    _logEvent(
      sessionId,
      'NO_SPEECH_TIMEOUT',
      reason: 'initial_no_speech_window_elapsed',
    );
    _sessionSettled = true;
    _cancelTimers();
    _isListening = false;
    _burstInFlight = false;
    _cancelBackendQuietly();
    _logEvent(sessionId, 'STT_STOP', reason: 'no_speech_timeout');
    _onListeningDone?.call();
  }

  void _handleSilenceCompleted(int sessionId) {
    if (sessionId != _logicalSessionId || _sessionSettled) return;
    _finalizeRecognizedSpeech(sessionId);
  }

  void _handleMaxSessionReached(int sessionId) {
    if (sessionId != _logicalSessionId || _sessionSettled) return;
    _commitActiveBurst();
    if (_committedSegments.isNotEmpty) {
      _finalizeRecognizedSpeech(
        sessionId,
        reason: 'max_logical_session_duration_reached',
      );
    } else {
      _handleInitialWaitExpired(sessionId);
    }
  }

  void _finalizeRecognizedSpeech(
    int sessionId, {
    String reason = 'post_speech_silence_5s_elapsed',
  }) {
    _sessionSettled = true;
    _cancelTimers();
    _isListening = false;
    _burstInFlight = false;
    _commitActiveBurst();
    _cancelBackendQuietly();

    final combined = _committedSegments.join(' ').trim();
    _listenedText = combined;
    _logEvent(
      sessionId,
      'FINAL_RESULT_PROCESSED',
      partialText: combined,
      reason: reason,
    );
    _logEvent(sessionId, 'STT_STOP', reason: reason);

    if (combined.isEmpty) {
      _onListeningDone?.call();
    } else {
      _onResult?.call(combined);
    }
  }

  void _settleWithError(String errorMsg, STTErrorType errorType) {
    if (_sessionSettled) return;
    final sessionId = _logicalSessionId;
    _sessionSettled = true;
    _cancelTimers();
    _isListening = false;
    _burstInFlight = false;
    _lastError = errorMsg;
    _lastErrorType = errorType;
    _cancelBackendQuietly();
    _logEvent(
      sessionId,
      'STT_STOP',
      reason: 'settled_with_error_${errorType.name}',
    );
    _onError?.call();
  }

  void _commitActiveBurst() {
    final trimmed = _activeBurstWords.trim();
    if (trimmed.isNotEmpty) {
      _committedSegments.add(trimmed);
      _activeBurstWords = '';
    }
  }

  /// Classify platform error strings into actionable [STTErrorType] values
  static STTErrorType classifyError(String errorMsg) {
    final lower = errorMsg.toLowerCase();
    if (lower.contains('no_match') || lower.contains('speech_timeout')) {
      return STTErrorType.silence;
    }
    if (lower.contains('permission')) {
      return STTErrorType.permission;
    }
    if (lower.contains('network') ||
        lower.contains('server') ||
        lower.contains('too_many_requests')) {
      return STTErrorType.network;
    }
    if (lower.contains('busy')) {
      return STTErrorType.busy;
    }
    if (lower.contains('client')) {
      return STTErrorType.client;
    }
    if (lower.contains('audio')) {
      return STTErrorType.audio;
    }
    if (lower.contains('language')) {
      return STTErrorType.language;
    }
    return STTErrorType.unknown;
  }

  void _cancelTimers() {
    _initialWaitTimer?.cancel();
    _initialWaitTimer = null;
    _silenceTimer?.cancel();
    _silenceTimer = null;
    _maxSessionTimer?.cancel();
    _maxSessionTimer = null;
    _restartTimer?.cancel();
    _restartTimer = null;
  }

  void _cancelBackendQuietly() {
    _cancellingBurst = true;
    try {
      _backend.cancel();
    } catch (_) {
      // Ignore backend cancel errors during session teardown
    } finally {
      _cancellingBurst = false;
    }
  }

  /// Stop listening for speech immediately and invalidate the active session
  Future<void> stopListening({String reason = 'manual_stop'}) async {
    final prevSession = _logicalSessionId;
    final wasActive = _isListening || !_sessionSettled;
    _logicalSessionId++;
    _sessionSettled = true;
    _hasDetectedSpeech = false;
    _burstInFlight = false;
    _cancelTimers();
    _onResult = null;
    _onError = null;
    _onListeningDone = null;
    if (_isListening || _backend.isListening) {
      await _cancelBurstQuietly();
    }
    _isListening = false;
    if (wasActive) {
      _logEvent(prevSession, 'STT_STOP', reason: reason);
    }
  }

  /// Get current recognized words (streaming across active bursts)
  String get currentWords {
    return [
      ..._committedSegments,
      if (_activeBurstWords.isNotEmpty) _activeBurstWords,
    ].join(' ').trim();
  }

  /// Get the last listened text (final result)
  String get listenedText => _listenedText;

  /// Get the most recent STT error message
  String get lastError => _lastError;

  /// Categorized type of the most recent STT error
  STTErrorType get lastErrorType => _lastErrorType;

  /// Check if the last error was a silence / no-match condition
  bool get isLastErrorSilence => _lastErrorType == STTErrorType.silence;

  /// Active logical session ID
  int get activeSessionId => _logicalSessionId;

  /// Whether any speech was detected during the current session
  bool get hasDetectedSpeech => _hasDetectedSpeech;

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
    _logicalSessionId++;
    _sessionSettled = true;
    _cancelTimers();
    _onResult = null;
    _onError = null;
    _onListeningDone = null;
    _cancelBackendQuietly();
    _isListening = false;
    _isInitialized = false;
  }
}
