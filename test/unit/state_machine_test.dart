/// Unit tests for ConversationStateMachine
import 'package:flutter_test/flutter_test.dart';
import 'package:voice_first_assistant/features/email/email_spelling_engine.dart';
import 'package:voice_first_assistant/features/voice_assistant/conversation_state_machine.dart';
import 'package:voice_first_assistant/features/voice_assistant/conversation_types.dart';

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
      machine.transitionTo(ConversationState.welcome);
      expect(machine.transitionTo(ConversationState.idle), isTrue);
    });

    test('idle -> listeningCommand', () {
      machine.transitionTo(ConversationState.idle);
      expect(machine.transitionTo(ConversationState.listeningCommand), isTrue);
    });

    test('listeningCommand -> recipientInput', () {
      machine.transitionTo(ConversationState.listeningCommand);
      expect(machine.transitionTo(ConversationState.recipientInput), isTrue);
    });

    test('recipientInput -> emailSpelling', () {
      machine.transitionTo(ConversationState.recipientInput);
      expect(machine.transitionTo(ConversationState.emailSpelling), isTrue);
    });

    test('emailSpelling -> recipientConfirmation', () {
      machine.transitionTo(ConversationState.emailSpelling);
      expect(machine.transitionTo(ConversationState.recipientConfirmation), isTrue);
    });

    test('recipientConfirmation -> subjectInput', () {
      machine.transitionTo(ConversationState.recipientConfirmation);
      expect(machine.transitionTo(ConversationState.subjectInput), isTrue);
    });

    test('subjectInput -> subjectConfirmation', () {
      machine.transitionTo(ConversationState.subjectInput);
      expect(machine.transitionTo(ConversationState.subjectConfirmation), isTrue);
    });

    test('subjectConfirmation -> bodyInput', () {
      machine.transitionTo(ConversationState.subjectConfirmation);
      expect(machine.transitionTo(ConversationState.bodyInput), isTrue);
    });

    test('bodyInput -> bodyReview', () {
      machine.transitionTo(ConversationState.bodyInput);
      expect(machine.transitionTo(ConversationState.bodyReview), isTrue);
    });

    test('bodyReview -> finalReview', () {
      machine.transitionTo(ConversationState.bodyReview);
      expect(machine.transitionTo(ConversationState.finalReview), isTrue);
    });

    test('finalReview -> readyToSend', () {
      machine.transitionTo(ConversationState.finalReview);
      expect(machine.transitionTo(ConversationState.readyToSend), isTrue);
    });

    test('readyToSend -> openingGmail', () {
      machine.transitionTo(ConversationState.readyToSend);
      expect(machine.transitionTo(ConversationState.openingGmail), isTrue);
    });

    test('openingGmail -> completed', () {
      machine.transitionTo(ConversationState.openingGmail);
      expect(machine.transitionTo(ConversationState.completed), isTrue);
    });

    test('completed -> welcome (new email)', () {
      machine.transitionTo(ConversationState.completed);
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
      machine.transitionTo(ConversationState.welcome);
      expect(machine.transitionTo(ConversationState.listeningCommand), isFalse);
    });

    test('recipientInput cannot go to subjectInput directly', () {
      machine.transitionTo(ConversationState.recipientInput);
      expect(machine.transitionTo(ConversationState.subjectInput), isFalse);
    });

    test('emailSpelling cannot go to subjectInput directly', () {
      machine.transitionTo(ConversationState.emailSpelling);
      expect(machine.transitionTo(ConversationState.subjectInput), isFalse);
    });

    test('finalReview cannot go to completed directly', () {
      machine.transitionTo(ConversationState.finalReview);
      expect(machine.transitionTo(ConversationState.completed), isFalse);
    });

    test('completed cannot go to recipientInput directly', () {
      machine.transitionTo(ConversationState.completed);
      expect(machine.transitionTo(ConversationState.recipientInput), isFalse);
    });
  });

  group('Cancellation', () {
    test('idle can transition to cancelled', () {
      machine.transitionTo(ConversationState.idle);
      expect(machine.transitionTo(ConversationState.cancelled), isTrue);
      expect(machine.state, ConversationState.cancelled);
    });

    test('error can transition to cancelled', () {
      machine.transitionTo(ConversationState.error);
      expect(machine.transitionTo(ConversationState.cancelled), isTrue);
    });

    test('cancelled can transition to welcome', () {
      machine.transitionTo(ConversationState.cancelled);
      expect(machine.transitionTo(ConversationState.welcome), isTrue);
    });

    test('cancelled can transition to idle', () {
      machine.transitionTo(ConversationState.cancelled);
      expect(machine.transitionTo(ConversationState.idle), isTrue);
    });
  });

  group('Command Routing States', () {
    test('listeningCommand accepts recipientInput', () {
      machine.transitionTo(ConversationState.listeningCommand);
      expect(machine.transitionTo(ConversationState.recipientInput), isTrue);
    });

    test('listeningCommand accepts subjectInput', () {
      machine.transitionTo(ConversationState.listeningCommand);
      expect(machine.transitionTo(ConversationState.subjectInput), isTrue);
    });

    test('listeningCommand accepts bodyInput', () {
      machine.transitionTo(ConversationState.listeningCommand);
      expect(machine.transitionTo(ConversationState.bodyInput), isTrue);
    });

    test('listeningCommand accepts finalReview', () {
      machine.transitionTo(ConversationState.listeningCommand);
      expect(machine.transitionTo(ConversationState.finalReview), isTrue);
    });

    test('listeningCommand accepts readyToSend', () {
      machine.transitionTo(ConversationState.listeningCommand);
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