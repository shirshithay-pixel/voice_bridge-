/// Voice Assistant Orchestrator.
/// Central coordinator for TTS, STT, contacts, spelling engines, state machine,
/// and email composer launch.
library;

import 'package:flutter/foundation.dart';

import '../../core/stt_service.dart';
import '../../core/tts_service.dart';
import '../../core/vibration_service.dart';
import '../../core/voice_config.dart';
import '../contacts/contact_service.dart';
import '../email/email_spelling_engine.dart';
import '../email/gmail_intent_service.dart';
import 'conversation_state_machine.dart';
import 'conversation_types.dart';

/// Voice Assistant Orchestrator.
/// Central authority for microphone ownership and voice-first email composition.
class VoiceAssistant extends ChangeNotifier {
  final VoiceConfig _config;
  late final TTSService _tts;
  late final STTService _stt;
  late final ContactService _contactService;
  late final EmailSpellingEngine _emailSpellingEngine;
  late final ContactNameSpellingEngine _nameSpellingEngine;
  late final ConversationStateMachine _stateMachine;
  late final GmailIntentService _gmailService;

  bool _isInitialized = false;
  bool _isDisposed = false;
  bool _isProcessing = false;
  bool _isListening = false;
  bool _isSpeaking = false;
  bool _microphoneDenied = false;
  bool _isPausedForTap = false;

  List<String> _lastPromptSegments = const [];
  bool _lastPromptSlow = false;
  String _lastPrompt = '';
  String _lastHeardText = '';
  String _statusMessage = 'Initializing voice assistant...';
  List<ContactInfo> _pendingContactMatches = const [];
  int _consecutiveSilenceCount = 0;
  int _consecutiveErrorCount = 0;

  static const int _maxSilentRetries = 5;
  static const int _maxErrorRetries = 4;

  VoiceAssistant({
    VoiceConfig config = const VoiceConfig(),
    TTSService? tts,
    STTService? stt,
    VibrationService? vibrationService,
    ContactService? contactService,
    EmailSpellingEngine? emailSpellingEngine,
    ContactNameSpellingEngine? nameSpellingEngine,
    GmailIntentService? gmailService,
  }) : _config = config {
    _tts = tts ?? TTSService(config: _config);
    _stt = stt ??
        STTService(
          config: _config,
          vibrationService: vibrationService,
        );
    _contactService = contactService ?? ContactService();
    _emailSpellingEngine = emailSpellingEngine ?? EmailSpellingEngine();
    _nameSpellingEngine = nameSpellingEngine ?? ContactNameSpellingEngine();
    _stateMachine = ConversationStateMachine(
      _emailSpellingEngine,
      onStateChanged: _logVoiceStateChanged,
    );
    _gmailService = gmailService ?? GmailIntentService();
  }

  void _logVoiceStateChanged(ConversationState from, ConversationState to) {
    final isSensitive = to == ConversationState.emailSpelling ||
        to == ConversationState.recipientConfirmation ||
        from == ConversationState.emailSpelling;
    final partial = _stt.currentWords;
    final partialDesc = partial.isEmpty
        ? '<empty>'
        : (!kDebugMode || isSensitive || partial.contains('@')
            ? '<redacted len=${partial.length}>'
            : '"$partial"');
    debugPrint(
      '[VOICE_STATE_CHANGED] ts=${DateTime.now().toIso8601String()} '
      'sessionId=${_stt.activeSessionId} voiceState=${to.name} '
      'speechDetected=${_stt.hasDetectedSpeech} partial=$partialDesc '
      'reason=transition_${from.name}_to_${to.name}',
    );
  }

  /// Current voice configuration
  VoiceConfig get config => _config;

  /// Current conversation state
  ConversationState get state => _stateMachine.state;

  /// Current email composition context
  VoiceAssistantContext get context => _stateMachine.context;

  /// Whether initialization succeeded
  bool get isInitialized => _isInitialized;

  /// Whether the microphone listening session is genuinely active right now
  bool get isListening => _isListening && _stt.isListening && !_isSpeaking;

  /// Whether the automatic voice listening workflow is active (not paused/idle)
  bool get isAutoListeningActive =>
      _isInitialized &&
      !_microphoneDenied &&
      !_isPausedForTap &&
      state != ConversationState.initializing &&
      state != ConversationState.completed &&
      state != ConversationState.openingGmail &&
      state != ConversationState.error;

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

  /// Current spelled contact name (during contactNameSpelling)
  String get currentSpelledContactName => _nameSpellingEngine.getSpelledName();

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
    _isPausedForTap = false;
    _consecutiveSilenceCount = 0;
    _consecutiveErrorCount = 0;

    try {
      _stateMachine.transitionTo(ConversationState.welcome);
      _notify();

      await _speakPromptSegments([
        'Welcome. I am your voice assistant.',
        'You can say Send Email, or Help.',
        'I am listening.',
      ]);

      if (_isDisposed) return;
      _stateMachine.transitionTo(ConversationState.idle);
      _stateMachine.transitionTo(ConversationState.listeningCommand);
      _statusMessage = 'Listening for command...';
      _notify();
    } catch (e) {
      await _recoverAtCurrentStep(
        'There was an error starting the assistant. Please try again.',
      );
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

    _isPausedForTap = false;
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
          await _speakPromptSegments([
            'Email composer opened with your recipient, subject, and message.',
            'Please press Send inside your email app to send the email.',
          ]);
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
    _nameSpellingEngine.restart();
    _stateMachine.resetContext();
    _pendingContactMatches = const [];
    await startWelcomeFlow();
  }

  /// Entry hook for routing a recognized utterance in the current state
  Future<void> processRecognizedText(String rawInput) async {
    await _onSpeechResult(rawInput);
  }

  Future<void> _listenForCurrentState() async {
    if (!_isInitialized ||
        _isDisposed ||
        _isProcessing ||
        _isListening ||
        _isSpeaking) {
      return;
    }
    if (_microphoneDenied) return;
    if (state == ConversationState.completed ||
        state == ConversationState.openingGmail ||
        state == ConversationState.initializing) {
      return;
    }

    _isListening = true;
    _notify();

    // Ensure at least 5 seconds initial wait before any speech is detected.
    final initialWait = (state == ConversationState.bodyInput ||
            state == ConversationState.emailSpelling ||
            state == ConversationState.contactNameSpelling ||
            state == ConversationState.recipientInput)
        ? const Duration(seconds: 8)
        : _config.initialNoSpeechTimeout;

    await _stt.startListening(
      timeout: initialWait,
      voiceStateName: state.name,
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

    if (!_isDisposed && _isListening && !_stt.isListening) {
      _isListening = false;
    }
    _notify();
  }

  Future<void> _stopListeningQuietly() async {
    _isListening = false;
    await _stt.stopListening();
    _notify();
  }

  Future<void> _speakPrompt(String message, {bool slow = false}) async {
    await _speakPromptSegments([message], slow: slow);
  }

  Future<void> _speakPromptSegments(
    List<String> segments, {
    bool slow = false,
  }) async {
    if (_isDisposed) return;
    final cleanSegments =
        segments.map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
    if (cleanSegments.isEmpty) return;

    await _stopListeningQuietly();
    _lastPromptSegments = cleanSegments;
    _lastPromptSlow = slow;
    _lastPrompt = cleanSegments.join(' ');
    _isSpeaking = true;
    _statusMessage = _lastPrompt;
    _notify();

    await _tts.speakSegmentsAndWait(cleanSegments, slow: slow);

    _isSpeaking = false;
    _notify();
  }

  Future<void> _onSpeechResult(String rawResult) async {
    if (_isDisposed || _isProcessing) return;

    _isListening = false;
    _isProcessing = true;
    _isPausedForTap = false;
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
      if (_isCancelCommand(normalized)) {
        await _performCancel();
      } else if (_isHelpCommand(normalized)) {
        await _handleHelpForCurrentState();
      } else if (_isGlobalRepeatPromptCommand(normalized) &&
          state != ConversationState.bodyInput &&
          state != ConversationState.emailSpelling &&
          state != ConversationState.contactNameSpelling &&
          state != ConversationState.recipientConfirmation) {
        await _repeatLastPrompt();
      } else {
        shouldResumeListening =
            await _routeByState(rawText: trimmed, normalized: normalized);
      }
    } catch (e) {
      await _recoverAtCurrentStep(
        'There was an error processing your request. Please try again.',
      );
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
      case ConversationState.contactNameSpelling:
        return _handleContactNameSpellingState(normalized);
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
      _nameSpellingEngine.restart();
      _stateMachine.resetContext();
      _pendingContactMatches = const [];
      _stateMachine.transitionTo(ConversationState.recipientInput);
      _notify();

      await _speakPromptSegments([
        'Who should receive the email?',
        'Please say the contact name, or spell the contact name, or spell the email address.',
      ]);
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
          'Okay. Please say the contact name, spell the contact name, or spell the email address.',
        );
        return true;
      }
    }

    if (_isEnterNameSpellingCommand(normalized)) {
      _pendingContactMatches = const [];
      _nameSpellingEngine.restart();
      _stateMachine.transitionTo(ConversationState.contactNameSpelling);
      _notify();

      await _speakPromptSegments([
        'Contact name spelling mode.',
        'Say letters or NATO words for the contact name, say space between words, delete to undo, or say search when finished.',
      ]);
      return true;
    }

    if (_isEnterSpellingModeCommand(normalized)) {
      _pendingContactMatches = const [];
      _emailSpellingEngine.restart();
      _stateMachine.transitionTo(ConversationState.emailSpelling);
      _notify();

      await _speakPromptSegments([
        'Email spelling mode.',
        'Say letters, NATO words, numbers, at, dot, underscore, or hyphen. Say confirm when finished.',
      ]);
      return true;
    }

    // Detect direct letter-by-letter contact name spelling in recipientInput
    if (ContactNameSpellingEngine.looksLikeSpelledName(normalized)) {
      _nameSpellingEngine.restart();
      final spelledName = _nameSpellingEngine.processSpokenChunk(normalized).trim();
      if (spelledName.isNotEmpty) {
        final spelledMatches =
            await _contactService.findBestMatchingContacts(spelledName);
        if (spelledMatches.length == 1) {
          _pendingContactMatches = const [];
          return _selectMatchedContact(spelledMatches.first);
        }
        if (spelledMatches.length > 1) {
          return _presentMultipleContacts(spelledMatches);
        }
        _stateMachine.transitionTo(ConversationState.contactNameSpelling);
        _notify();
        await _speakPromptSegments([
          'I spelled: ${_nameSpellingEngine.readBackSpelledName()}.',
          'No contact matched yet. Continue spelling, say delete, restart, or say spell email.',
        ], slow: true);
        return true;
      }
    }

    // Contact lookup with pronunciation & fuzzy fallback
    final matches = await _contactService.findBestMatchingContacts(normalized);

    if (matches.length == 1) {
      _pendingContactMatches = const [];
      return _selectMatchedContact(matches.first);
    }

    if (matches.length > 1) {
      return _presentMultipleContacts(matches);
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

        await _speakRecipientConfirmationPrompt(
          email: formatted,
        );
        return true;
      } else if (partial.isNotEmpty) {
        _stateMachine.transitionTo(ConversationState.emailSpelling);
        _notify();

        await _speakPromptSegments([
          'Current email: ${_emailSpellingEngine.formatAddressCharactersSlowly(partial)}.',
          'Continue spelling, say delete, or say confirm.',
        ], slow: true);
        return true;
      }
    }

    await _speakPromptSegments([
      'I could not find a contact named $rawText.',
      'Please say another contact name, say spell name, or say spell email.',
    ]);
    return true;
  }

  Future<bool> _presentMultipleContacts(List<ContactInfo> matches) async {
    _pendingContactMatches = matches.take(5).toList();
    final segments = <String>[
      'I found ${matches.length} matching contacts.',
    ];
    for (int i = 0; i < _pendingContactMatches.length; i++) {
      final c = _pendingContactMatches[i];
      final emailDesc = c.hasEmail
          ? _emailSpellingEngine.formatAddressCharactersSlowly(c.firstEmail)
          : 'no email address';
      segments.add('Option ${i + 1}: ${c.displayName}. Email: $emailDesc.');
    }
    segments.add(
      'Say the option number or full name, or say spell name, or spell email.',
    );
    _notify();
    await _speakPromptSegments(segments, slow: true);
    return true;
  }

  Future<bool> _selectMatchedContact(ContactInfo contact) async {
    if (!contact.hasEmail || !_contactService.hasValidEmail(contact)) {
      await _speakPromptSegments([
        'I found ${contact.displayName}, but they do not have a valid email address.',
        'Please say another name, say spell name, or say spell email.',
      ], slow: true);
      return true;
    }

    final email = contact.firstEmail.trim();
    _stateMachine.updateRecipient(contact.displayName, email);
    _stateMachine.transitionTo(ConversationState.recipientConfirmation);
    _notify();

    await _speakRecipientConfirmationPrompt(
      contactName: contact.displayName,
      email: email,
    );
    return true;
  }

  Future<void> _speakRecipientConfirmationPrompt({
    String? contactName,
    required String email,
  }) async {
    final segments = _emailSpellingEngine.formatSlowReadbackSegments(
      email,
      contactName: contactName,
    );
    segments.add(
      'Say confirm to continue, repeat spelling to hear it again, correct to change, or start over.',
    );
    await _speakPromptSegments(segments, slow: true);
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

  Future<bool> _handleContactNameSpellingState(String normalized) async {
    if (normalized == 'search' ||
        normalized == 'find' ||
        _isDoneOrConfirmCommand(normalized)) {
      final spelledName = _nameSpellingEngine.getSpelledName();
      if (spelledName.isEmpty) {
        await _speakPrompt(
          'No letters entered yet. Please spell the contact name, or say spell email.',
        );
        return true;
      }

      final matches =
          await _contactService.findBestMatchingContacts(spelledName);
      if (matches.length == 1) {
        _pendingContactMatches = const [];
        return _selectMatchedContact(matches.first);
      }
      if (matches.length > 1) {
        _stateMachine.transitionTo(ConversationState.recipientInput);
        return _presentMultipleContacts(matches);
      }

      await _speakPromptSegments([
        'No contact found for ${_nameSpellingEngine.readBackSpelledName()}.',
        'Say delete or restart to try spelling again, say search name, or say spell email.',
      ], slow: true);
      return true;
    }

    if (_isEnterSpellingModeCommand(normalized)) {
      _emailSpellingEngine.restart();
      _stateMachine.transitionTo(ConversationState.emailSpelling);
      _notify();
      await _speakPrompt(
        'Switched to email spelling mode. Start spelling the email address.',
      );
      return true;
    }

    if (normalized == 'restart' ||
        normalized == 'start over' ||
        normalized == 'clear') {
      _nameSpellingEngine.restart();
      _notify();
      await _speakPrompt('Contact name cleared. Start spelling the name.');
      return true;
    }

    if (normalized == 'delete' ||
        normalized == 'remove' ||
        normalized == 'backspace' ||
        normalized == 'delete last') {
      _nameSpellingEngine.deleteLastCharacter();
      final current = _nameSpellingEngine.getSpelledName();
      _notify();
      if (current.isEmpty) {
        await _speakPrompt('Deleted. Name is empty. Start spelling the contact name.');
      } else {
        await _speakPromptSegments([
          'Deleted.',
          'Spelled name so far: ${_nameSpellingEngine.readBackSpelledName()}.',
          'Continue spelling, or say search.',
        ], slow: true);
      }
      return true;
    }

    if (normalized == 'repeat' || normalized == 'read back') {
      await _speakPromptSegments([
        'Spelled name: ${_nameSpellingEngine.readBackSpelledName()}.',
        'Continue spelling, say delete, or say search.',
      ], slow: true);
      return true;
    }

    final previous = _nameSpellingEngine.getSpelledName();
    final updated = _nameSpellingEngine.processSpokenChunk(normalized);
    _notify();

    if (updated == previous) {
      await _speakPrompt(
        'I did not catch that letter. Say a letter, NATO word, space, delete, or search.',
      );
      return true;
    }

    await _speakPromptSegments([
      'Spelled: ${_nameSpellingEngine.readBackSpelledName()}.',
      'Continue spelling, or say search.',
    ], slow: true);
    return true;
  }

  Future<bool> _handleEmailSpellingState(String normalized) async {
    if (_isDoneOrConfirmCommand(normalized)) {
      final formatted = _emailSpellingEngine.getFormattedEmail();
      if (_emailSpellingEngine.validateEmail(formatted)) {
        _stateMachine.updateRecipient('', formatted);
        _stateMachine.transitionTo(ConversationState.recipientConfirmation);
        _notify();
        await _speakRecipientConfirmationPrompt(email: formatted);
        return true;
      }

      final partial = _emailSpellingEngine.getPartialAddress();
      if (partial.isEmpty) {
        await _speakPrompt(
          'No email address entered yet. Please spell the email address.',
        );
      } else {
        await _speakPromptSegments([
          'The email ${_emailSpellingEngine.formatAddressCharactersSlowly(partial)} is incomplete.',
          'Please continue spelling, say delete, or say restart.',
        ], slow: true);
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
        await _speakPromptSegments([
          'Deleted last character.',
          'Current email: ${_emailSpellingEngine.formatAddressCharactersSlowly(current)}.',
          'Continue spelling or say confirm.',
        ], slow: true);
      }
      return true;
    }

    if (normalized == 'repeat' || normalized == 'read back') {
      await _speakPromptSegments(
        _emailSpellingEngine.formatSlowReadbackSegments(
          _emailSpellingEngine.getPartialAddress(),
        ),
        slow: true,
      );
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
      await _speakRecipientConfirmationPrompt(email: formatted);
      return true;
    }

    await _speakPromptSegments([
      'Current email: ${_emailSpellingEngine.formatAddressCharactersSlowly(updated)}.',
      'Continue spelling or say confirm.',
    ], slow: true);
    return true;
  }

  Future<bool> _handleRecipientConfirmationState(String normalized) async {
    if (normalized == 'repeat' ||
        normalized.contains('repeat spelling') ||
        normalized.contains('hear again') ||
        normalized.contains('spell again') ||
        normalized == 'read back') {
      final ctx = _stateMachine.context;
      await _speakRecipientConfirmationPrompt(
        contactName: ctx.recipientName.isEmpty ? null : ctx.recipientName,
        email: ctx.recipientEmail,
      );
      return true;
    }

    if (_isAffirmativeConfirmation(normalized)) {
      _stateMachine.confirmRecipient();
      _stateMachine.transitionTo(ConversationState.subjectInput);
      _notify();
      await _speakPromptSegments([
        'Recipient confirmed.',
        'What is the subject of the email?',
      ]);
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
        await _speakPromptSegments([
          'Deleted last character.',
          'Current email: ${_emailSpellingEngine.formatAddressCharactersSlowly(partial)}.',
          'Continue spelling or say confirm.',
        ], slow: true);
      }
      return true;
    }

    if (_isCorrectionOrNegative(normalized) ||
        normalized == 'start over' ||
        normalized == 'restart') {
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
      _nameSpellingEngine.restart();
      _stateMachine.updateRecipient('', '');
      _stateMachine.transitionTo(ConversationState.recipientInput);
      _notify();
      await _speakPromptSegments([
        'Okay, let us choose the recipient again.',
        'Please say the contact name, spell the contact name, or spell the email address.',
      ]);
      return true;
    }

    final ctx = _stateMachine.context;
    await _speakRecipientConfirmationPrompt(
      contactName: ctx.recipientName.isEmpty ? null : ctx.recipientName,
      email: ctx.recipientEmail,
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

    await _speakPromptSegments([
      'The subject is:',
      subject,
      'Say confirm to continue, or say correct to change it.',
    ]);
    return true;
  }

  Future<bool> _handleSubjectConfirmationState(String normalized) async {
    if (_isAffirmativeConfirmation(normalized)) {
      _stateMachine.confirmSubject();
      _stateMachine.transitionTo(ConversationState.bodyInput);
      _notify();
      await _speakPromptSegments([
        'Subject confirmed.',
        'Please dictate your message body. You can speak in multiple segments. Say done when finished.',
      ]);
      return true;
    }

    if (_isCorrectionOrNegative(normalized)) {
      _stateMachine.updateSubject('');
      _stateMachine.transitionTo(ConversationState.subjectInput);
      _notify();
      await _speakPrompt('Okay. What should the subject be?');
      return true;
    }

    await _speakPromptSegments([
      'The subject is:',
      _stateMachine.context.subject,
      'Say confirm to keep it, or say correct to change it.',
    ]);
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
      await _speakPromptSegments([
        'Your complete message is:',
        _stateMachine.context.messageBody,
        'Say confirm to continue to final review, add more to keep dictating, delete last to remove the last part, or restart body to start over.',
      ]);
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
        await _speakPromptSegments([
          'Your last segment was:',
          segments.last,
          'Continue dictating, or say done.',
        ]);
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
        await _speakPromptSegments([
          'Deleted the last segment.',
          'Last remaining segment is: ${_stateMachine.context.messageSegments.last}.',
          'Continue dictating, or say done.',
        ]);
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
        await _speakPromptSegments([
          'Current message:',
          _stateMachine.context.messageBody,
          'Continue dictating, or say done.',
        ]);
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
      await _speakPromptSegments(_buildFinalReviewSegments(), slow: true);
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
        await _speakPromptSegments([
          'Deleted last segment.',
          'Updated message: ${_stateMachine.context.messageBody}.',
          'Say confirm, add more, or restart body.',
        ]);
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

    await _speakPromptSegments([
      'Your message is:',
      _stateMachine.context.messageBody,
      'Say confirm, add more, delete last, or restart body.',
    ]);
    return true;
  }

  Future<bool> _handleFinalReviewState(String normalized) async {
    if (_isAffirmativeConfirmation(normalized) ||
        normalized == 'send' ||
        normalized == 'send email' ||
        normalized == 'ready') {
      _stateMachine.transitionTo(ConversationState.readyToSend);
      _notify();
      await _speakPromptSegments([
        'Your email is ready.',
        'Tap the large Send Email button on the screen, or say open email app to launch your email composer.',
      ]);
      return true;
    }

    if (normalized.contains('recipient') || normalized.contains('to')) {
      _emailSpellingEngine.restart();
      _nameSpellingEngine.restart();
      _pendingContactMatches = const [];
      _stateMachine.transitionTo(ConversationState.recipientInput);
      _notify();
      await _speakPromptSegments([
        'Who should receive the email?',
        'Please say the contact name, spell the contact name, or spell the email address.',
      ]);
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

    await _speakPromptSegments(_buildFinalReviewSegments(), slow: true);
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
      await _speakPromptSegments(_buildFinalReviewSegments(), slow: true);
      return true;
    }

    if (normalized.contains('recipient')) {
      _emailSpellingEngine.restart();
      _nameSpellingEngine.restart();
      _stateMachine.transitionTo(ConversationState.recipientInput);
      _notify();
      await _speakPrompt(
        'Please say the contact name, spell the contact name, or spell the email address.',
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
      await _speakPrompt('Please dictate the new message body.');
      return true;
    }

    await _speakPrompt(
      'Tap the large Send Email button on the screen, or say open email app.',
    );
    return true;
  }

  List<String> _buildFinalReviewSegments() {
    final ctx = _stateMachine.context;
    final segments = <String>['Final review.'];
    if (ctx.recipientName.isNotEmpty) {
      segments.add('To: ${ctx.recipientName}.');
    }
    segments.add(
      'Email: ${_emailSpellingEngine.formatAddressCharactersSlowly(ctx.recipientEmail)}.',
    );
    segments.add('Subject: ${ctx.subject}.');
    segments.add('Message: ${ctx.messageBody}.');
    segments.add(
      'Say confirm to open the Send screen, or say change recipient, change subject, or change body.',
    );
    return segments;
  }

  Future<void> _handleHelpForCurrentState() async {
    switch (state) {
      case ConversationState.recipientInput:
        await _speakPrompt(
          'Say the name of a contact, say spell name to spell their name, '
          'or say spell email to spell an address. You can also say repeat or cancel.',
        );
        break;
      case ConversationState.contactNameSpelling:
        await _speakPrompt(
          'Spell the contact name using letters or NATO words, say space between words, '
          'delete to undo, restart to clear, or search when finished.',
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
        await _speakPrompt(
          'Say confirm to accept, repeat spelling to hear it again, correct to change, or cancel.',
        );
        break;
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
    _nameSpellingEngine.restart();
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
    if (_lastPromptSegments.isNotEmpty) {
      await _speakPromptSegments(
        _lastPromptSegments,
        slow: _lastPromptSlow,
      );
    } else if (_lastPrompt.isNotEmpty) {
      await _speakPrompt(_lastPrompt, slow: _lastPromptSlow);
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
      _isPausedForTap = true;
      _statusMessage =
          'Paused due to silence. Your progress is saved. Tap Listen to continue.';
      _notify();
      await _speakPrompt(
        'I did not hear anything. Your progress is saved. '
        'Tap the button on the screen when you are ready to speak.',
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

    final errorType = _stt.lastErrorType;

    if (errorType == STTErrorType.silence) {
      await _onSilenceTimeout();
      return;
    }

    if (errorType == STTErrorType.permission) {
      _microphoneDenied = true;
      _statusMessage = 'Microphone permission is required.';
      _notify();
      await _speakPrompt(
        'Microphone permission is required to listen. '
        'Your draft is saved. Please grant microphone permission on the screen.',
      );
      return;
    }

    _consecutiveErrorCount++;
    if (_consecutiveErrorCount > _maxErrorRetries) {
      _isPausedForTap = true;
      await _recoverAtCurrentStep(
        'Speech recognition is having trouble. Your progress is saved. '
        'Tap Listen on the screen to try again.',
      );
      return;
    }

    // Preserve current step and all confirmed context; explain problem and retry.
    switch (errorType) {
      case STTErrorType.network:
        await _speakPrompt(
          'Network error during speech recognition. '
          'Please check your connection and try again.',
        );
        break;
      case STTErrorType.audio:
        await _speakPrompt(
          'Microphone audio error. Please check your microphone and try again.',
        );
        break;
      case STTErrorType.language:
        _stt.setLocale(null);
        await _speakPrompt(
          'The selected speech language was unavailable. '
          'Switching to default language. Please try again.',
        );
        break;
      case STTErrorType.busy:
      case STTErrorType.client:
      case STTErrorType.unavailable:
      case STTErrorType.unknown:
      case STTErrorType.none:
      case STTErrorType.silence:
      case STTErrorType.permission:
        await _speakPrompt(
          'Sorry, speech recognition had a problem. Please try again.',
        );
        break;
    }

    if (!_isDisposed) {
      await _listenForCurrentState();
    }
  }

  /// Explains a recovery message without wiping confirmed recipient, subject, or body.
  Future<void> _recoverAtCurrentStep(String message) async {
    await _stopListeningQuietly();
    _statusMessage = message;
    _notify();
    await _speakPrompt(message);
  }

  bool _looksLikeSpokenOrDirectEmail(String normalized) {
    return normalized.contains('@') ||
        normalized.contains(' at ') ||
        normalized.contains(' dot ') ||
        _emailSpellingEngine.validateEmail(normalized);
  }

  bool _isEnterNameSpellingCommand(String normalized) {
    return normalized == 'spell name' ||
        normalized == 'spell contact' ||
        normalized == 'spell contact name' ||
        normalized == 'spell their name' ||
        normalized.contains('spell the name');
  }

  bool _isEnterSpellingModeCommand(String normalized) {
    return normalized == 'spell' ||
        normalized.contains('spell email') ||
        normalized.contains('spell address') ||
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
      _nameSpellingEngine.restart();
      _stateMachine.dispose();
      _gmailService.dispose();
    }
    super.dispose();
  }
}
