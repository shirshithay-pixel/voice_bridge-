/// Unit tests for STTService logical listening session, 5-second no-speech window,
/// 5-second post-speech silence timer, Android burst recovery, 1-second vibration,
/// and duplicate session prevention.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:voice_first_assistant/core/stt_service.dart';
import 'package:voice_first_assistant/core/vibration_service.dart';
import 'package:voice_first_assistant/core/voice_config.dart';

class FakeSpeechBackend implements SpeechRecognitionBackend {
  bool initialized = true;
  bool permission = true;
  bool listening = false;
  int listenCallCount = 0;
  int cancelCallCount = 0;
  int maxConcurrentListens = 0;
  int _activeBurstCount = 0;

  void Function(String errorMsg)? _onError;
  void Function(String status)? _onStatus;
  void Function(String words, bool isFinal)? _onResult;

  @override
  bool get isListening => listening;

  @override
  Future<bool> get hasPermission async => permission;

  @override
  Future<bool> initialize({
    required void Function(String errorMsg) onError,
    required void Function(String status) onStatus,
  }) async {
    _onError = onError;
    _onStatus = onStatus;
    return initialized;
  }

  @override
  Future<void> listen({
    required Duration listenFor,
    required Duration pauseFor,
    String? localeId,
    required void Function(String words, bool isFinal) onResult,
  }) async {
    listenCallCount++;
    _activeBurstCount++;
    if (_activeBurstCount > maxConcurrentListens) {
      maxConcurrentListens = _activeBurstCount;
    }
    listening = true;
    _onResult = onResult;
  }

  @override
  Future<void> stop() async {
    listening = false;
    _activeBurstCount = 0;
  }

  @override
  Future<void> cancel() async {
    cancelCallCount++;
    listening = false;
    _activeBurstCount = 0;
  }

  @override
  Future<String?> resolveLocale(List<String> preferredLocales) async {
    return 'en_IN';
  }

  void emitResult(String words, {bool isFinal = false}) {
    _onResult?.call(words, isFinal);
    if (isFinal) {
      listening = false;
      _activeBurstCount = 0;
    }
  }

  void emitStatus(String status) {
    if (status == 'notListening' || status == 'done') {
      listening = false;
      _activeBurstCount = 0;
    }
    _onStatus?.call(status);
  }

  void emitError(String errorMsg) {
    listening = false;
    _activeBurstCount = 0;
    _onError?.call(errorMsg);
  }
}

void main() {
  testWidgets(
      'listening does not stop at 1s or 2s and triggers no-speech timeout after 5s',
      (WidgetTester tester) async {
    final backend = FakeSpeechBackend();
    final vibrations = <int>[];
    final stt = STTService(
      backend: backend,
      vibrationService: VibrationService(
        customHandler: (ms) async => vibrations.add(ms),
      ),
      config: const VoiceConfig(
        initialNoSpeechTimeout: Duration(seconds: 5),
        postSpeechSilenceTimeout: Duration(seconds: 5),
      ),
    );
    await stt.initialize();

    var doneCalled = 0;
    var resultCalled = 0;
    await stt.startListening(
      timeout: const Duration(seconds: 2), // Must still enforce >= 5s
      onResult: (_) => resultCalled++,
      onListeningDone: () => doneCalled++,
    );

    // Exactly one 1000ms vibration on start
    expect(vibrations, [1000]);

    // At 1 second: still listening
    await tester.pump(const Duration(seconds: 1));
    expect(stt.isListening, isTrue);
    expect(doneCalled, 0);

    // At 1.5 seconds: simulate Android recognizer timeout/status cutoff
    await tester.pump(const Duration(milliseconds: 500));
    backend.emitError('error_speech_timeout');
    backend.emitStatus('notListening');
    await tester.pump(const Duration(milliseconds: 200));

    // At ~2 seconds: burst restarted cleanly, still listening, NO extra vibration
    await tester.pump(const Duration(milliseconds: 300));
    expect(stt.isListening, isTrue);
    expect(doneCalled, 0);
    expect(backend.listenCallCount, greaterThanOrEqualTo(2));
    expect(vibrations, [1000]);

    // At 4.5 seconds: still active
    await tester.pump(const Duration(milliseconds: 2500));
    expect(stt.isListening, isTrue);
    expect(doneCalled, 0);

    // At 5.0 seconds total with no speech: no-speech timeout fires
    await tester.pump(const Duration(milliseconds: 500));
    expect(stt.isListening, isFalse);
    expect(doneCalled, 1);
    expect(resultCalled, 0);

    stt.dispose();
  });

  testWidgets('speech detected before 5s prevents no-speech timeout from firing',
      (WidgetTester tester) async {
    final backend = FakeSpeechBackend();
    final stt = STTService(
      backend: backend,
      vibrationService: VibrationService(customHandler: (_) async {}),
    );
    await stt.initialize();

    var doneCalled = 0;
    final results = <String>[];
    await stt.startListening(
      onResult: results.add,
      onListeningDone: () => doneCalled++,
    );

    // Speech arrives at 4 seconds (before 5s no-speech timeout)
    await tester.pump(const Duration(seconds: 4));
    backend.emitResult('Send email');

    // Past 5s mark (at 6s): no-speech timeout must NOT have fired
    await tester.pump(const Duration(seconds: 2));
    expect(doneCalled, 0);
    expect(stt.isListening, isTrue);
    expect(results, isEmpty);

    // At 5s of silence after speech (t=9s): result is delivered
    await tester.pump(const Duration(seconds: 3));
    expect(doneCalled, 0);
    expect(results, ['Send email']);

    stt.dispose();
  });

  testWidgets('does not stop while speech continues across 7+ seconds',
      (WidgetTester tester) async {
    final backend = FakeSpeechBackend();
    final vibrations = <int>[];
    final stt = STTService(
      backend: backend,
      vibrationService: VibrationService(
        customHandler: (ms) async => vibrations.add(ms),
      ),
    );
    await stt.initialize();

    String? finalResult;
    await stt.startListening(onResult: (r) => finalResult = r);

    backend.emitResult('Hello');
    await tester.pump(const Duration(seconds: 3));
    expect(stt.isListening, isTrue);
    expect(finalResult, isNull);

    backend.emitResult('Hello I am still speaking');
    await tester.pump(const Duration(seconds: 3));
    expect(stt.isListening, isTrue);
    expect(finalResult, isNull);

    backend.emitResult('Hello I am still speaking now');
    await tester.pump(const Duration(seconds: 2));
    expect(stt.isListening, isTrue);
    expect(finalResult, isNull);

    // Still only 1 vibration for the entire listening session (not on partials)
    expect(vibrations, [1000]);

    // 5 seconds of continuous silence after final words triggers processing
    await tester.pump(const Duration(seconds: 3));
    expect(stt.isListening, isFalse);
    expect(finalResult, 'Hello I am still speaking now');

    stt.dispose();
  });

  testWidgets('short pause between words does not stop listening; 5s silence processes',
      (WidgetTester tester) async {
    final backend = FakeSpeechBackend();
    final stt = STTService(
      backend: backend,
      vibrationService: VibrationService(customHandler: (_) async {}),
    );
    await stt.initialize();

    final results = <String>[];
    await stt.startListening(onResult: results.add);

    backend.emitResult('Send email', isFinal: true);
    backend.emitStatus('done');

    // Short pause of 4 seconds must NOT stop listening or process incomplete speech
    await tester.pump(const Duration(seconds: 4));
    expect(results, isEmpty);
    expect(stt.isListening, isTrue);

    // Remaining 1 second completes 5 seconds of continuous silence
    await tester.pump(const Duration(seconds: 1));
    expect(results, ['Send email']);
    expect(stt.isListening, isFalse);

    stt.dispose();
  });

  testWidgets('new speech resets silence timer and preserves partial speech across bursts and transient errors',
      (WidgetTester tester) async {
    final backend = FakeSpeechBackend();
    final vibrations = <int>[];
    final stt = STTService(
      backend: backend,
      vibrationService: VibrationService(
        customHandler: (ms) async => vibrations.add(ms),
      ),
    );
    await stt.initialize();

    final results = <String>[];
    await stt.startListening(onResult: results.add);

    // Burst 1 ends with partial speech + transient Android error_client
    backend.emitResult('Send email');
    backend.emitError('error_client');
    backend.emitStatus('notListening');

    // User pauses 3.5 seconds while burst recovers
    await tester.pump(const Duration(milliseconds: 3500));
    expect(results, isEmpty);
    expect(stt.isListening, isTrue);

    // User resumes speaking; silence timer resets to a fresh 5 seconds
    backend.emitResult('to Priya', isFinal: true);
    backend.emitStatus('done');

    // 4 seconds after second phrase -> still waiting
    await tester.pump(const Duration(seconds: 4));
    expect(results, isEmpty);
    expect(stt.isListening, isTrue);

    // 1 more second -> 5s continuous silence -> delivers combined speech once
    await tester.pump(const Duration(seconds: 1));
    expect(results, ['Send email to Priya']);
    expect(stt.isListening, isFalse);
    // Burst recovery never re-triggers vibration
    expect(vibrations, [1000]);

    stt.dispose();
  });

  testWidgets('prevents duplicate STT sessions and duplicate callbacks',
      (WidgetTester tester) async {
    final backend = FakeSpeechBackend();
    final vibrations = <int>[];
    final stt = STTService(
      backend: backend,
      vibrationService: VibrationService(
        customHandler: (ms) async => vibrations.add(ms),
      ),
    );
    await stt.initialize();

    final firstResults = <String>[];
    final secondResults = <String>[];

    await stt.startListening(onResult: firstResults.add);
    backend.emitResult('old session');

    // Starting a new session must cancel the previous session cleanly
    await stt.startListening(onResult: secondResults.add);
    backend.emitResult('new session', isFinal: true);
    backend.emitStatus('done');
    backend.emitStatus('notListening');

    await tester.pump(const Duration(seconds: 5));
    expect(firstResults, isEmpty);
    expect(secondResults, ['new session']);
    // Never more than one concurrent native listening burst
    expect(backend.maxConcurrentListens, 1);
    // 2 logical startListening calls -> 2 vibrations
    expect(vibrations, [1000, 1000]);

    stt.dispose();
  });
}
