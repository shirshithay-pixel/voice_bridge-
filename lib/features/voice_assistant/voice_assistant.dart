/// Voice Assistant Orchestrator
/// Coordinates TTS, STT, and conversation state
import '../../core/tts_service.dart';
import '../../core/stt_service.dart';
import '../email/email_spelling_engine.dart';
import '../contacts/contact_service.dart';
import 'conversation_state_machine.dart';

/// Voice Assistant Orchestrator
/// Coordinates all voice-first operations
class VoiceAssistant {
  late TTSService _tts;
  late STTService _stt;
  late ContactService _contactService;
  late EmailSpellingEngine _emailSpellingEngine;
  late ConversationStateMachine _stateMachine;

  bool _isInitialized = false;
  bool _isProcessing = false;
  bool _isListening = false;

  VoiceAssistant();

  /// Initialize all services
  Future<void> initialize() async {
    try {
      _tts = TTSService();
      await _tts.initialize();

      _stt = STTService();
      await _stt.initialize();

      _contactService = ContactService();
      await _contactService.initialize();

      _emailSpellingEngine = EmailSpellingEngine();

      _stateMachine = ConversationStateMachine(_emailSpellingEngine);

      _isInitialized = true;
    } catch (e) {
      _isInitialized = false;
    }
  }

  /// Start the welcome flow after 5 seconds
  Future<void> startWelcomeFlow() async {
    if (!_isInitialized || _isProcessing) return;

    _isProcessing = true;

    try {
      await _tts.speakAndWait(
        'Welcome. I am your voice assistant. '
        'You can say Send Email or Help. I am listening.',
      );
      await _startListening();
    } catch (e) {
      await _handleRecovery('Sorry, there was an error starting the welcome flow.');
    } finally {
      _isProcessing = false;
    }
  }

  Future<void> _startListening() async {
    if (!_isInitialized || _isListening || _isProcessing) return;

    _isListening = true;
    _stateMachine.transitionTo(ConversationState.listeningCommand);

    await _stt.startListening(
      timeout: const Duration(seconds: 10),
      onResult: _handleSpeechResult,
      onError: _handleSTTError,
    );
  }

  void _handleSpeechResult(String result) async {
    if (!_isListening || _isProcessing) return;

    final normalized = _normalizeInput(result);

    if (_isCancelCommand(normalized)) {
      await _handleCancel();
    } else if (_isHelpCommand(normalized)) {
      await _handleHelp();
    } else if (_isSendEmailCommand(normalized)) {
      await _handleSendEmail();
    } else if (_isRepeatCommand(normalized)) {
      await _askToRepeat();
    } else {
      await _tts.speakAndWait('I did not understand that. Say "send email" or "help".');
    }

    await _startListening();
  }

  void _handleSTTError() async {
    if (!_isInitialized) return;

    await _tts.speak('Sorry, I could not hear that clearly. Please try again.');

    if (_isListening && !_isProcessing) {
      await _startListening();
    }
  }

  Future<void> _handleSendEmail() async {
    if (_isProcessing) return;

    _isProcessing = true;
    _isListening = false;
    await _stt.stopListening();

    try {
      _stateMachine.transitionTo(ConversationState.recipientInput);

      await _tts.speakAndWait(
        'Who should receive the email? '
        'You can say their name, or spell their email address.',
      );

      await _startRecipientInput();
    } catch (e) {
      await _handleRecovery('There was an error. I am listening again.');
    } finally {
      _isProcessing = false;
      await _startListening();
    }
  }

  Future<void> _startRecipientInput() async {
    await _stt.startListening(
      timeout: const Duration(seconds: 15),
      onResult: (result) => _handleRecipientResult(result),
      onError: _handleSTTError,
    );
  }

  void _handleRecipientResult(String result) async {
    if (_isProcessing) return;

    final normalized = _normalizeInput(result);

    final contact = await _contactService.findContactByName(normalized);

    if (contact != null) {
      if (contact.emails.isNotEmpty) {
        _stateMachine.updateRecipient(
          contact.displayName,
          contact.emails.first,
        );

        _tts.speak(
          'I found ${contact.displayName}. '
          'His/her email address is ${contact.emails.first}. '
          'Is this correct?',
        );
        _stateMachine.transitionTo(ConversationState.recipientConfirmation);
      } else {
        _tts.speak(
          'I found ${contact.displayName} but they have no email address. '
          'Please say another name or spell an email address.',
        );
        _stateMachine.transitionTo(ConversationState.recipientInput);
      }
    } else {
      _handlePotentialEmailInput(normalized);
    }
  }

  void _handlePotentialEmailInput(String input) {
    final email = _emailSpellingEngine.processSpokenChunk(input);

    if (email.contains('@')) {
      _stateMachine.updateRecipient('', email);

      _tts.speak(
        'The email address is $email. '
        'Say confirm or correct.',
      );
      _stateMachine.transitionTo(ConversationState.recipientConfirmation);
    } else if (input.contains('confirm')) {
      final currentEmail = _emailSpellingEngine.getPartialAddress();
      if (currentEmail.isNotEmpty && currentEmail.contains('@')) {
        _stateMachine.updateRecipient('', currentEmail);
        _tts.speak(
          'I will use $currentEmail. Is this correct?',
        );
        _stateMachine.transitionTo(ConversationState.recipientConfirmation);
      } else {
        _tts.speak('No email address entered yet. Please spell an email address.');
        _stateMachine.transitionTo(ConversationState.recipientInput);
      }
    } else if (input.contains('correct') || input.contains('change')) {
      _emailSpellingEngine.restart();
      _tts.speak('Email address cleared. Please spell the recipient email.');
      _stateMachine.transitionTo(ConversationState.recipientInput);
    } else if (input.contains('delete') || input.contains('back')) {
      _emailSpellingEngine.deleteLastCharacter();
      final current = _emailSpellingEngine.getPartialAddress();
      _tts.speak('Deleted last character. Current entry: $current');
      _stateMachine.transitionTo(ConversationState.recipientInput);
    } else {
      _tts.speak(
        'Current email: ${_emailSpellingEngine.getPartialAddress()}. '
        'Continue spelling or say confirm.',
      );
      _stateMachine.transitionTo(ConversationState.recipientInput);
    }
  }

  Future<void> _handleHelp() async {
    await _tts.speakAndWait(
      'You can say: send email, help, cancel, or repeat. '
      'After saying send email, you will spell the recipient email address, '
      'then the subject, then the message body.',
    );
  }

  Future<void> _handleCancel() async {
    _emailSpellingEngine.reset();
    _stateMachine.resetContext();
    _stateMachine.transitionTo(ConversationState.cancelled);

    await _tts.speakAndWait('Cancelled. I am listening again.');
  }

  Future<void> _askToRepeat() async {
    await _tts.speakAndWait('I am still here. You can say "send email" or "help".');
  }

  bool _isCancelCommand(String input) {
    final lower = input.toLowerCase();
    return lower.contains('cancel') ||
           lower.contains('stop') ||
           lower.contains('never mind');
  }

  bool _isHelpCommand(String input) {
    final lower = input.toLowerCase();
    return lower.contains('help') ||
           lower.contains('what can') ||
           lower.contains('options');
  }

  bool _isSendEmailCommand(String input) {
    final lower = input.toLowerCase();
    return lower.contains('send email') ||
           lower.contains('email') ||
           lower.contains('compose');
  }

  bool _isRepeatCommand(String input) {
    final lower = input.toLowerCase();
    return lower.contains('repeat') ||
           lower.contains('again') ||
           lower.contains('once more');
  }

  String _normalizeInput(String input) {
    return input.toLowerCase().trim();
  }

  Future<void> _handleRecovery(String message) async {
    await _tts.speakAndWait(message);
    await _startListening();
  }

  bool get isInitialized => _isInitialized;

  void dispose() {
    if (!_isInitialized) return;
    _isListening = false;
    _isProcessing = false;
    _stt.dispose();
    _tts.dispose();
    _contactService.dispose();
    _emailSpellingEngine.reset();
    _stateMachine.dispose();
  }
}
