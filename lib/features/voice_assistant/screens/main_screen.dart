// ignore_for_file: dangling_library_doc_comments
/// Main Screen for Voice-First Email Assistant.
/// A black, high-contrast screen with TalkBack accessibility support.
import 'package:flutter/material.dart';

import '../conversation_state_machine.dart';
import '../conversation_types.dart';

/// Main Screen - high-contrast voice-first interface with accessible controls
class MainScreen extends StatelessWidget {
  final ConversationState state;
  final VoiceAssistantContext contextData;
  final String statusMessage;
  final String lastHeardText;
  final bool isListening;
  final bool isSpeaking;
  final bool isAutoListeningActive;
  final bool microphoneDenied;
  final VoidCallback? onListenPressed;
  final VoidCallback? onCancelPressed;
  final VoidCallback? onGrantPermissionPressed;

  const MainScreen({
    super.key,
    this.state = ConversationState.initializing,
    this.contextData = const VoiceAssistantContext(),
    this.statusMessage = 'VoiceFirst Assistant - ready for voice commands',
    this.lastHeardText = '',
    this.isListening = false,
    this.isSpeaking = false,
    this.isAutoListeningActive = false,
    this.microphoneDenied = false,
    this.onListenPressed,
    this.onCancelPressed,
    this.onGrantPermissionPressed,
  });

  String get _stateBadgeText {
    if (microphoneDenied) return 'MICROPHONE PERMISSION NEEDED';
    if (isSpeaking) return 'SPEAKING';
    if (isListening) return 'LISTENING';
    if (isAutoListeningActive) return 'PREPARING MICROPHONE';
    switch (state) {
      case ConversationState.initializing:
      case ConversationState.welcome:
        return 'STARTING';
      case ConversationState.recipientInput:
      case ConversationState.contactNameSpelling:
      case ConversationState.emailSpelling:
      case ConversationState.recipientConfirmation:
        return 'RECIPIENT';
      case ConversationState.subjectInput:
      case ConversationState.subjectConfirmation:
        return 'SUBJECT';
      case ConversationState.bodyInput:
      case ConversationState.bodyReview:
        return 'MESSAGE BODY';
      case ConversationState.finalReview:
        return 'FINAL REVIEW';
      default:
        return 'PAUSED';
    }
  }

  String get _primaryButtonText {
    if (isListening) return 'LISTENING...';
    if (isSpeaking) return 'SPEAKING...';
    if (isAutoListeningActive) return 'LISTENING AUTOMATICALLY...';
    return 'TAP TO LISTEN';
  }

  @override
  Widget build(BuildContext context) {
    final showCompositionDraft = contextData.recipientEmail.isNotEmpty ||
        contextData.subject.isNotEmpty ||
        contextData.messageBody.isNotEmpty;

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                label: 'VoiceFirst Assistant. Status: $_stateBadgeText',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'VoiceFirst Assistant',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 26,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: isListening
                            ? const Color(0xFF0D47A1)
                            : const Color(0xFF212121),
                        border: Border.all(
                          color: isListening ? Colors.yellowAccent : Colors.white,
                          width: 2,
                        ),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        _stateBadgeText,
                        style: TextStyle(
                          color: isListening
                              ? Colors.yellowAccent
                              : Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.1,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Semantics(
                        liveRegion: true,
                        label: statusMessage,
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: const Color(0xFF121212),
                            border: Border.all(color: Colors.white54, width: 1.5),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            statusMessage,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 20,
                              height: 1.4,
                            ),
                          ),
                        ),
                      ),
                      if (lastHeardText.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        Semantics(
                          label: 'Last heard: $lastHeardText',
                          child: Text(
                            'Heard: "$lastHeardText"',
                            style: const TextStyle(
                              color: Colors.yellowAccent,
                              fontSize: 16,
                            ),
                          ),
                        ),
                      ],
                      if (showCompositionDraft) ...[
                        const SizedBox(height: 20),
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: const Color(0xFF121212),
                            border: Border.all(color: Colors.white38),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (contextData.recipientEmail.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: Text(
                                    'To: ${contextData.recipientEmail}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 17,
                                    ),
                                  ),
                                ),
                              if (contextData.subject.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: Text(
                                    'Subject: ${contextData.subject}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 17,
                                    ),
                                  ),
                                ),
                              if (contextData.messageBody.isNotEmpty)
                                Text(
                                  'Body: ${contextData.messageBody}',
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 16,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              if (microphoneDenied)
                Semantics(
                  label: 'Grant Microphone Permission button',
                  hint: 'Requests microphone access or opens app settings',
                  button: true,
                  child: SizedBox(
                    height: 68,
                    child: ElevatedButton(
                      onPressed: onGrantPermissionPressed,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFB71C1C),
                        foregroundColor: Colors.white,
                      ),
                      child: const Text(
                        'GRANT MICROPHONE PERMISSION',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                )
              else ...[
                Semantics(
                  label: _primaryButtonText,
                  hint: 'Say send email to compose an email, or help for options',
                  button: !isAutoListeningActive || isListening,
                  child: SizedBox(
                    height: 72,
                    child: ElevatedButton(
                      onPressed: (isSpeaking || isAutoListeningActive)
                          ? null
                          : onListenPressed,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0D47A1),
                        disabledBackgroundColor: isListening
                            ? const Color(0xFF0D47A1)
                            : const Color(0xFF1E1E1E),
                        foregroundColor: Colors.white,
                        disabledForegroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white, width: 2),
                      ),
                      child: Text(
                        _primaryButtonText,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ),
                if (onCancelPressed != null &&
                    state != ConversationState.initializing &&
                    state != ConversationState.listeningCommand &&
                    state != ConversationState.idle) ...[
                  const SizedBox(height: 12),
                  Semantics(
                    label: 'Cancel email composition button',
                    button: true,
                    child: SizedBox(
                      height: 60,
                      child: OutlinedButton(
                        onPressed: onCancelPressed,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: Colors.white, width: 2),
                        ),
                        child: const Text(
                          'CANCEL',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}