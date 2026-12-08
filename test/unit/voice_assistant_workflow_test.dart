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
  bool _initialized = false;

  @override
  bool get initialized => _initialized;

  @override
  bool get isSpeaking => false;

  @override
  Future<void> initialize() async {
    _initialized = true;
  }

  @override
  Future<void> speak(String message) async {
    spokenMessages.add(message);
  }

  @override
  Future<void> speakAndWait(String message) async {
    spokenMessages.add(message);
  }

  @override
  Future<void> stop() async {}

  @override
  void dispose() {
    _initialized = false;
  }
}

class FakeSTTService extends STTService {
  bool _initialized = false;
  bool _listening = false;
  String _lastError = '';
  int startCount = 0;

  void Function(String)? _onResult;
  VoidCallback? _onError;
  VoidCallback? _onListeningDone;

  @override
  bool get initialized => _initialized;

  @override
  bool get isListening => _listening;

  @override
  String get lastError => _lastError;

  @override
  bool get isLastErrorSilence =>
      _lastError.contains('no_match') || _lastError.contains('speech_timeout');

  @override
  Future<void> initialize() async {
    _initialized = true;
  }

  @override
  Future<void> startListening({
    Duration timeout = const Duration(seconds: 10),
    Duration pauseFor = const Duration(seconds: 2),
    void Function(String)? onResult,
    VoidCallback? onError,
    VoidCallback? onListeningDone,
  }) async {
    startCount++;
    _listening = true;
    _onResult = onResult;
    _onError = onError;
    _onListeningDone = onListeningDone;
  }

  @override
  Future<void> stopListening() async {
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
    fakeStt = FakeSTTService();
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
    expect(fakeTts.spokenMessages.last, contains('Send Email'));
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
    expect(fakeTts.spokenMessages.last, contains('I will arrive at ten AM.'));

    fakeStt.simulateSpeech('done');
    await pumpEventQueue();
    expect(assistant.state, ConversationState.bodyReview);

    fakeStt.simulateSpeech('confirm');
    await pumpEventQueue();
    expect(assistant.state, ConversationState.finalReview);
    expect(fakeTts.spokenMessages.last, contains('Final review'));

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
    expect(fakeTts.spokenMessages.last, contains('2 matching contacts'));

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
    expect(fakeTts.spokenMessages.last, contains('could not hear that clearly'));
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
}
