/// Centralized voice configuration for TTS speed, pauses, and STT timing.
library;

/// Central configuration for voice interaction timing, speech rate, and locale.
class VoiceConfig {
  /// Comfortable TTS speaking rate (flutter_tts scale: 0.0 to 1.0; 0.5 is 1.0x on Android).
  /// 0.38 corresponds to ~0.76x normal speed for clear comprehension.
  final double ttsSpeechRate;

  /// Even slower TTS rate for spelling out email characters and contact names.
  final double ttsSlowReadbackRate;

  /// TTS volume (0.0 to 1.0).
  final double ttsVolume;

  /// TTS pitch (0.5 to 2.0).
  final double ttsPitch;

  /// Short pause between spoken clauses (e.g., contact name -> email spelling).
  final Duration ttsShortPause;

  /// Longer pause between major review sections.
  final Duration ttsSectionPause;

  /// Minimum time STT remains ready when no speech has been detected yet.
  final Duration initialNoSpeechTimeout;

  /// Continuous silence required after speech before processing the utterance.
  final Duration postSpeechSilenceTimeout;

  /// Maximum duration requested for each underlying native recognition burst.
  final Duration nativeBurstListenFor;

  /// Native pause hint passed to speech_to_text.
  final Duration nativeBurstPauseFor;

  /// Overall cap for a single logical listening turn to prevent runaway loops.
  final Duration maxLogicalSessionDuration;

  /// Delay before restarting a native burst after a short Android OS cutoff.
  final Duration burstRestartDelay;

  /// Duration of the tactile vibration when a new listening session starts.
  final int listeningVibrationMs;

  /// Preferred English locales ordered by priority when system locale is non-English
  /// or needs explicit selection.
  final List<String> preferredLocales;

  const VoiceConfig({
    this.ttsSpeechRate = 0.38,
    this.ttsSlowReadbackRate = 0.33,
    this.ttsVolume = 1.0,
    this.ttsPitch = 1.0,
    this.ttsShortPause = const Duration(milliseconds: 350),
    this.ttsSectionPause = const Duration(milliseconds: 550),
    this.initialNoSpeechTimeout = const Duration(seconds: 5),
    this.postSpeechSilenceTimeout = const Duration(seconds: 5),
    this.nativeBurstListenFor = const Duration(seconds: 30),
    this.nativeBurstPauseFor = const Duration(seconds: 5),
    this.maxLogicalSessionDuration = const Duration(seconds: 60),
    this.burstRestartDelay = const Duration(milliseconds: 250),
    this.listeningVibrationMs = 1000,
    this.preferredLocales = const [
      'en_IN',
      'en-IN',
      'en_US',
      'en-US',
      'en_GB',
      'en-GB',
    ],
  });
}
