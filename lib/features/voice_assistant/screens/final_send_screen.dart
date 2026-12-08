/// Final Send Screen for Voice-First Email Assistant
/// Shows a large accessible SEND EMAIL button and CANCEL button
/// TalkBack compatible with high contrast
library final_send_screen;

import 'package:flutter/material.dart';

/// Final screen with large SEND EMAIL button
/// The user presses Gmail's Send button after the composer opens
class FinalSendScreen extends StatelessWidget {
  final VoidCallback onSendPressed;
  final VoidCallback onCancelPressed;
  final String recipient;
  final String subject;

  const FinalSendScreen({
    super.key,
    required this.onSendPressed,
    required this.onCancelPressed,
    required this.recipient,
    required this.subject,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text(
              'Ready to Send',
              style: TextStyle(
                color: Colors.white,
                fontSize: 28,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'To: $recipient',
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 18,
              ),
              semanticsLabel: 'Recipient: $recipient',
            ),
            const SizedBox(height: 12),
            Text(
              'Subject: $subject',
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 18,
              ),
              semanticsLabel: 'Subject: $subject',
            ),
            const SizedBox(height: 32),
            Semantics(
              label: 'SEND EMAIL button',
              hint: 'Opens Gmail to send the email. You will need to press Send in Gmail.',
              button: true,
              child: SizedBox(
                width: 280,
                height: 64,
                child: ElevatedButton(
                  onPressed: onSendPressed,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blue,
                    foregroundColor: Colors.white,
                    textStyle: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  child: const Text('SEND EMAIL'),
                ),
              ),
            ),
            const SizedBox(height: 24),
            Semantics(
              label: 'CANCEL button',
              hint: 'Cancel email composition and return to listening',
              button: true,
              child: TextButton(
                onPressed: onCancelPressed,
                child: const Text(
                  'CANCEL',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}