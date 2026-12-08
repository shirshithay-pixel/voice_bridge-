import 'package:flutter/material.dart';
import 'features/voice_assistant/voice_assistant.dart';
import 'core/permission_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const VoiceFirstAssistantApp());
}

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
  const VoiceFirstHomePage({super.key});

  @override
  State<VoiceFirstHomePage> createState() => _VoiceFirstHomePageState();
}

class _VoiceFirstHomePageState extends State<VoiceFirstHomePage> {
  late VoiceAssistant _voiceAssistant;
  late PermissionService _permissionService;

  @override
  void initState() {
    super.initState();
    _permissionService = PermissionService();
    _voiceAssistant = VoiceAssistant();
    _initializeVoiceAssistant();
  }

  @override
  void dispose() {
    _voiceAssistant.dispose();
    _permissionService.dispose();
    super.dispose();
  }

  Future<void> _initializeVoiceAssistant() async {
    await _permissionService.requestPermissions();
    await _voiceAssistant.initialize();

    await Future.delayed(const Duration(seconds: 5));

    if (mounted && _voiceAssistant.isInitialized) {
      await _voiceAssistant.startWelcomeFlow();
    }
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Colors.black,
      body: Center(
        child: ColoredBox(
          color: Colors.black,
          child: SizedBox.expand(),
        ),
      ),
    );
  }
}
