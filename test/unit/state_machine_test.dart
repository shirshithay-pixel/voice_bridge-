// ignore_for_file: dangling_library_doc_comments
/// Unit tests for ConversationStateMachine
import 'package:flutter_test/flutter_test.dart';
import 'package:voice_first_assistant/features/email/email_spelling_engine.dart';
import 'package:voice_first_assistant/features/voice_assistant/conversation_state_machine.dart';

/// Walks through valid state transitions from initializing to [target].
void advanceTo(ConversationStateMachine machine, ConversationState target) {
  const paths = <ConversationState, List<ConversationState>>{
    ConversationState.initializing: [],
    ConversationState.welcome: [ConversationState.welcome],
    ConversationState.idle: [ConversationState.welcome, ConversationState.idle],
    ConversationState.listeningCommand: [
      ConversationState.welcome,
      ConversationState.idle,
      ConversationState.listeningCommand,
    ],
    ConversationState.recipientInput: [
      ConversationState.welcome,
      ConversationState.idle,
      ConversationState.listeningCommand,
      ConversationState.recipientInput,
    ],
    ConversationState.emailSpelling: [
      ConversationState.welcome,
      ConversationState.idle,
      ConversationState.listeningCommand,
      ConversationState.recipientInput,
      ConversationState.emailSpelling,
    ],
    ConversationState.recipientConfirmation: [
      ConversationState.welcome,
      ConversationState.idle,
      ConversationState.listeningCommand,
      ConversationState.recipientInput,
      ConversationState.emailSpelling,
      ConversationState.recipientConfirmation,
    ],
    ConversationState.subjectInput: [
      ConversationState.welcome,
      ConversationState.idle,
      ConversationState.listeningCommand,
      ConversationState.recipientInput,
      ConversationState.emailSpelling,
      ConversationState.recipientConfirmation,
      ConversationState.subjectInput,
    ],
    ConversationState.subjectConfirmation: [
      ConversationState.welcome,
      ConversationState.idle,
      ConversationState.listeningCommand,
      ConversationState.recipientInput,
      ConversationState.emailSpelling,
      ConversationState.recipientConfirmation,
      ConversationState.subjectInput,
      ConversationState.subjectConfirmation,
    ],
    ConversationState.bodyInput: [
      ConversationState.welcome,
      ConversationState.idle,
      ConversationState.listeningCommand,
      ConversationState.recipientInput,
      ConversationState.emailSpelling,
      ConversationState.recipientConfirmation,
      ConversationState.subjectInput,
      ConversationState.subjectConfirmation,
      ConversationState.bodyInput,
    ],
    ConversationState.bodyReview: [
      ConversationState.welcome,
      ConversationState.idle,
      ConversationState.listeningCommand,
      ConversationState.recipientInput,
      ConversationState.emailSpelling,
      ConversationState.recipientConfirmation,
      ConversationState.subjectInput,
      ConversationState.subjectConfirmation,
      ConversationState.bodyInput,
      ConversationState.bodyReview,
    ],
    ConversationState.finalReview: [
      ConversationState.welcome,
      ConversationState.idle,
      ConversationState.listeningCommand,
      ConversationState.recipientInput,
      ConversationState.emailSpelling,
      ConversationState.recipientConfirmation,
      ConversationState.subjectInput,
      ConversationState.subjectConfirmation,
      ConversationState.bodyInput,
      ConversationState.bodyReview,
      ConversationState.finalReview,
    ],
    ConversationState.readyToSend: [
      ConversationState.welcome,
      ConversationState.idle,
      ConversationState.listeningCommand,
      ConversationState.recipientInput,
      ConversationState.emailSpelling,
      ConversationState.recipientConfirmation,
      ConversationState.subjectInput,
      ConversationState.subjectConfirmation,
      ConversationState.bodyInput,
      ConversationState.bodyReview,
      ConversationState.finalReview,
      ConversationState.readyToSend,
    ],
    ConversationState.openingGmail: [
      ConversationState.welcome,
      ConversationState.idle,
      ConversationState.listeningCommand,
      ConversationState.recipientInput,
      ConversationState.emailSpelling,
      ConversationState.recipientConfirmation,
      ConversationState.subjectInput,
      ConversationState.subjectConfirmation,
      ConversationState.bodyInput,
      ConversationState.bodyReview,
      ConversationState.finalReview,
      ConversationState.readyToSend,
      ConversationState.openingGmail,
    ],
    ConversationState.completed: [
      ConversationState.welcome,
      ConversationState.idle,
      ConversationState.listeningCommand,
      ConversationState.recipientInput,
      ConversationState.emailSpelling,
      ConversationState.recipientConfirmation,
      ConversationState.subjectInput,
      ConversationState.subjectConfirmation,
      ConversationState.bodyInput,
      ConversationState.bodyReview,
      ConversationState.finalReview,
      ConversationState.readyToSend,
      ConversationState.openingGmail,
      ConversationState.completed,
    ],
    ConversationState.error: [ConversationState.error],
    ConversationState.cancelled: [
      ConversationState.welcome,
      ConversationState.idle,
      ConversationState.cancelled,
    ],
  };

  final steps = paths[target]!;
  for (final step in steps) {
    final moved = machine.transitionTo(step);
    expect(moved, isTrue, reason: 'Failed precondition transition to $step');
  }
}

void main() {
  late EmailSpellingEngine engine;
  late ConversationStateMachine machine;

  setUp(() {
    engine = EmailSpellingEngine();
    machine = ConversationStateMachine(engine);
  });

  group('Initial State', () {
    test('starts at initializing', () {
      expect(machine.state, ConversationState.initializing);
    });
  });

  group('Valid Transitions', () {
    test('initializing -> welcome', () {
      expect(machine.transitionTo(ConversationState.welcome), isTrue);
      expect(machine.state, ConversationState.welcome);
    });

    test('welcome -> idle', () {
      advanceTo(machine, ConversationState.welcome);
      expect(machine.transitionTo(ConversationState.idle), isTrue);
    });

    test('idle -> listeningCommand', () {
      advanceTo(machine, ConversationState.idle);
      expect(machine.transitionTo(ConversationState.listeningCommand), isTrue);
    });

    test('listeningCommand -> recipientInput', () {
      advanceTo(machine, ConversationState.listeningCommand);
      expect(machine.transitionTo(ConversationState.recipientInput), isTrue);
    });

    test('recipientInput -> contactNameSpelling -> recipientConfirmation', () {
      advanceTo(machine, ConversationState.recipientInput);
      expect(machine.transitionTo(ConversationState.contactNameSpelling), isTrue);
      expect(machine.transitionTo(ConversationState.recipientConfirmation), isTrue);
    });

    test('recipientInput -> emailSpelling', () {
      advanceTo(machine, ConversationState.recipientInput);
      expect(machine.transitionTo(ConversationState.emailSpelling), isTrue);
    });

    test('emailSpelling -> recipientConfirmation', () {
      advanceTo(machine, ConversationState.emailSpelling);
      expect(machine.transitionTo(ConversationState.recipientConfirmation), isTrue);
    });

    test('recipientConfirmation -> subjectInput', () {
      advanceTo(machine, ConversationState.recipientConfirmation);
      expect(machine.transitionTo(ConversationState.subjectInput), isTrue);
    });

    test('recipientConfirmation -> emailSpelling (correction)', () {
      advanceTo(machine, ConversationState.recipientConfirmation);
      expect(machine.transitionTo(ConversationState.emailSpelling), isTrue);
    });

    test('subjectInput -> subjectConfirmation', () {
      advanceTo(machine, ConversationState.subjectInput);
      expect(machine.transitionTo(ConversationState.subjectConfirmation), isTrue);
    });

    test('subjectConfirmation -> bodyInput', () {
      advanceTo(machine, ConversationState.subjectConfirmation);
      expect(machine.transitionTo(ConversationState.bodyInput), isTrue);
    });

    test('bodyInput -> bodyReview', () {
      advanceTo(machine, ConversationState.bodyInput);
      expect(machine.transitionTo(ConversationState.bodyReview), isTrue);
    });

    test('bodyReview -> finalReview', () {
      advanceTo(machine, ConversationState.bodyReview);
      expect(machine.transitionTo(ConversationState.finalReview), isTrue);
    });

    test('finalReview -> readyToSend', () {
      advanceTo(machine, ConversationState.finalReview);
      expect(machine.transitionTo(ConversationState.readyToSend), isTrue);
    });

    test('readyToSend -> openingGmail', () {
      advanceTo(machine, ConversationState.readyToSend);
      expect(machine.transitionTo(ConversationState.openingGmail), isTrue);
    });

    test('openingGmail -> completed', () {
      advanceTo(machine, ConversationState.openingGmail);
      expect(machine.transitionTo(ConversationState.completed), isTrue);
    });

    test('openingGmail -> readyToSend (retry after composer failure)', () {
      advanceTo(machine, ConversationState.openingGmail);
      expect(machine.transitionTo(ConversationState.readyToSend), isTrue);
    });

    test('completed -> welcome (new email)', () {
      advanceTo(machine, ConversationState.completed);
      expect(machine.transitionTo(ConversationState.welcome), isTrue);
    });
  });

  group('Invalid Transitions', () {
    test('initializing cannot go to idle directly', () {
      expect(machine.transitionTo(ConversationState.idle), isFalse);
      expect(machine.state, ConversationState.initializing);
    });

    test('initializing cannot go to recipientInput directly', () {
      expect(machine.transitionTo(ConversationState.recipientInput), isFalse);
    });

    test('welcome cannot go to listeningCommand directly', () {
      advanceTo(machine, ConversationState.welcome);
      expect(machine.transitionTo(ConversationState.listeningCommand), isFalse);
    });

    test('recipientInput cannot go to subjectInput directly', () {
      advanceTo(machine, ConversationState.recipientInput);
      expect(machine.transitionTo(ConversationState.subjectInput), isFalse);
    });

    test('emailSpelling cannot go to subjectInput directly', () {
      advanceTo(machine, ConversationState.emailSpelling);
      expect(machine.transitionTo(ConversationState.subjectInput), isFalse);
    });

    test('subjectInput cannot go to bodyInput directly', () {
      advanceTo(machine, ConversationState.subjectInput);
      expect(machine.transitionTo(ConversationState.bodyInput), isFalse);
    });

    test('bodyInput cannot go to finalReview directly', () {
      advanceTo(machine, ConversationState.bodyInput);
      expect(machine.transitionTo(ConversationState.finalReview), isFalse);
    });

    test('finalReview cannot go to completed directly', () {
      advanceTo(machine, ConversationState.finalReview);
      expect(machine.transitionTo(ConversationState.completed), isFalse);
    });

    test('completed cannot go to recipientInput directly', () {
      advanceTo(machine, ConversationState.completed);
      expect(machine.transitionTo(ConversationState.recipientInput), isFalse);
    });
  });

  group('Cancellation and Recovery', () {
    test('idle can transition to cancelled', () {
      advanceTo(machine, ConversationState.idle);
      expect(machine.transitionTo(ConversationState.cancelled), isTrue);
      expect(machine.state, ConversationState.cancelled);
    });

    test('error can transition to cancelled and recover to listeningCommand', () {
      advanceTo(machine, ConversationState.error);
      expect(machine.transitionTo(ConversationState.cancelled), isTrue);
      expect(machine.transitionTo(ConversationState.listeningCommand), isTrue);
    });

    test('cancelled can transition to welcome', () {
      advanceTo(machine, ConversationState.cancelled);
      expect(machine.transitionTo(ConversationState.welcome), isTrue);
    });

    test('cancelled can transition to idle', () {
      advanceTo(machine, ConversationState.cancelled);
      expect(machine.transitionTo(ConversationState.idle), isTrue);
    });

    test('active composition states can transition to cancelled', () {
      final activeStates = [
        ConversationState.listeningCommand,
        ConversationState.recipientInput,
        ConversationState.emailSpelling,
        ConversationState.recipientConfirmation,
        ConversationState.subjectInput,
        ConversationState.subjectConfirmation,
        ConversationState.bodyInput,
        ConversationState.bodyReview,
        ConversationState.finalReview,
        ConversationState.readyToSend,
      ];
      for (final state in activeStates) {
        final localMachine = ConversationStateMachine(EmailSpellingEngine());
        advanceTo(localMachine, state);
        expect(
          localMachine.transitionTo(ConversationState.cancelled),
          isTrue,
          reason: '$state should allow transition to cancelled',
        );
      }
    });
  });

  group('Command Routing States', () {
    test('listeningCommand accepts recipientInput', () {
      advanceTo(machine, ConversationState.listeningCommand);
      expect(machine.transitionTo(ConversationState.recipientInput), isTrue);
    });

    test('listeningCommand accepts subjectInput', () {
      advanceTo(machine, ConversationState.listeningCommand);
      expect(machine.transitionTo(ConversationState.subjectInput), isTrue);
    });

    test('listeningCommand accepts bodyInput', () {
      advanceTo(machine, ConversationState.listeningCommand);
      expect(machine.transitionTo(ConversationState.bodyInput), isTrue);
    });

    test('listeningCommand accepts finalReview', () {
      advanceTo(machine, ConversationState.listeningCommand);
      expect(machine.transitionTo(ConversationState.finalReview), isTrue);
    });

    test('listeningCommand accepts readyToSend', () {
      advanceTo(machine, ConversationState.listeningCommand);
      expect(machine.transitionTo(ConversationState.readyToSend), isTrue);
    });
  });

  group('Context Methods', () {
    test('updateRecipient sets name and email', () {
      machine.updateRecipient('John Doe', 'john@gmail.com');
      expect(machine.context.recipientName, 'John Doe');
      expect(machine.context.recipientEmail, 'john@gmail.com');
    });

    test('updateSubject sets subject', () {
      machine.updateSubject('Meeting');
      expect(machine.context.subject, 'Meeting');
    });

    test('updateBody sets body and word count', () {
      machine.updateBody('Hello world');
      expect(machine.context.messageBody, 'Hello world');
      expect(machine.context.wordCount, 2);
    });

    test('updateBody with empty string sets wordCount to 0', () {
      machine.updateBody('   ');
      expect(machine.context.messageBody, '');
      expect(machine.context.wordCount, 0);
      expect(machine.context.messageSegments, isEmpty);
    });

    test('addBodySegment and removeLastBodySegment manage segments', () {
      machine.addBodySegment('Hi Alice.');
      machine.addBodySegment('Let us meet tomorrow at ten.');
      expect(machine.context.messageSegments.length, 2);
      expect(
        machine.context.messageBody,
        'Hi Alice. Let us meet tomorrow at ten.',
      );
      expect(machine.context.wordCount, 8);

      final removed = machine.removeLastBodySegment();
      expect(removed, 'Let us meet tomorrow at ten.');
      expect(machine.context.messageSegments.length, 1);
      expect(machine.context.messageBody, 'Hi Alice.');

      machine.clearBodySegments();
      expect(machine.context.messageSegments, isEmpty);
      expect(machine.context.messageBody, '');
      expect(machine.context.wordCount, 0);
    });

    test('confirmRecipient sets isRecipientConfirmed', () {
      machine.confirmRecipient();
      expect(machine.context.isRecipientConfirmed, isTrue);
    });

    test('confirmSubject sets isSubjectConfirmed', () {
      machine.confirmSubject();
      expect(machine.context.isSubjectConfirmed, isTrue);
    });

    test('confirmMessage sets isMessageConfirmed', () {
      machine.confirmMessage();
      expect(machine.context.isMessageConfirmed, isTrue);
    });

    test('isComplete returns false when empty', () {
      expect(machine.context.isComplete, isFalse);
    });

    test('resetContext clears all fields', () {
      machine.updateRecipient('John', 'john@gmail.com');
      machine.updateSubject('Hello');
      machine.updateBody('Test');
      machine.confirmRecipient();
      machine.confirmSubject();
      machine.confirmMessage();

      machine.resetContext();

      expect(machine.context.recipientName, '');
      expect(machine.context.recipientEmail, '');
      expect(machine.context.subject, '');
      expect(machine.context.messageBody, '');
      expect(machine.context.isRecipientConfirmed, isFalse);
      expect(machine.context.isSubjectConfirmed, isFalse);
      expect(machine.context.isMessageConfirmed, isFalse);
      expect(machine.context.isComplete, isFalse);
    });

    test('goToIdle sets state to idle', () {
      machine.transitionTo(ConversationState.error);
      machine.goToIdle();
      expect(machine.state, ConversationState.idle);
    });

    test('enterError sets state to error', () {
      machine.enterError();
      expect(machine.state, ConversationState.error);
    });
  });
}