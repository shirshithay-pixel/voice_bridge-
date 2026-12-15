// ignore_for_file: dangling_library_doc_comments
/// Conversation State Machine for managing voice-first email composition
/// Implements a state machine to handle the multi-turn conversation flow
import 'conversation_types.dart';
import '../email/email_spelling_engine.dart';

/// Conversation states for the voice assistant
enum ConversationState {
  initializing,
  welcome,
  idle,
  listeningCommand,
  recipientInput,
  contactNameSpelling,
  emailSpelling,
  recipientConfirmation,
  subjectInput,
  subjectConfirmation,
  bodyInput,
  bodyReview,
  finalReview,
  readyToSend,
  openingGmail,
  completed,
  error,
  cancelled,
}

/// Conversation State Machine implementation
class ConversationStateMachine {
  ConversationState _currentState = ConversationState.initializing;
  VoiceAssistantContext _context = const VoiceAssistantContext();
  final EmailSpellingEngine _emailSpellingEngine;
  final void Function(ConversationState from, ConversationState to)?
      onStateChanged;

  ConversationStateMachine(
    this._emailSpellingEngine, {
    this.onStateChanged,
  });

  ConversationState get state => _currentState;
  VoiceAssistantContext get context => _context;
  EmailSpellingEngine get spellingEngine => _emailSpellingEngine;

  bool transitionTo(ConversationState newState) {
    if (_isValidTransition(newState)) {
      final prev = _currentState;
      _currentState = newState;
      onStateChanged?.call(prev, newState);
      return true;
    }
    return false;
  }

  bool _isValidTransition(ConversationState newState) {
    const validTransitions = {
      ConversationState.initializing: [
        ConversationState.welcome,
        ConversationState.error,
      ],
      ConversationState.welcome: [
        ConversationState.idle,
        ConversationState.error,
        ConversationState.cancelled,
      ],
      ConversationState.idle: [
        ConversationState.listeningCommand,
        ConversationState.cancelled,
        ConversationState.error,
      ],
      ConversationState.listeningCommand: [
        ConversationState.recipientInput,
        ConversationState.subjectInput,
        ConversationState.bodyInput,
        ConversationState.finalReview,
        ConversationState.readyToSend,
        ConversationState.error,
        ConversationState.idle,
        ConversationState.cancelled,
      ],
      ConversationState.recipientInput: [
        ConversationState.contactNameSpelling,
        ConversationState.emailSpelling,
        ConversationState.recipientConfirmation,
        ConversationState.recipientInput,
        ConversationState.error,
        ConversationState.idle,
        ConversationState.cancelled,
      ],
      ConversationState.contactNameSpelling: [
        ConversationState.contactNameSpelling,
        ConversationState.recipientConfirmation,
        ConversationState.recipientInput,
        ConversationState.emailSpelling,
        ConversationState.error,
        ConversationState.idle,
        ConversationState.cancelled,
      ],
      ConversationState.emailSpelling: [
        ConversationState.recipientConfirmation,
        ConversationState.emailSpelling,
        ConversationState.recipientInput,
        ConversationState.error,
        ConversationState.idle,
        ConversationState.cancelled,
      ],
      ConversationState.recipientConfirmation: [
        ConversationState.subjectInput,
        ConversationState.recipientInput,
        ConversationState.contactNameSpelling,
        ConversationState.emailSpelling,
        ConversationState.recipientConfirmation,
        ConversationState.error,
        ConversationState.idle,
        ConversationState.cancelled,
      ],
      ConversationState.subjectInput: [
        ConversationState.subjectConfirmation,
        ConversationState.subjectInput,
        ConversationState.error,
        ConversationState.idle,
        ConversationState.cancelled,
      ],
      ConversationState.subjectConfirmation: [
        ConversationState.bodyInput,
        ConversationState.subjectInput,
        ConversationState.subjectConfirmation,
        ConversationState.error,
        ConversationState.idle,
        ConversationState.cancelled,
      ],
      ConversationState.bodyInput: [
        ConversationState.bodyReview,
        ConversationState.bodyInput,
        ConversationState.error,
        ConversationState.idle,
        ConversationState.cancelled,
      ],
      ConversationState.bodyReview: [
        ConversationState.finalReview,
        ConversationState.bodyInput,
        ConversationState.bodyReview,
        ConversationState.subjectInput,
        ConversationState.recipientInput,
        ConversationState.error,
        ConversationState.idle,
        ConversationState.cancelled,
      ],
      ConversationState.finalReview: [
        ConversationState.readyToSend,
        ConversationState.finalReview,
        ConversationState.recipientInput,
        ConversationState.subjectInput,
        ConversationState.bodyInput,
        ConversationState.error,
        ConversationState.idle,
        ConversationState.cancelled,
      ],
      ConversationState.readyToSend: [
        ConversationState.openingGmail,
        ConversationState.finalReview,
        ConversationState.recipientInput,
        ConversationState.subjectInput,
        ConversationState.bodyInput,
        ConversationState.error,
        ConversationState.idle,
        ConversationState.cancelled,
      ],
      ConversationState.openingGmail: [
        ConversationState.completed,
        ConversationState.readyToSend,
        ConversationState.error,
        ConversationState.cancelled,
      ],
      ConversationState.completed: [
        ConversationState.welcome,
        ConversationState.idle,
        ConversationState.listeningCommand,
        ConversationState.error,
      ],
      ConversationState.error: [
        ConversationState.idle,
        ConversationState.welcome,
        ConversationState.listeningCommand,
        ConversationState.cancelled,
      ],
      ConversationState.cancelled: [
        ConversationState.welcome,
        ConversationState.idle,
        ConversationState.listeningCommand,
      ],
    };

    final allowed = validTransitions[_currentState] ?? [];
    return allowed.contains(newState);
  }

  void updateRecipient(String name, String email) {
    _context = _context.copyWith(
      recipientName: name,
      recipientEmail: email,
      isRecipientConfirmed: false,
    );
  }

  void updateSubject(String subject) {
    _context = _context.copyWith(
      subject: subject,
      isSubjectConfirmed: false,
    );
  }

  void updateBody(String body) {
    final trimmed = body.trim();
    final words = trimmed.isEmpty ? 0 : trimmed.split(RegExp(r'\s+')).length;
    _context = _context.copyWith(
      messageBody: trimmed,
      wordCount: words,
      messageSegments: trimmed.isEmpty ? const [] : [trimmed],
      isMessageConfirmed: false,
    );
  }

  /// Append a dictated body segment for multi-segment composition
  void addBodySegment(String segment) {
    final trimmed = segment.trim();
    if (trimmed.isEmpty) return;
    final updatedSegments = [..._context.messageSegments, trimmed];
    final combined = updatedSegments.join(' ');
    final words = combined.split(RegExp(r'\s+')).length;
    _context = _context.copyWith(
      messageSegments: updatedSegments,
      messageBody: combined,
      wordCount: words,
      isMessageConfirmed: false,
    );
  }

  /// Remove the most recently dictated body segment
  String? removeLastBodySegment() {
    if (_context.messageSegments.isEmpty) return null;
    final updatedSegments = List<String>.from(_context.messageSegments);
    final removed = updatedSegments.removeLast();
    final combined = updatedSegments.join(' ');
    final words = combined.isEmpty ? 0 : combined.split(RegExp(r'\s+')).length;
    _context = _context.copyWith(
      messageSegments: updatedSegments,
      messageBody: combined,
      wordCount: words,
      isMessageConfirmed: false,
    );
    return removed;
  }

  /// Clear all body segments without clearing recipient or subject
  void clearBodySegments() {
    _context = _context.copyWith(
      messageSegments: const [],
      messageBody: '',
      wordCount: 0,
      isMessageConfirmed: false,
    );
  }

  void confirmRecipient() {
    _context = _context.copyWith(isRecipientConfirmed: true);
  }

  void confirmSubject() {
    _context = _context.copyWith(isSubjectConfirmed: true);
  }

  void confirmMessage() {
    _context = _context.copyWith(isMessageConfirmed: true);
  }

  void resetContext() {
    _emailSpellingEngine.reset();
    _context = const VoiceAssistantContext();
  }

  void enterError() {
    _currentState = ConversationState.error;
  }

  void goToIdle() {
    _currentState = ConversationState.idle;
  }

  void dispose() {
    _emailSpellingEngine.reset();
    _context = const VoiceAssistantContext();
    _currentState = ConversationState.initializing;
  }

  String get stateDescription {
    return 'State: $_currentState, Context: recipient=${_context.recipientEmail.isEmpty ? "empty" : "set"}, subject=${_context.subject.isEmpty ? "empty" : "set"}, body=${_context.messageBody.isEmpty ? "empty" : "set"}';
  }
}
