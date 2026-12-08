// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voice_first_assistant/features/voice_assistant/conversation_state_machine.dart';
import 'package:voice_first_assistant/features/voice_assistant/conversation_types.dart';
import 'package:voice_first_assistant/features/voice_assistant/screens/final_send_screen.dart';
import 'package:voice_first_assistant/features/voice_assistant/screens/main_screen.dart';
import 'package:voice_first_assistant/main.dart';

void main() {
  testWidgets('VoiceFirstAssistantApp smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const VoiceFirstAssistantApp());
    expect(find.byType(MaterialApp), findsOneWidget);
    expect(find.byType(MainScreen), findsOneWidget);
  });

  testWidgets('MainScreen displays status and accessible Listen button',
      (WidgetTester tester) async {
    var listened = false;
    await tester.pumpWidget(
      MaterialApp(
        home: MainScreen(
          state: ConversationState.listeningCommand,
          contextData: const VoiceAssistantContext(
            recipientEmail: 'alice@example.com',
            subject: 'Meeting',
          ),
          statusMessage: 'Say Send Email or Help.',
          isListening: true,
          onListenPressed: () => listened = true,
        ),
      ),
    );

    expect(find.text('VoiceFirst Assistant'), findsOneWidget);
    expect(find.text('LISTENING...'), findsOneWidget);
    expect(find.text('To: alice@example.com'), findsOneWidget);
    expect(find.text('Subject: Meeting'), findsOneWidget);

    await tester.tap(find.text('LISTENING...'));
    expect(listened, isTrue);
  });

  testWidgets('FinalSendScreen shows SEND EMAIL and CANCEL buttons',
      (WidgetTester tester) async {
    var sendTapped = false;
    var cancelTapped = false;

    await tester.pumpWidget(
      MaterialApp(
        home: FinalSendScreen(
          recipient: 'john@gmail.com',
          subject: 'Project Update',
          body: 'Everything is on track.',
          onSendPressed: () => sendTapped = true,
          onCancelPressed: () => cancelTapped = true,
        ),
      ),
    );

    expect(find.text('Ready to Send'), findsOneWidget);
    expect(find.text('To: john@gmail.com'), findsOneWidget);
    expect(find.text('Subject: Project Update'), findsOneWidget);
    expect(find.text('SEND EMAIL'), findsOneWidget);
    expect(find.text('CANCEL'), findsOneWidget);

    await tester.tap(find.text('SEND EMAIL'));
    await tester.tap(find.text('CANCEL'));
    expect(sendTapped, isTrue);
    expect(cancelTapped, isTrue);
  });
}
