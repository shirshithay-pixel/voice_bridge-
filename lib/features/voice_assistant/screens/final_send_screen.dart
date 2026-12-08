// ignore_for_file: dangling_library_doc_comments
/// Final Send Screen for Voice-First Email Assistant.
/// Shows a large accessible SEND EMAIL button and CANCEL button.
import 'package:flutter/material.dart';

/// Final screen with large SEND EMAIL button.
/// The user presses Send inside Gmail or their email app after the composer opens.
class FinalSendScreen extends StatelessWidget {
  final VoidCallback onSendPressed;
  final VoidCallback onCancelPressed;
  final VoidCallback? onNewEmailPressed;
  final String recipient;
  final String subject;
  final String body;
  final String statusMessage;
  final bool isOpening;
  final bool isCompleted;

  const FinalSendScreen({
    super.key,
    required this.onSendPressed,
    required this.onCancelPressed,
    this.onNewEmailPressed,
    required this.recipient,
    required this.subject,
    this.body = '',
    this.statusMessage = '',
    this.isOpening = false,
    this.isCompleted = false,
  });

  @override
  Widget build(BuildContext context) {
    final heading = isCompleted
        ? 'Email Composer Opened'
        : isOpening
            ? 'Opening Email App...'
            : 'Ready to Send';

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                liveRegion: true,
                label: heading,
                child: Text(
                  heading,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              if (statusMessage.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  statusMessage,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.yellowAccent,
                    fontSize: 17,
                  ),
                ),
              ],
              const SizedBox(height: 24),
              Expanded(
                child: SingleChildScrollView(
                  child: Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: const Color(0xFF121212),
                      border: Border.all(color: Colors.white54, width: 1.5),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'To: $recipient',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 19,
                            fontWeight: FontWeight.w600,
                          ),
                          semanticsLabel: 'Recipient: $recipient',
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'Subject: $subject',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 19,
                            fontWeight: FontWeight.w600,
                          ),
                          semanticsLabel: 'Subject: $subject',
                        ),
                        if (body.isNotEmpty) ...[
                          const SizedBox(height: 14),
                          Text(
                            'Message:\n$body',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 17,
                              height: 1.4,
                            ),
                            semanticsLabel: 'Message body: $body',
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              if (isCompleted) ...[
                Semantics(
                  label: 'Compose New Email button',
                  hint: 'Start composing another email by voice',
                  button: true,
                  child: SizedBox(
                    height: 72,
                    child: ElevatedButton(
                      onPressed: onNewEmailPressed ?? onCancelPressed,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0D47A1),
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white, width: 2),
                      ),
                      child: const Text(
                        'COMPOSE NEW EMAIL',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ),
              ] else ...[
                Semantics(
                  label: 'SEND EMAIL button',
                  hint:
                      'Opens your email app with recipient, subject, and body prefilled. You must press Send inside your email app.',
                  button: true,
                  child: SizedBox(
                    height: 76,
                    child: ElevatedButton(
                      onPressed: isOpening ? null : onSendPressed,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0D47A1),
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white, width: 2),
                        textStyle: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      child: Text(isOpening ? 'OPENING...' : 'SEND EMAIL'),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Semantics(
                  label: 'CANCEL button',
                  hint: 'Cancel email composition and return to listening',
                  button: true,
                  child: SizedBox(
                    height: 60,
                    child: OutlinedButton(
                      onPressed: isOpening ? null : onCancelPressed,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white, width: 2),
                      ),
                      child: const Text(
                        'CANCEL',
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}