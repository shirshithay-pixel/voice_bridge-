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

  ConversationStateMachine(this._emailSpellingEngine);

  ConversationState get state => _currentState;
  VoiceAssistantContext get context => _context;
  EmailSpellingEngine get spellingEngine => _emailSpellingEngine;

  bool transitionTo(ConversationState newState) {
    if (_isValidTransition(newState)) {
      _currentState = newState;
      return true;
    }
    return false;
  }

  bool _isValidTransition(ConversationState newState) {
    final validTransitions = {
      ConversationState.initializing: [
        ConversationState.welcome,
        ConversationState.error,
      ],
      ConversationState.welcome: [
        ConversationState.idle,
        ConversationState.error,
      ],
      ConversationState.idle: [
        ConversationState.listeningCommand,
        ConversationState.cancelled,
      ],
      ConversationState.listeningCommand: [
        ConversationState.recipientInput,
        ConversationState.subjectInput,
        ConversationState.bodyInput,
        ConversationState.finalReview,
        ConversationState.readyToSend,
        ConversationState.error,
        ConversationState.idle,
      ],
      ConversationState.recipientInput: [
        ConversationState.emailSpelling,
        ConversationState.recipientConfirmation,
        ConversationState.recipientInput,
        ConversationState.error,
        ConversationState.idle,
      ],
      ConversationState.emailSpelling: [
        ConversationState.recipientConfirmation,
        ConversationState.emailSpelling,
        ConversationState.recipientInput,
        ConversationState.error,
      ],
      ConversationState.recipientConfirmation: [
        ConversationState.subjectInput,
        ConversationState.recipientInput,
        ConversationState.error,
        ConversationState.idle,
      ],
      ConversationState.subjectInput: [
        ConversationState.subjectConfirmation,
        ConversationState.subjectInput,
        ConversationState.error,
      ],
      ConversationState.subjectConfirmation: [
        ConversationState.bodyInput,
        ConversationState.subjectInput,
        ConversationState.error,
      ],
      ConversationState.bodyInput: [
        ConversationState.bodyReview,
        ConversationState.bodyInput,
        ConversationState.error,
      ],
      ConversationState.bodyReview: [
        ConversationState.finalReview,
        ConversationState.bodyInput,
        ConversationState.subjectInput,
        ConversationState.recipientInput,
        ConversationState.error,
      ],
      ConversationState.finalReview: [
        ConversationState.readyToSend,
        ConversationState.recipientInput,
        ConversationState.subjectInput,
        ConversationState.bodyInput,
        ConversationState.error,
      ],
      ConversationState.readyToSend: [
        ConversationState.openingGmail,
        ConversationState.finalReview,
        ConversationState.error,
      ],
      ConversationState.openingGmail: [
        ConversationState.completed,
        ConversationState.error,
      ],
      ConversationState.completed: [
        ConversationState.welcome,
        ConversationState.idle,
        ConversationState.error,
      ],
      ConversationState.error: [
        ConversationState.idle,
        ConversationState.welcome,
        ConversationState.cancelled,
      ],
      ConversationState.cancelled: [
        ConversationState.welcome,
        ConversationState.idle,
      ],
    };

    final allowed = validTransitions[_currentState] ?? [];
    return allowed.contains(newState);
  }

  void updateRecipient(String name, String email) {
    _context = _context.copyWith(recipientName: name, recipientEmail: email);
  }

  void updateSubject(String subject) {
    _context = _context.copyWith(subject: subject);
  }

  void updateBody(String body) {
    _context = _context.copyWith(
      messageBody: body,
      wordCount: body.split(RegExp(r'\s+')).length,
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
