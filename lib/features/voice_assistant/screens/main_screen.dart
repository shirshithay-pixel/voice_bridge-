/// Main Screen for Voice-First Email Assistant
/// A black, high-contrast screen with TalkBack accessibility support
/// Designed for completely blind users navigating by voice
library main_screen;

import 'package:flutter/material.dart';

/// Main Screen - black background with accessibility support
/// No visual content is required since this is voice-first
class MainScreen extends StatelessWidget {
  const MainScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Center(
        child: Semantics(
          label: 'VoiceFirst Assistant - ready for voice commands',
          hint: 'Say "send email" to compose an email, or "help" for options',
          button: true,
          child: Container(
            width: double.infinity,
            height: double.infinity,
            color: Colors.black,
            child: const Center(
              child: Text(
                'VoiceFirst Assistant',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}