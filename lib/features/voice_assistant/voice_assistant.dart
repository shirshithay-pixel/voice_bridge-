/// Voice Assistant Orchestrator.
/// Coordinates TTS, STT, contacts, email spelling, state machine, and email composer.
library;

import 'package:flutter/foundation.dart';

import '../../core/stt_service.dart';
import '../../core/tts_service.dart';
import '../contacts/contact_service.dart';
import '../email/email_spelling_engine.dart';
import '../email/gmail_intent_service.dart';
import 'conversation_state_machine.dart';
import 'conversation_types.dart';

/// Voice Assistant Orchestrator.
/// Coordinates all voice-first email composition operations.
class VoiceAssistant extends ChangeNotifier {
  late final TTSService _tts;
  late final STTService _stt;
  late final ContactService _contactService;
  late final EmailSpellingEngine _emailSpellingEngine;
  late final ConversationStateMachine _stateMachine;
  late final GmailIntentService _gmailService;

  bool _isInitialized = false;
  bool _isDisposed = false;
  bool _isProcessing = false;
  bool _isListening = false;
  bool _isSpeaking = false;
  bool _microphoneDenied = false;

  String _lastPrompt = '';
  String _lastHeardText = '';
  String _statusMessage = 'Initializing voice assistant...';
  List<ContactInfo> _pendingContactMatches = const [];
  int _consecutiveSilenceCount = 0;
  int _consecutiveErrorCount = 0;

  static const int _maxSilentRetries = 3;
  static const int _maxErrorRetries = 3;

  VoiceAssistant({
    TTSService? tts,
    STTService? stt,
    ContactService? contactService,
    EmailSpellingEngine? emailSpellingEngine,
    GmailIntentService? gmailService,
  }) {
    _tts = tts ?? TTSService();
    _stt = stt ?? STTService();
    _contactService = contactService ?? ContactService();
    _emailSpellingEngine = emailSpellingEngine ?? EmailSpellingEngine();
    _stateMachine = ConversationStateMachine(_emailSpellingEngine);
    _gmailService = gmailService ?? GmailIntentService();
  }

  /// Current conversation state
  ConversationState get state => _stateMachine.state;

  /// Current email composition context
  VoiceAssistantContext get context => _stateMachine.context;

  /// Whether initialization succeeded
  bool get isInitialized => _isInitialized;

  /// Whether STT is currently listening
  bool get isListening => _isListening;

  /// Whether TTS is currently speaking
  bool get isSpeaking => _isSpeaking;

  /// Whether microphone permission was denied
  bool get microphoneDenied => _microphoneDenied;

  /// Most recent assistant prompt
  String get lastPrompt => _lastPrompt;

  /// Most recent user utterance
  String get lastHeardText => _lastHeardText;

  /// Human-readable status for accessible UI
  String get statusMessage => _statusMessage;

  /// Pending ambiguous contact matches (if any)
  List<ContactInfo> get pendingContactMatches =>
      List.unmodifiable(_pendingContactMatches);

  /// Initialize all underlying services
  Future<void> initialize({
    bool microphoneGranted = true,
    bool contactsGranted = true,
  }) async {
    try {
      await _tts.initialize();
      _microphoneDenied = !microphoneGranted;

      if (microphoneGranted) {
        await _stt.initialize();
      }
      if (contactsGranted) {
        await _contactService.initialize();
      }

      _isInitialized = true;
      _statusMessage = microphoneGranted
          ? 'Ready. Starting soon...'
          : 'Microphone permission is required.';
      _notify();
    } catch (e) {
      _isInitialized = false;
      _stateMachine.enterError();
      _statusMessage = 'Failed to initialize voice services.';
      _notify();
    }
  }

  /// Update permission state after user grants or denies permissions
  Future<void> handlePermissionUpdate({
    required bool microphoneGranted,
    required bool contactsGranted,
  }) async {
    _microphoneDenied = !microphoneGranted;
    if (microphoneGranted && !_stt.initialized) {
      await _stt.initialize();
    }
    if (contactsGranted && !_contactService.isInitialized) {
      await _contactService.initialize();
    }
    _notify();
  }

  /// Start the welcome flow (called after startup delay)
  Future<void> startWelcomeFlow() async {
    if (!_isInitialized || _isDisposed || _isProcessing) return;

    if (_microphoneDenied) {
      _statusMessage = 'Microphone permission denied.';
      _notify();
      await _speakPrompt(
        'Microphone permission is required to use voice commands. '
        'Please tap Grant Microphone Permission on the screen.',
      );
      return;
    }

    _isProcessing = true;
    _consecutiveSilenceCount = 0;
    _consecutiveErrorCount = 0;

    try {
      _stateMachine.transitionTo(ConversationState.welcome);
      _notify();

      await _speakPrompt(
        'Welcome. I am your voice assistant. '
        'You can say Send Email or Help. I am listening.',
      );

      if (_isDisposed) return;
      _stateMachine.transitionTo(ConversationState.idle);
      _stateMachine.transitionTo(ConversationState.listeningCommand);
      _statusMessage = 'Listening for command...';
      _notify();
    } catch (e) {
      await _enterErrorRecovery('Sorry, there was an error starting the assistant.');
      return;
    } finally {
      _isProcessing = false;
    }

    await _listenForCurrentState();
  }

  /// Manually trigger or resume listening (e.g. from accessible screen tap)
  Future<void> resumeListening() async {
    if (!_isInitialized || _isDisposed || _isProcessing) return;
    if (_microphoneDenied) {
      await _speakPrompt(
        'Microphone permission is denied. Please grant microphone permission first.',
      );
      return;
    }

    if (state == ConversationState.initializing ||
        state == ConversationState.welcome ||
        state == ConversationState.idle ||
        state == ConversationState.cancelled ||
        state == ConversationState.completed ||
        state == ConversationState.error) {
      if (state == ConversationState.initializing) {
        _stateMachine.transitionTo(ConversationState.welcome);
      }
      if (state == ConversationState.welcome) {
        _stateMachine.transitionTo(ConversationState.idle);
      }
      _stateMachine.transitionTo(ConversationState.listeningCommand);
    }

    _consecutiveSilenceCount = 0;
    _consecutiveErrorCount = 0;
    _statusMessage = 'Listening...';
    _notify();
    await _listenForCurrentState();
  }

  /// Launch the prefilled email composer (from UI button or voice command)
  Future<void> openEmailComposer() async {
    if (!_isInitialized || _isDisposed || _isProcessing) return;
    if (state != ConversationState.readyToSend &&
        state != ConversationState.finalReview) {
      return;
    }

    final ctx = _stateMachine.context;
    if (!ctx.isComplete) {
      await _speakPrompt(
        'Email details are incomplete. Please finish composing first.',
      );
      return;
    }

    _isProcessing = true;
    await _stopListeningQuietly();

    try {
      if (state == ConversationState.finalReview) {
        _stateMachine.transitionTo(ConversationState.readyToSend);
      }
      _stateMachine.transitionTo(ConversationState.openingGmail);
      _statusMessage = 'Opening email composer...';
      _notify();

      final result = await _gmailService.composeEmail(
        recipient: ctx.recipientEmail,
        subject: ctx.subject,
        body: ctx.messageBody,
      );

      if (_isDisposed) return;

      switch (result) {
        case GmailIntentResult.success:
          _stateMachine.transitionTo(ConversationState.completed);
          _statusMessage =
              'Email composer opened. Press Send inside your email app.';
          _notify();
          await _speakPrompt(
            'Email composer opened with your recipient, subject, and message. '
            'Please press Send inside your email app to send the email.',
          );
          break;
        case GmailIntentResult.noAppAvailable:
          _stateMachine.transitionTo(ConversationState.readyToSend);
          _statusMessage = 'No email app found on device.';
          _notify();
          await _speakPrompt(
            'No email application was found on this device. '
            'Please install Gmail or another email app and try again.',
          );
          break;
        case GmailIntentResult.failed:
          _stateMachine.transitionTo(ConversationState.readyToSend);
          _statusMessage = 'Could not open email composer.';
          _notify();
          await _speakPrompt(
            'Could not open the email composer. '
            'You can tap Send Email again, or say cancel.',
          );
          break;
      }
    } finally {
      _isProcessing = false;
      _notify();
    }

    if (state == ConversationState.readyToSend && !_isDisposed) {
      await _listenForCurrentState();
    }
  }

  /// Cancel the current composition (from UI button or voice command)
  Future<void> cancelComposition() async {
    if (!_isInitialized || _isDisposed) return;
    _isProcessing = true;
    await _stopListeningQuietly();

    try {
      await _performCancel();
    } finally {
      _isProcessing = false;
    }

    await _listenForCurrentState();
  }

  /// Start composing a fresh email after completion
  Future<void> startNewEmail() async {
    if (!_isInitialized || _isDisposed || _isProcessing) return;
    await _stopListeningQuietly();
    _emailSpellingEngine.reset();
    _stateMachine.resetContext();
    _pendingContactMatches = const [];
    await startWelcomeFlow();
  }

  /// Test/entry hook for routing a recognized utterance in the current state
  Future<void> processRecognizedText(String rawInput) async {
    await _onSpeechResult(rawInput);
  }

  Future<void> _listenForCurrentState() async {
    if (!_isInitialized || _isDisposed || _isProcessing || _isListening) return;
    if (_microphoneDenied) return;
    if (state == ConversationState.completed ||
        state == ConversationState.openingGmail ||
        state == ConversationState.initializing) {
      return;
    }

    _isListening = true;
    _notify();

    final timeout = (state == ConversationState.bodyInput ||
            state == ConversationState.emailSpelling ||
            state == ConversationState.recipientInput)
        ? const Duration(seconds: 15)
        : const Duration(seconds: 10);

    await _stt.startListening(
      timeout: timeout,
      onResult: (result) {
        _onSpeechResult(result);
      },
      onError: () {
        _onSTTError();
      },
      onListeningDone: () {
        _onSilenceTimeout();
      },
    );
  }

  Future<void> _stopListeningQuietly() async {
    _isListening = false;
    await _stt.stopListening();
    _notify();
  }

  Future<void> _speakPrompt(String message) async {
    if (_isDisposed) return;
    await _stopListeningQuietly();
    _lastPrompt = message;
    _isSpeaking = true;
    _statusMessage = message;
    _notify();
    await _tts.speakAndWait(message);
    _isSpeaking = false;
    _notify();
  }

  Future<void> _onSpeechResult(String rawResult) async {
    if (_isDisposed || _isProcessing) return;

    _isListening = false;
    _isProcessing = true;
    _consecutiveSilenceCount = 0;
    _consecutiveErrorCount = 0;

    final trimmed = rawResult.trim();
    _lastHeardText = trimmed;
    _notify();

    if (trimmed.isEmpty) {
      _isProcessing = false;
      await _onSilenceTimeout();
      return;
    }

    final normalized = _normalizeInput(trimmed);
    var shouldResumeListening = true;

    try {
      // Global commands available in every active state
      if (_isCancelCommand(normalized)) {
        await _performCancel();
      } else if (_isHelpCommand(normalized)) {
        await _handleHelpForCurrentState();
      } else if (_isGlobalRepeatPromptCommand(normalized) &&
          state != ConversationState.bodyInput &&
          state != ConversationState.emailSpelling) {
        await _repeatLastPrompt();
      } else {
        shouldResumeListening =
            await _routeByState(rawText: trimmed, normalized: normalized);
      }
    } catch (e) {
      await _enterErrorRecovery('There was an error. Please try again.');
      shouldResumeListening = false;
    } finally {
      _isProcessing = false;
      _notify();
    }

    if (shouldResumeListening && !_isDisposed) {
      await _listenForCurrentState();
    }
  }

  Future<bool> _routeByState({
    required String rawText,
    required String normalized,
  }) async {
    switch (state) {
      case ConversationState.idle:
      case ConversationState.listeningCommand:
        return _handleCommandState(normalized);
      case ConversationState.recipientInput:
        return _handleRecipientInputState(rawText, normalized);
      case ConversationState.emailSpelling:
        return _handleEmailSpellingState(normalized);
      case ConversationState.recipientConfirmation:
        return _handleRecipientConfirmationState(normalized);
      case ConversationState.subjectInput:
        return _handleSubjectInputState(rawText);
      case ConversationState.subjectConfirmation:
        return _handleSubjectConfirmationState(normalized);
      case ConversationState.bodyInput:
        return _handleBodyInputState(rawText, normalized);
      case ConversationState.bodyReview:
        return _handleBodyReviewState(normalized);
      case ConversationState.finalReview:
        return _handleFinalReviewState(normalized);
      case ConversationState.readyToSend:
        return _handleReadyToSendState(normalized);
      case ConversationState.initializing:
      case ConversationState.welcome:
      case ConversationState.openingGmail:
      case ConversationState.completed:
      case ConversationState.error:
      case ConversationState.cancelled:
        return false;
    }
  }

  Future<bool> _handleCommandState(String normalized) async {
    if (_isSendEmailCommand(normalized)) {
      _emailSpellingEngine.reset();
      _stateMachine.resetContext();
      _pendingContactMatches = const [];
      _stateMachine.transitionTo(ConversationState.recipientInput);
      _notify();

      await _speakPrompt(
        'Who should receive the email? '
        'You can say a contact name, or say spell email to spell an address.',
      );
      return true;
    }

    await _speakPrompt(
      'I did not understand that. Say Send Email to start, or say Help.',
    );
    return true;
  }

  Future<bool> _handleRecipientInputState(
    String rawText,
    String normalized,
  ) async {
    // Handle selection if we previously presented multiple matching contacts
    if (_pendingContactMatches.isNotEmpty) {
      final selected = _resolvePendingContactSelection(normalized);
      if (selected != null) {
        _pendingContactMatches = const [];
        return _selectMatchedContact(selected);
      }
      if (normalized.contains('none') ||
          normalized.contains('neither') ||
          normalized.contains('someone else') ||
          normalized.contains('different')) {
        _pendingContactMatches = const [];
        await _speakPrompt(
          'Okay. Please say another contact name, or say spell email.',
        );
        return true;
      }
    }

    // Explicit request to enter spelling mode
    if (_isEnterSpellingModeCommand(normalized)) {
      _pendingContactMatches = const [];
      _emailSpellingEngine.restart();
      _stateMachine.transitionTo(ConversationState.emailSpelling);
      _notify();

      await _speakPrompt(
        'Spelling mode. Say letters, NATO words, numbers, at, dot, underscore, or hyphen. '
        'Say confirm when finished.',
      );
      return true;
    }

    // Contact lookup (supports multiple matches for disambiguation)
    final matches = await _contactService.findMatchingContacts(normalized);

    if (matches.length == 1) {
      _pendingContactMatches = const [];
      return _selectMatchedContact(matches.first);
    }

    if (matches.length > 1) {
      _pendingContactMatches = matches.take(5).toList();
      final options = <String>[];
      for (int i = 0; i < _pendingContactMatches.length; i++) {
        final c = _pendingContactMatches[i];
        final emailDesc = c.hasEmail
            ? _formatEmailForSpeech(c.firstEmail)
            : 'no email address';
        options.add('${i + 1}, ${c.displayName}, $emailDesc');
      }
      _notify();
      await _speakPrompt(
        'I found ${matches.length} matching contacts: ${options.join('; ')}. '
        'Say the number or full name, or say spell email.',
      );
      return true;
    }

    // Check if the user directly dictated or spelled an email address
    if (_looksLikeSpokenOrDirectEmail(normalized)) {
      _emailSpellingEngine.restart();
      final partial = _emailSpellingEngine.processSpokenChunk(normalized);
      final formatted = _emailSpellingEngine.getFormattedEmail();

      if (_emailSpellingEngine.validateEmail(formatted)) {
        _stateMachine.updateRecipient('', formatted);
        _stateMachine.transitionTo(ConversationState.emailSpelling);
        _stateMachine.transitionTo(ConversationState.recipientConfirmation);
        _notify();

        await _speakPrompt(_emailSpellingEngine.readBackAddress());
        return true;
      } else if (partial.isNotEmpty) {
        _stateMachine.transitionTo(ConversationState.emailSpelling);
        _notify();

        await _speakPrompt(
          'Current email: ${_formatEmailForSpeech(partial)}. '
          'Continue spelling, say delete, or say confirm.',
        );
        return true;
      }
    }

    await _speakPrompt(
      'I could not find a contact named $rawText. '
      'Please say another contact name, or say spell email.',
    );
    return true;
  }

  Future<bool> _selectMatchedContact(ContactInfo contact) async {
    if (!contact.hasEmail || !_contactService.hasValidEmail(contact)) {
      await _speakPrompt(
        'I found ${contact.displayName}, but they do not have a valid email address. '
        'Please say another name, or say spell email.',
      );
      return true;
    }

    final email = contact.firstEmail.trim();
    _stateMachine.updateRecipient(contact.displayName, email);
    _stateMachine.transitionTo(ConversationState.recipientConfirmation);
    _notify();

    await _speakPrompt(
      'I found ${contact.displayName}. '
      '${_emailSpellingEngine.readBackGivenAddress(email)}',
    );
    return true;
  }

  ContactInfo? _resolvePendingContactSelection(String normalized) {
    final indexMap = {
      '1': 0, 'one': 0, 'first': 0, 'number one': 0, 'option one': 0,
      '2': 1, 'two': 1, 'second': 1, 'number two': 1, 'option two': 1,
      '3': 2, 'three': 2, 'third': 2, 'number three': 2, 'option three': 2,
      '4': 3, 'four': 3, 'fourth': 3, 'number four': 3, 'option four': 3,
      '5': 4, 'five': 4, 'fifth': 4, 'number five': 4, 'option five': 4,
    };

    for (final entry in indexMap.entries) {
      if (normalized == entry.key || normalized.endsWith(' ${entry.key}')) {
        if (entry.value < _pendingContactMatches.length) {
          return _pendingContactMatches[entry.value];
        }
      }
    }

    for (final contact in _pendingContactMatches) {
      if (contact.displayName.toLowerCase() == normalized) {
        return contact;
      }
    }

    return null;
  }

  Future<bool> _handleEmailSpellingState(String normalized) async {
    if (_isDoneOrConfirmCommand(normalized)) {
      final formatted = _emailSpellingEngine.getFormattedEmail();
      if (_emailSpellingEngine.validateEmail(formatted)) {
        _stateMachine.updateRecipient('', formatted);
        _stateMachine.transitionTo(ConversationState.recipientConfirmation);
        _notify();
        await _speakPrompt(_emailSpellingEngine.readBackAddress());
        return true;
      }

      final partial = _emailSpellingEngine.getPartialAddress();
      if (partial.isEmpty) {
        await _speakPrompt(
          'No email address entered yet. Please spell the email address.',
        );
      } else {
        await _speakPrompt(
          'The email ${_formatEmailForSpeech(partial)} is incomplete. '
          'Please continue spelling, say delete, or say restart.',
        );
      }
      return true;
    }

    if (normalized == 'restart' ||
        normalized == 'start over' ||
        normalized == 'clear') {
      _emailSpellingEngine.restart();
      _notify();
      await _speakPrompt('Email cleared. Please spell the recipient email address.');
      return true;
    }

    if (normalized == 'delete' ||
        normalized == 'remove' ||
        normalized == 'backspace' ||
        normalized == 'delete last') {
      _emailSpellingEngine.deleteLastCharacter();
      final current = _emailSpellingEngine.getPartialAddress();
      _notify();
      if (current.isEmpty) {
        await _speakPrompt('Deleted. Email is now empty. Start spelling.');
      } else {
        await _speakPrompt(
          'Deleted last character. Current email: ${_formatEmailForSpeech(current)}. '
          'Continue spelling or say confirm.',
        );
      }
      return true;
    }

    if (normalized == 'repeat' || normalized == 'read back') {
      await _speakPrompt(_emailSpellingEngine.readBackAddress());
      return true;
    }

    final previous = _emailSpellingEngine.getPartialAddress();
    final updated = _emailSpellingEngine.processSpokenChunk(normalized);
    _notify();

    if (updated == previous) {
      await _speakPrompt(
        'I did not recognize that character. '
        'Say a letter, NATO word, number, at, dot, underscore, hyphen, delete, or confirm.',
      );
      return true;
    }

    final isMultiTokenOrDirect =
        normalized.contains(' ') || normalized.contains('@');
    final formatted = _emailSpellingEngine.getFormattedEmail();
    if (isMultiTokenOrDirect && _emailSpellingEngine.validateEmail(formatted)) {
      _stateMachine.updateRecipient('', formatted);
      _stateMachine.transitionTo(ConversationState.recipientConfirmation);
      _notify();
      await _speakPrompt(_emailSpellingEngine.readBackAddress());
      return true;
    }

    await _speakPrompt(
      'Current email: ${_formatEmailForSpeech(updated)}. '
      'Continue spelling or say confirm.',
    );
    return true;
  }

  Future<bool> _handleRecipientConfirmationState(String normalized) async {
    if (_isAffirmativeConfirmation(normalized)) {
      _stateMachine.confirmRecipient();
      _stateMachine.transitionTo(ConversationState.subjectInput);
      _notify();
      await _speakPrompt(
        'Recipient confirmed. What is the subject of the email?',
      );
      return true;
    }

    if (normalized.contains('delete') || normalized.contains('backspace')) {
      _emailSpellingEngine.deleteLastCharacter();
      _stateMachine.transitionTo(ConversationState.emailSpelling);
      _notify();
      final partial = _emailSpellingEngine.getPartialAddress();
      if (partial.isEmpty) {
        await _speakPrompt('Cleared. Please spell the email address.');
      } else {
        await _speakPrompt(
          'Deleted last character. Current email: ${_formatEmailForSpeech(partial)}. '
          'Continue spelling or say confirm.',
        );
      }
      return true;
    }

    if (_isCorrectionOrNegative(normalized)) {
      _pendingContactMatches = const [];
      if (_stateMachine.context.recipientName.isEmpty &&
          normalized.contains('spell')) {
        _emailSpellingEngine.restart();
        _stateMachine.transitionTo(ConversationState.emailSpelling);
        _notify();
        await _speakPrompt('Okay, spell the recipient email address.');
        return true;
      }

      _emailSpellingEngine.restart();
      _stateMachine.updateRecipient('', '');
      _stateMachine.transitionTo(ConversationState.recipientInput);
      _notify();
      await _speakPrompt(
        'Okay, let us choose the recipient again. '
        'Say a contact name, or say spell email.',
      );
      return true;
    }

    await _speakPrompt(
      _emailSpellingEngine.readBackGivenAddress(
        _stateMachine.context.recipientEmail,
      ),
    );
    return true;
  }

  Future<bool> _handleSubjectInputState(String rawText) async {
    final subject = rawText.trim();
    if (subject.isEmpty) {
      await _speakPrompt('I did not catch the subject. Please say the subject.');
      return true;
    }

    _stateMachine.updateSubject(subject);
    _stateMachine.transitionTo(ConversationState.subjectConfirmation);
    _notify();

    await _speakPrompt(
      'The subject is: $subject. Say confirm to continue, or say correct to change it.',
    );
    return true;
  }

  Future<bool> _handleSubjectConfirmationState(String normalized) async {
    if (_isAffirmativeConfirmation(normalized)) {
      _stateMachine.confirmSubject();
      _stateMachine.transitionTo(ConversationState.bodyInput);
      _notify();
      await _speakPrompt(
        'Subject confirmed. Please dictate your message body. '
        'You can speak in multiple segments. Say done when finished.',
      );
      return true;
    }

    if (_isCorrectionOrNegative(normalized)) {
      _stateMachine.updateSubject('');
      _stateMachine.transitionTo(ConversationState.subjectInput);
      _notify();
      await _speakPrompt('Okay. What should the subject be?');
      return true;
    }

    await _speakPrompt(
      'The subject is: ${_stateMachine.context.subject}. '
      'Say confirm to keep it, or say correct to change it.',
    );
    return true;
  }

  Future<bool> _handleBodyInputState(
    String rawText,
    String normalized,
  ) async {
    if (_isDoneBodyCommand(normalized)) {
      if (_stateMachine.context.messageBody.isEmpty) {
        await _speakPrompt(
          'Your message body is still empty. Please dictate your message.',
        );
        return true;
      }
      _stateMachine.transitionTo(ConversationState.bodyReview);
      _notify();
      await _speakPrompt(
        'Your complete message is: ${_stateMachine.context.messageBody}. '
        'Say confirm to continue to final review, add more to keep dictating, '
        'delete last to remove the last part, or restart body to start over.',
      );
      return true;
    }

    if (normalized == 'repeat last' ||
        normalized == 'read last' ||
        normalized == 'repeat last segment' ||
        normalized == 'repeat') {
      final segments = _stateMachine.context.messageSegments;
      if (segments.isEmpty) {
        await _speakPrompt(
          'No message segments recorded yet. Please dictate your message.',
        );
      } else {
        await _speakPrompt(
          'Your last segment was: ${segments.last}. '
          'Continue dictating, or say done.',
        );
      }
      return true;
    }

    if (normalized == 'delete last' ||
        normalized == 'remove last' ||
        normalized == 'delete last segment' ||
        normalized == 'undo' ||
        normalized == 'undo last') {
      final removed = _stateMachine.removeLastBodySegment();
      _notify();
      if (removed == null) {
        await _speakPrompt(
          'There is no segment to delete. Please dictate your message.',
        );
      } else if (_stateMachine.context.messageSegments.isEmpty) {
        await _speakPrompt(
          'Deleted the last segment. The message body is now empty. '
          'Please dictate your message.',
        );
      } else {
        await _speakPrompt(
          'Deleted the last segment. '
          'Last remaining segment is: ${_stateMachine.context.messageSegments.last}. '
          'Continue dictating, or say done.',
        );
      }
      return true;
    }

    if (normalized == 'restart body' ||
        normalized == 'clear body' ||
        normalized == 'start over' ||
        normalized == 'restart') {
      _stateMachine.clearBodySegments();
      _notify();
      await _speakPrompt(
        'Message body cleared. Please dictate your message from the beginning.',
      );
      return true;
    }

    if (normalized == 'read body' || normalized == 'read message') {
      if (_stateMachine.context.messageBody.isEmpty) {
        await _speakPrompt('Your message body is empty.');
      } else {
        await _speakPrompt(
          'Current message: ${_stateMachine.context.messageBody}. '
          'Continue dictating, or say done.',
        );
      }
      return true;
    }

    _stateMachine.addBodySegment(rawText.trim());
    _notify();
    await _speakPrompt(
      'Added. Continue dictating, or say done, repeat last, or delete last.',
    );
    return true;
  }

  Future<bool> _handleBodyReviewState(String normalized) async {
    if (_isAffirmativeConfirmation(normalized)) {
      _stateMachine.confirmMessage();
      _stateMachine.transitionTo(ConversationState.finalReview);
      _notify();
      await _speakPrompt(_buildFinalReviewPrompt());
      return true;
    }

    if (normalized.contains('add') || normalized.contains('continue')) {
      _stateMachine.transitionTo(ConversationState.bodyInput);
      _notify();
      await _speakPrompt(
        'Okay, continue dictating your message. Say done when finished.',
      );
      return true;
    }

    if (normalized.contains('delete last') || normalized.contains('remove last')) {
      _stateMachine.removeLastBodySegment();
      _notify();
      if (_stateMachine.context.messageBody.isEmpty) {
        _stateMachine.transitionTo(ConversationState.bodyInput);
        _notify();
        await _speakPrompt(
          'Message body is now empty. Please dictate your message.',
        );
      } else {
        await _speakPrompt(
          'Deleted last segment. Updated message: ${_stateMachine.context.messageBody}. '
          'Say confirm, add more, or restart body.',
        );
      }
      return true;
    }

    if (_isCorrectionOrNegative(normalized) ||
        normalized.contains('restart')) {
      _stateMachine.clearBodySegments();
      _stateMachine.transitionTo(ConversationState.bodyInput);
      _notify();
      await _speakPrompt(
        'Message body cleared. Please dictate your message again.',
      );
      return true;
    }

    await _speakPrompt(
      'Your message is: ${_stateMachine.context.messageBody}. '
      'Say confirm, add more, delete last, or restart body.',
    );
    return true;
  }

  Future<bool> _handleFinalReviewState(String normalized) async {
    if (_isAffirmativeConfirmation(normalized) ||
        normalized == 'send' ||
        normalized == 'send email' ||
        normalized == 'ready') {
      _stateMachine.transitionTo(ConversationState.readyToSend);
      _notify();
      await _speakPrompt(
        'Your email is ready. Tap the large Send Email button on the screen, '
        'or say open email app to launch your email composer.',
      );
      return true;
    }

    if (normalized.contains('recipient') || normalized.contains('to')) {
      _emailSpellingEngine.restart();
      _pendingContactMatches = const [];
      _stateMachine.transitionTo(ConversationState.recipientInput);
      _notify();
      await _speakPrompt(
        'Who should receive the email? Say a contact name, or say spell email.',
      );
      return true;
    }

    if (normalized.contains('subject')) {
      _stateMachine.transitionTo(ConversationState.subjectInput);
      _notify();
      await _speakPrompt('What should the new subject be?');
      return true;
    }

    if (normalized.contains('body') || normalized.contains('message')) {
      _stateMachine.clearBodySegments();
      _stateMachine.transitionTo(ConversationState.bodyInput);
      _notify();
      await _speakPrompt(
        'Message body cleared. Please dictate the new message body.',
      );
      return true;
    }

    await _speakPrompt(_buildFinalReviewPrompt());
    return true;
  }

  Future<bool> _handleReadyToSendState(String normalized) async {
    if (normalized.contains('open') ||
        normalized.contains('gmail') ||
        normalized.contains('email app') ||
        normalized.contains('composer') ||
        normalized == 'send' ||
        normalized == 'send email' ||
        _isAffirmativeConfirmation(normalized)) {
      _isProcessing = false;
      await openEmailComposer();
      return false;
    }

    if (normalized.contains('review') || normalized.contains('back')) {
      _stateMachine.transitionTo(ConversationState.finalReview);
      _notify();
      await _speakPrompt(_buildFinalReviewPrompt());
      return true;
    }

    if (normalized.contains('recipient')) {
      _emailSpellingEngine.restart();
      _stateMachine.transitionTo(ConversationState.recipientInput);
      _notify();
      await _speakPrompt('Say a contact name, or say spell email.');
      return true;
    }

    if (normalized.contains('subject')) {
      _stateMachine.transitionTo(ConversationState.subjectInput);
      _notify();
      await _speakPrompt('What should the new subject be?');
      return true;
    }

    if (normalized.contains('body') || normalized.contains('message')) {
      _stateMachine.clearBodySegments();
      _stateMachine.transitionTo(ConversationState.bodyInput);
      _notify();
      await _speakPrompt('Please dictate the new message body.');
      return true;
    }

    await _speakPrompt(
      'Tap the large Send Email button on the screen, or say open email app.',
    );
    return true;
  }

  String _buildFinalReviewPrompt() {
    final ctx = _stateMachine.context;
    final recipientLabel = ctx.recipientName.isNotEmpty
        ? '${ctx.recipientName}, ${_formatEmailForSpeech(ctx.recipientEmail)}'
        : _formatEmailForSpeech(ctx.recipientEmail);
    return 'Final review. To: $recipientLabel. '
        'Subject: ${ctx.subject}. '
        'Message: ${ctx.messageBody}. '
        'Say confirm to open the Send screen, or say change recipient, change subject, or change body.';
  }

  Future<void> _handleHelpForCurrentState() async {
    switch (state) {
      case ConversationState.recipientInput:
        await _speakPrompt(
          'Say the name of a contact, or say spell email to spell an address. '
          'You can also say repeat or cancel.',
        );
        break;
      case ConversationState.emailSpelling:
        await _speakPrompt(
          'Spell the email using letters, NATO phonetic words like alpha, '
          'numbers, at, dot, underscore, or hyphen. '
          'Say delete to remove the last character, restart to clear, or confirm when done.',
        );
        break;
      case ConversationState.recipientConfirmation:
      case ConversationState.subjectConfirmation:
        await _speakPrompt('Say confirm to accept, correct to change, or cancel.');
        break;
      case ConversationState.subjectInput:
        await _speakPrompt('Dictate the email subject, or say cancel.');
        break;
      case ConversationState.bodyInput:
        await _speakPrompt(
          'Dictate your message in segments. Say done when finished, '
          'repeat last to hear the last segment, delete last to remove it, '
          'restart body to start over, or cancel.',
        );
        break;
      case ConversationState.bodyReview:
        await _speakPrompt(
          'Say confirm to review the complete email, add more to keep dictating, '
          'delete last to remove the last part, or restart body.',
        );
        break;
      case ConversationState.finalReview:
        await _speakPrompt(
          'Say confirm to go to the Send Email button, or say change recipient, '
          'change subject, change body, repeat, or cancel.',
        );
        break;
      case ConversationState.readyToSend:
        await _speakPrompt(
          'Tap the Send Email button on the screen, or say open email app. '
          'Say cancel to discard this draft.',
        );
        break;
      default:
        await _speakPrompt(
          'You can say send email, help, repeat, or cancel.',
        );
    }
  }

  Future<void> _performCancel() async {
    _emailSpellingEngine.reset();
    _stateMachine.resetContext();
    _pendingContactMatches = const [];
    _stateMachine.transitionTo(ConversationState.cancelled);
    _notify();

    await _speakPrompt('Cancelled. Say Send Email or Help. I am listening.');
    if (_isDisposed) return;

    _stateMachine.transitionTo(ConversationState.idle);
    _stateMachine.transitionTo(ConversationState.listeningCommand);
    _statusMessage = 'Listening for command...';
    _notify();
  }

  Future<void> _repeatLastPrompt() async {
    if (_lastPrompt.isNotEmpty) {
      await _speakPrompt(_lastPrompt);
    } else {
      await _speakPrompt('I am listening. You can say Send Email or Help.');
    }
  }

  Future<void> _onSilenceTimeout() async {
    if (_isDisposed || _isProcessing) return;
    _isListening = false;
    _consecutiveSilenceCount++;
    _notify();

    if (_consecutiveSilenceCount > _maxSilentRetries) {
      _statusMessage = 'Paused due to silence. Tap screen or Listen to continue.';
      _notify();
      await _speakPrompt(
        'I did not hear anything. Tap the screen when you are ready to speak.',
      );
      return;
    }

    if (state == ConversationState.bodyInput) {
      await _speakPrompt(
        'I am still listening. Say your next sentence, or say done when finished.',
      );
    } else {
      await _speakPrompt('I did not hear anything. Please speak now.');
    }

    if (!_isDisposed) {
      await _listenForCurrentState();
    }
  }

  Future<void> _onSTTError() async {
    if (!_isInitialized || _isDisposed || _isProcessing) return;
    _isListening = false;
    _notify();

    if (_stt.isLastErrorSilence) {
      await _onSilenceTimeout();
      return;
    }

    _consecutiveErrorCount++;
    if (_consecutiveErrorCount > _maxErrorRetries) {
      await _enterErrorRecovery(
        'Speech recognition is having trouble. Tap Listen on the screen to try again.',
      );
      return;
    }

    await _speakPrompt('Sorry, I could not hear that clearly. Please try again.');
    if (!_isDisposed) {
      await _listenForCurrentState();
    }
  }

  Future<void> _enterErrorRecovery(String message) async {
    await _stopListeningQuietly();
    _stateMachine.enterError();
    _statusMessage = message;
    _notify();
    await _speakPrompt(message);
    if (_isDisposed) return;

    _stateMachine.transitionTo(ConversationState.idle);
    _stateMachine.transitionTo(ConversationState.listeningCommand);
    _notify();
  }

  String _formatEmailForSpeech(String email) {
    if (email.isEmpty) return 'empty';
    return email
        .replaceAll('@', ' at ')
        .replaceAll('.', ' dot ')
        .replaceAll('_', ' underscore ')
        .replaceAll('-', ' hyphen ')
        .replaceAll('+', ' plus ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  bool _looksLikeSpokenOrDirectEmail(String normalized) {
    return normalized.contains('@') ||
        normalized.contains(' at ') ||
        normalized.contains(' dot ') ||
        _emailSpellingEngine.validateEmail(normalized);
  }

  bool _isEnterSpellingModeCommand(String normalized) {
    return normalized.contains('spell') ||
        normalized == 'type email' ||
        normalized == 'enter email';
  }

  bool _isCancelCommand(String normalized) {
    return normalized == 'cancel' ||
        normalized == 'cancel email' ||
        normalized == 'stop everything' ||
        normalized == 'never mind' ||
        normalized == 'abort';
  }

  bool _isHelpCommand(String normalized) {
    return normalized == 'help' ||
        normalized.contains('what can i say') ||
        normalized == 'options';
  }

  bool _isSendEmailCommand(String normalized) {
    return normalized.contains('send email') ||
        normalized.contains('compose') ||
        normalized.contains('new email') ||
        normalized.contains('write email') ||
        normalized == 'email';
  }

  bool _isGlobalRepeatPromptCommand(String normalized) {
    return normalized == 'repeat' ||
        normalized == 'say again' ||
        normalized == 'once more';
  }

  bool _isDoneOrConfirmCommand(String normalized) {
    return normalized == 'confirm' ||
        normalized == 'done' ||
        normalized == 'finished' ||
        normalized == 'complete';
  }

  bool _isDoneBodyCommand(String normalized) {
    return normalized == 'done' ||
        normalized == 'finished' ||
        normalized == 'that is all' ||
        normalized == "that's all" ||
        normalized == 'finish message' ||
        normalized == 'review email' ||
        normalized == 'complete body';
  }

  bool _isAffirmativeConfirmation(String normalized) {
    return normalized == 'confirm' ||
        normalized == 'confirmed' ||
        normalized == 'yes' ||
        normalized == 'yeah' ||
        normalized == 'yep' ||
        normalized == 'ok' ||
        normalized == 'okay' ||
        normalized == 'right' ||
        normalized == 'keep' ||
        normalized == 'looks good' ||
        normalized == 'that is correct' ||
        normalized == "that's correct" ||
        normalized == "that's right";
  }

  bool _isCorrectionOrNegative(String normalized) {
    return normalized == 'correct' ||
        normalized == 'correct it' ||
        normalized == 'no' ||
        normalized == 'nope' ||
        normalized == 'wrong' ||
        normalized == 'change' ||
        normalized == 'change it' ||
        normalized == 'edit' ||
        normalized == 'fix' ||
        normalized == 'retry';
  }

  String _normalizeInput(String input) {
    return input.toLowerCase().trim();
  }

  void _notify() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    if (_isInitialized) {
      _isListening = false;
      _isProcessing = false;
      _isSpeaking = false;
      _stt.dispose();
      _tts.dispose();
      _contactService.dispose();
      _emailSpellingEngine.reset();
      _stateMachine.dispose();
      _gmailService.dispose();
    }
    super.dispose();
  }
}
