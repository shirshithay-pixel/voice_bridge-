// ignore_for_file: dangling_library_doc_comments
/// Integration tests for the end-to-end VoiceAssistant email workflow
import 'package:flutter_test/flutter_test.dart';
import 'package:voice_first_assistant/core/stt_service.dart';
import 'package:voice_first_assistant/core/tts_service.dart';
import 'package:voice_first_assistant/features/contacts/contact_service.dart';
import 'package:voice_first_assistant/features/email/gmail_intent_service.dart';
import 'package:voice_first_assistant/features/voice_assistant/conversation_state_machine.dart';
import 'package:voice_first_assistant/features/voice_assistant/voice_assistant.dart';

class FakeTTSService implements TTSService {
  final List<String> spokenMessages = [];
  final List<String> eventLog = [];
  Duration simulatedSpeakDelay = Duration.zero;
  bool _initialized = false;
  bool _speaking = false;
  double _rate = 0.38;

  @override
  bool get initialized => _initialized;

  @override
  bool get isSpeaking => _speaking;

  @override
  double get speechRate => _rate;

  @override
  Future<void> setSpeechRate(double rate) async {
    _rate = rate;
  }

  @override
  Future<void> initialize() async {
    _initialized = true;
  }

  @override
  Future<void> speak(String message, {bool slow = false}) async {
    spokenMessages.add(message);
  }

  @override
  Future<void> speakAndWait(String message, {bool slow = false}) async {
    _speaking = true;
    eventLog.add('tts_start:$message');
    if (simulatedSpeakDelay > Duration.zero) {
      await Future.delayed(simulatedSpeakDelay);
    }
    spokenMessages.add(message);
    _speaking = false;
    eventLog.add('tts_end:$message');
  }

  @override
  Future<void> speakSegmentsAndWait(
    List<String> segments, {
    Duration? pauseBetween,
    bool slow = false,
  }) async {
    for (final segment in segments) {
      if (segment.trim().isNotEmpty) {
        await speakAndWait(segment, slow: slow);
      }
    }
  }

  @override
  Future<void> stop() async {
    _speaking = false;
  }

  @override
  void dispose() {
    _initialized = false;
    _speaking = false;
  }
}

class FakeSTTService implements STTService {
  bool _initialized = false;
  bool _listening = false;
  String _lastError = '';
  STTErrorType _lastErrorType = STTErrorType.none;
  String? _localeId = 'en_IN';
  int startCount = 0;
  final List<String>? sharedEventLog;

  void Function(String)? _onResult;
  VoidCallback? _onError;
  VoidCallback? _onListeningDone;

  FakeSTTService({this.sharedEventLog});

  @override
  bool get initialized => _initialized;

  @override
  int get activeSessionId => startCount;

  @override
  bool get hasDetectedSpeech => false;

  @override
  bool get isListening => _listening;

  @override
  String get currentWords => '';

  @override
  String get listenedText => '';

  @override
  String get lastError => _lastError;

  @override
  STTErrorType get lastErrorType => _lastErrorType;

  @override
  bool get isLastErrorSilence => _lastErrorType == STTErrorType.silence;

  @override
  String? get selectedLocaleId => _localeId;

  @override
  void setLocale(String? localeId) {
    _localeId = localeId;
  }

  @override
  void setErrorCallback(VoidCallback callback) {
    _onError = callback;
  }

  @override
  void setResultCallback(void Function(String) callback) {
    _onResult = callback;
  }

  @override
  Future<void> initialize() async {
    _initialized = true;
  }

  @override
  Future<void> startListening({
    Duration? timeout,
    Duration? pauseFor,
    String voiceStateName = 'unknown',
    void Function(String)? onResult,
    VoidCallback? onError,
    VoidCallback? onListeningDone,
  }) async {
    startCount++;
    _listening = true;
    sharedEventLog?.add('stt_start:$startCount');
    _onResult = onResult;
    _onError = onError;
    _onListeningDone = onListeningDone;
  }

  @override
  Future<void> stopListening({String reason = 'manual_stop'}) async {
    _listening = false;
    _onResult = null;
    _onError = null;
    _onListeningDone = null;
  }

  void simulateSpeech(String text) {
    _listening = false;
    final cb = _onResult;
    _onResult = null;
    cb?.call(text);
  }

  void simulateSilence() {
    _listening = false;
    final cb = _onListeningDone;
    _onListeningDone = null;
    cb?.call();
  }

  void simulateError(String error) {
    _listening = false;
    _lastError = error;
    _lastErrorType = STTService.classifyError(error);
    final cb = _onError;
    _onError = null;
    cb?.call();
  }

  @override
  void dispose() {
    _listening = false;
    _initialized = false;
  }
}

class FakeContactService extends ContactService {
  final List<ContactInfo> _seeded;

  FakeContactService(this._seeded);

  @override
  Future<void> initialize() async {
    seedContacts(_seeded);
  }
}

class FakeGmailIntentService extends GmailIntentService {
  GmailIntentResult resultToReturn = GmailIntentResult.success;
  String? lastRecipient;
  String? lastSubject;
  String? lastBody;
  int callCount = 0;

  @override
  Future<GmailIntentResult> composeEmail({
    required String recipient,
    required String subject,
    required String body,
  }) async {
    callCount++;
    lastRecipient = recipient;
    lastSubject = subject;
    lastBody = body;
    return resultToReturn;
  }
}

void main() {
  late FakeTTSService fakeTts;
  late FakeSTTService fakeStt;
  late FakeContactService fakeContacts;
  late FakeGmailIntentService fakeGmail;
  late VoiceAssistant assistant;

  setUp(() async {
    fakeTts = FakeTTSService();
    fakeStt = FakeSTTService(sharedEventLog: fakeTts.eventLog);
    fakeContacts = FakeContactService([
      ContactInfo(
        displayName: 'Alice Williams',
        phoneNumbers: ['111'],
        emails: ['alice@example.com'],
      ),
      ContactInfo(
        displayName: 'John Smith',
        phoneNumbers: ['222'],
        emails: ['john.smith@gmail.com'],
      ),
      ContactInfo(
        displayName: 'John Doe',
        phoneNumbers: ['333'],
        emails: ['john.doe@yahoo.com'],
      ),
      ContactInfo(
        displayName: 'Karthik Rao',
        phoneNumbers: ['555'],
        emails: ['karthik.rao@example.com'],
      ),
      ContactInfo(
        displayName: 'Bob NoEmail',
        phoneNumbers: ['444'],
        emails: [],
      ),
    ]);
    fakeGmail = FakeGmailIntentService();

    assistant = VoiceAssistant(
      tts: fakeTts,
      stt: fakeStt,
      contactService: fakeContacts,
      gmailService: fakeGmail,
    );
    await assistant.initialize();
  });

  tearDown(() {
    assistant.dispose();
  });

  test('completes full end-to-end voice email flow with contact lookup', () async {
    await assistant.startWelcomeFlow();
    expect(assistant.state, ConversationState.listeningCommand);
    expect(assistant.lastPrompt, contains('Send Email'));
    expect(fakeStt.isListening, isTrue);

    fakeStt.simulateSpeech('send email');
    await pumpEventQueue();
    expect(assistant.state, ConversationState.recipientInput);

    fakeStt.simulateSpeech('Alice');
    await pumpEventQueue();
    expect(assistant.state, ConversationState.recipientConfirmation);
    expect(assistant.context.recipientEmail, 'alice@example.com');

    fakeStt.simulateSpeech('confirm');
    await pumpEventQueue();
    expect(assistant.state, ConversationState.subjectInput);

    fakeStt.simulateSpeech('Doctor appointment tomorrow');
    await pumpEventQueue();
    expect(assistant.state, ConversationState.subjectConfirmation);
    expect(assistant.context.subject, 'Doctor appointment tomorrow');

    fakeStt.simulateSpeech('yes');
    await pumpEventQueue();
    expect(assistant.state, ConversationState.bodyInput);

    fakeStt.simulateSpeech('Hello Alice.');
    await pumpEventQueue();
    fakeStt.simulateSpeech('I will arrive at ten AM.');
    await pumpEventQueue();
    fakeStt.simulateSpeech('See you soon.');
    await pumpEventQueue();
    expect(assistant.context.messageSegments.length, 3);

    fakeStt.simulateSpeech('delete last');
    await pumpEventQueue();
    expect(assistant.context.messageSegments.length, 2);

    fakeStt.simulateSpeech('repeat last');
    await pumpEventQueue();
    expect(assistant.lastPrompt, contains('I will arrive at ten AM.'));

    fakeStt.simulateSpeech('done');
    await pumpEventQueue();
    expect(assistant.state, ConversationState.bodyReview);

    fakeStt.simulateSpeech('confirm');
    await pumpEventQueue();
    expect(assistant.state, ConversationState.finalReview);
    expect(assistant.lastPrompt, contains('Final review'));

    fakeStt.simulateSpeech('confirm');
    await pumpEventQueue();
    expect(assistant.state, ConversationState.readyToSend);

    await assistant.openEmailComposer();
    expect(assistant.state, ConversationState.completed);
    expect(fakeGmail.callCount, 1);
    expect(fakeGmail.lastRecipient, 'alice@example.com');
    expect(fakeGmail.lastSubject, 'Doctor appointment tomorrow');
    expect(fakeGmail.lastBody, 'Hello Alice. I will arrive at ten AM.');
    expect(
      fakeTts.spokenMessages.last.toLowerCase(),
      isNot(contains('email sent')),
    );
    expect(fakeTts.spokenMessages.last, contains('press Send inside your email app'));
  });

  test('disambiguates multiple matching contacts', () async {
    await assistant.startWelcomeFlow();
    fakeStt.simulateSpeech('send email');
    await pumpEventQueue();

    fakeStt.simulateSpeech('John');
    await pumpEventQueue();
    expect(assistant.state, ConversationState.recipientInput);
    expect(assistant.pendingContactMatches.length, 2);
    expect(assistant.lastPrompt, contains('2 matching contacts'));

    fakeStt.simulateSpeech('two');
    await pumpEventQueue();
    expect(assistant.state, ConversationState.recipientConfirmation);
    expect(assistant.context.recipientName, 'John Doe');
    expect(assistant.context.recipientEmail, 'john.doe@yahoo.com');
  });

  test('supports spelling mode with delete, restart, and confirmation', () async {
    await assistant.startWelcomeFlow();
    fakeStt.simulateSpeech('send email');
    await pumpEventQueue();

    fakeStt.simulateSpeech('spell email');
    await pumpEventQueue();
    expect(assistant.state, ConversationState.emailSpelling);

    fakeStt.simulateSpeech('r');
    await pumpEventQueue();
    fakeStt.simulateSpeech('x');
    await pumpEventQueue();
    fakeStt.simulateSpeech('delete');
    await pumpEventQueue();
    fakeStt.simulateSpeech('a as in alpha');
    await pumpEventQueue();
    fakeStt.simulateSpeech('j at gmail dot com');
    await pumpEventQueue();
    // Wait: partial was RA, then chunk 'j at gmail dot com' appends J@GMAIL.COM
    expect(assistant.state, ConversationState.recipientConfirmation);
    expect(assistant.context.recipientEmail, 'raj@gmail.com');
  });

  test('handles missing email app without claiming email was sent', () async {
    fakeGmail.resultToReturn = GmailIntentResult.noAppAvailable;

    await assistant.startWelcomeFlow();
    fakeStt.simulateSpeech('send email');
    await pumpEventQueue();
    fakeStt.simulateSpeech('Alice');
    await pumpEventQueue();
    fakeStt.simulateSpeech('confirm');
    await pumpEventQueue();
    fakeStt.simulateSpeech('Subject line');
    await pumpEventQueue();
    fakeStt.simulateSpeech('confirm');
    await pumpEventQueue();
    fakeStt.simulateSpeech('Body text');
    await pumpEventQueue();
    fakeStt.simulateSpeech('done');
    await pumpEventQueue();
    fakeStt.simulateSpeech('confirm');
    await pumpEventQueue();
    fakeStt.simulateSpeech('confirm');
    await pumpEventQueue();

    await assistant.openEmailComposer();
    expect(assistant.state, ConversationState.readyToSend);
    expect(fakeTts.spokenMessages.last, contains('No email application was found'));
  });

  test('supports cancel at any point and returns to listeningCommand', () async {
    await assistant.startWelcomeFlow();
    fakeStt.simulateSpeech('send email');
    await pumpEventQueue();
    fakeStt.simulateSpeech('Alice');
    await pumpEventQueue();
    expect(assistant.state, ConversationState.recipientConfirmation);

    fakeStt.simulateSpeech('cancel');
    await pumpEventQueue();
    expect(assistant.state, ConversationState.listeningCommand);
    expect(assistant.context.recipientEmail, '');
    expect(fakeStt.isListening, isTrue);
  });

  test('recovers from silence and non-silence STT errors', () async {
    await assistant.startWelcomeFlow();
    final initialStarts = fakeStt.startCount;

    fakeStt.simulateSilence();
    await pumpEventQueue();
    expect(fakeStt.startCount, initialStarts + 1);
    expect(fakeTts.spokenMessages.last, contains('did not hear anything'));

    fakeStt.simulateError('error_network');
    await pumpEventQueue();
    expect(fakeStt.startCount, initialStarts + 2);
    expect(fakeTts.spokenMessages.last, contains('Network error'));
  });

  test('does not start STT when microphone permission is denied', () async {
    final deniedTts = FakeTTSService();
    final deniedStt = FakeSTTService();
    final deniedAssistant = VoiceAssistant(
      tts: deniedTts,
      stt: deniedStt,
      contactService: fakeContacts,
      gmailService: fakeGmail,
    );
    await deniedAssistant.initialize(
      microphoneGranted: false,
      contactsGranted: false,
    );
    await deniedAssistant.startWelcomeFlow();

    expect(deniedAssistant.microphoneDenied, isTrue);
    expect(deniedStt.startCount, 0);
    expect(deniedTts.spokenMessages.last, contains('Microphone permission'));
    deniedAssistant.dispose();
  });

  test('TTS completes fully before STT resumes listening', () async {
    fakeTts.simulatedSpeakDelay = const Duration(milliseconds: 25);
    await assistant.startWelcomeFlow();

    final events = fakeTts.eventLog;
    final sttIndex = events.indexWhere((e) => e.startsWith('stt_start:'));
    final lastTtsEnd = events.lastIndexWhere((e) => e.startsWith('tts_end:'));
    expect(sttIndex, greaterThan(lastTtsEnd));
  });

  test('contact names can be spelled character-by-character and searched', () async {
    await assistant.startWelcomeFlow();
    fakeStt.simulateSpeech('send email');
    await pumpEventQueue();

    fakeStt.simulateSpeech('spell name');
    await pumpEventQueue();
    expect(assistant.state, ConversationState.contactNameSpelling);

    fakeStt.simulateSpeech('k');
    await pumpEventQueue();
    fakeStt.simulateSpeech('alpha');
    await pumpEventQueue();
    fakeStt.simulateSpeech('r t h i k');
    await pumpEventQueue();
    fakeStt.simulateSpeech('search');
    await pumpEventQueue();

    expect(assistant.state, ConversationState.recipientConfirmation);
    expect(assistant.context.recipientName, 'Karthik Rao');
    expect(assistant.context.recipientEmail, 'karthik.rao@example.com');
  });

  test('recipient spelling can be repeated and corrected', () async {
    await assistant.startWelcomeFlow();
    fakeStt.simulateSpeech('send email');
    await pumpEventQueue();
    fakeStt.simulateSpeech('r a j at gmail dot com');
    await pumpEventQueue();

    expect(assistant.state, ConversationState.recipientConfirmation);
    expect(assistant.context.recipientEmail, 'raj@gmail.com');

    final countBeforeRepeat = fakeTts.spokenMessages.length;
    fakeStt.simulateSpeech('repeat spelling');
    await pumpEventQueue();
    expect(assistant.state, ConversationState.recipientConfirmation);
    expect(fakeTts.spokenMessages.length, greaterThan(countBeforeRepeat));
    expect(
      fakeTts.spokenMessages.sublist(countBeforeRepeat).join(' '),
      contains('R, A, J'),
    );

    fakeStt.simulateSpeech('correct');
    await pumpEventQueue();
    expect(assistant.state, ConversationState.recipientInput);
    expect(assistant.context.recipientEmail, '');
  });

  test('recognition error allows retry without losing confirmed recipient and subject', () async {
    await assistant.startWelcomeFlow();
    fakeStt.simulateSpeech('send email');
    await pumpEventQueue();
    fakeStt.simulateSpeech('Alice');
    await pumpEventQueue();
    fakeStt.simulateSpeech('confirm');
    await pumpEventQueue();
    fakeStt.simulateSpeech('Important Subject');
    await pumpEventQueue();
    fakeStt.simulateSpeech('confirm');
    await pumpEventQueue();
    expect(assistant.state, ConversationState.bodyInput);

    // Network error occurs while dictating body
    fakeStt.simulateError('error_network');
    await pumpEventQueue();

    expect(assistant.state, ConversationState.bodyInput);
    expect(assistant.context.recipientEmail, 'alice@example.com');
    expect(assistant.context.subject, 'Important Subject');
    expect(assistant.context.isRecipientConfirmed, isTrue);
    expect(assistant.context.isSubjectConfirmed, isTrue);
    expect(fakeStt.isListening, isTrue);
    expect(fakeTts.spokenMessages.last, contains('Network error'));

    // User retries and completes the body
    fakeStt.simulateSpeech('Please read this.');
    await pumpEventQueue();
    expect(assistant.context.messageBody, 'Please read this.');
  });
}
