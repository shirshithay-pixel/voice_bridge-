import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/permission_service.dart';
import 'features/voice_assistant/conversation_state_machine.dart';
import 'features/voice_assistant/screens/final_send_screen.dart';
import 'features/voice_assistant/screens/main_screen.dart';
import 'features/voice_assistant/voice_assistant.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const VoiceFirstAssistantApp());
}

/// Channel for receiving volume button activation events from Android
const MethodChannel _volumeButtonChannel =
    MethodChannel('com.voicefirst.voice_first_assistant/volume_buttons');

class VoiceFirstAssistantApp extends StatelessWidget {
  const VoiceFirstAssistantApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'VoiceFirst Assistant',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.blue,
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
        scaffoldBackgroundColor: Colors.black,
        textTheme: const TextTheme(
          bodyLarge: TextStyle(color: Colors.white),
          bodyMedium: TextStyle(color: Colors.white),
        ),
      ),
      home: const VoiceFirstHomePage(),
    );
  }
}

class VoiceFirstHomePage extends StatefulWidget {
  final Duration startupDelay;

  const VoiceFirstHomePage({
    super.key,
    this.startupDelay = const Duration(seconds: 3),
  });

  @override
  State<VoiceFirstHomePage> createState() => _VoiceFirstHomePageState();
}

class _VoiceFirstHomePageState extends State<VoiceFirstHomePage>
    with WidgetsBindingObserver {
  late VoiceAssistant _voiceAssistant;
  late PermissionService _permissionService;
  Timer? _startupTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _permissionService = PermissionService();
    _voiceAssistant = VoiceAssistant();
    _setupVolumeButtonListener();
    _initializeVoiceAssistant();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _recheckPermissions();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _startupTimer?.cancel();
    _voiceAssistant.dispose();
    _permissionService.dispose();
    super.dispose();
  }

  /// Set up listener for volume button activation from Android native code
  void _setupVolumeButtonListener() {
    _volumeButtonChannel.setMethodCallHandler((call) async {
      if (call.method == 'onVolumeButtonActivated') {
        if (!_voiceAssistant.isInitialized) return null;

        // If app is in completed state, restart the flow
        if (_voiceAssistant.state == ConversationState.completed) {
          await _voiceAssistant.startNewEmail();
        }
        // If already listening, restart from welcome
        else if (_voiceAssistant.isAutoListeningActive) {
          await _voiceAssistant.cancelComposition();
          await _voiceAssistant.startWelcomeFlow();
        }
        // Otherwise, resume listening
        else if (_voiceAssistant.isInitialized) {
          await _voiceAssistant.resumeListening();
        }
      }
      return null;
    });
  }

  Future<void> _initializeVoiceAssistant() async {
    await _permissionService.requestPermissions();
    if (!mounted) return;

    await _voiceAssistant.initialize(
      microphoneGranted: _permissionService.microphonePermissionGranted,
      contactsGranted: _permissionService.contactsPermissionGranted,
    );
    if (!mounted) return;

    _startupTimer = Timer(widget.startupDelay, () {
      if (mounted && _voiceAssistant.isInitialized) {
        _voiceAssistant.startWelcomeFlow();
      }
    });
  }

  Future<void> _recheckPermissions() async {
    await _permissionService.checkPermissions();
    if (!mounted || !_voiceAssistant.isInitialized) return;
    final wasDenied = _voiceAssistant.microphoneDenied;
    await _voiceAssistant.handlePermissionUpdate(
      microphoneGranted: _permissionService.microphonePermissionGranted,
      contactsGranted: _permissionService.contactsPermissionGranted,
    );
    if (wasDenied && !_voiceAssistant.microphoneDenied) {
      await _voiceAssistant.startWelcomeFlow();
    }
  }

  Future<void> _handlePermissionRequest() async {
    if (_permissionService.microphonePermanentlyDenied) {
      await _permissionService.openSettings();
      return;
    }
    final granted = await _permissionService.requestMicrophonePermission();
    if (!mounted) return;
    await _voiceAssistant.handlePermissionUpdate(
      microphoneGranted: granted,
      contactsGranted: _permissionService.contactsPermissionGranted,
    );
    if (granted) {
      await _voiceAssistant.startWelcomeFlow();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _voiceAssistant,
      builder: (context, _) {
        final state = _voiceAssistant.state;
        final ctx = _voiceAssistant.context;

        if (state == ConversationState.readyToSend ||
            state == ConversationState.openingGmail ||
            state == ConversationState.completed) {
          return FinalSendScreen(
            recipient: ctx.recipientEmail,
            subject: ctx.subject,
            body: ctx.messageBody,
            statusMessage: _voiceAssistant.statusMessage,
            isOpening: state == ConversationState.openingGmail,
            isCompleted: state == ConversationState.completed,
            onSendPressed: _voiceAssistant.openEmailComposer,
            onCancelPressed: _voiceAssistant.cancelComposition,
            onNewEmailPressed: _voiceAssistant.startNewEmail,
          );
        }

        return MainScreen(
          state: state,
          contextData: ctx,
          statusMessage: _voiceAssistant.statusMessage,
          lastHeardText: _voiceAssistant.lastHeardText,
          isListening: _voiceAssistant.isListening,
          isSpeaking: _voiceAssistant.isSpeaking,
          isAutoListeningActive: _voiceAssistant.isAutoListeningActive,
          microphoneDenied: _voiceAssistant.microphoneDenied,
          onListenPressed: _voiceAssistant.resumeListening,
          onCancelPressed: _voiceAssistant.cancelComposition,
          onGrantPermissionPressed: _handlePermissionRequest,
        );
      },
    );
  }
}