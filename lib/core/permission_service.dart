/// Permission Service for handling runtime permissions.
/// Requests and checks permissions needed by the voice assistant.
library;

import 'package:permission_handler/permission_handler.dart';

/// Permission Service for handling runtime permissions
/// Requests and checks permissions needed by the voice assistant
class PermissionService {
  bool _microphonePermissionGranted = false;
  bool _contactsPermissionGranted = false;
  bool _microphonePermanentlyDenied = false;
  bool _contactsPermanentlyDenied = false;

  /// Refresh current permission status without prompting the user
  Future<void> checkPermissions() async {
    final micStatus = await Permission.microphone.status;
    _microphonePermissionGranted = micStatus.isGranted;
    _microphonePermanentlyDenied = micStatus.isPermanentlyDenied;

    final contactsStatus = await Permission.contacts.status;
    _contactsPermissionGranted = contactsStatus.isGranted;
    _contactsPermanentlyDenied = contactsStatus.isPermanentlyDenied;
  }

  /// Initialize permissions and request access
  /// Returns true if all required permissions are granted
  Future<bool> requestPermissions() async {
    bool allGranted = true;

    // Request microphone permission for speech recognition
    final microphoneStatus = await Permission.microphone.request();
    _microphonePermissionGranted = microphoneStatus.isGranted;
    _microphonePermanentlyDenied = microphoneStatus.isPermanentlyDenied;
    if (!_microphonePermissionGranted) {
      allGranted = false;
    }

    // Request contacts permission for contact lookup
    final contactsStatus = await Permission.contacts.request();
    _contactsPermissionGranted = contactsStatus.isGranted;
    _contactsPermanentlyDenied = contactsStatus.isPermanentlyDenied;
    if (!_contactsPermissionGranted) {
      allGranted = false;
    }

    return allGranted;
  }

  /// Request only microphone permission (minimum required for voice interaction)
  Future<bool> requestMicrophonePermission() async {
    final status = await Permission.microphone.request();
    _microphonePermissionGranted = status.isGranted;
    _microphonePermanentlyDenied = status.isPermanentlyDenied;
    return _microphonePermissionGranted;
  }

  /// Open OS app settings so the user can grant denied permissions
  Future<bool> openSettings() async {
    return openAppSettings();
  }

  /// Check if microphone permission is granted
  bool get microphonePermissionGranted => _microphonePermissionGranted;

  /// Check if microphone permission was permanently denied
  bool get microphonePermanentlyDenied => _microphonePermanentlyDenied;

  /// Check if contacts permission is granted
  bool get contactsPermissionGranted => _contactsPermissionGranted;

  /// Check if contacts permission was permanently denied
  bool get contactsPermanentlyDenied => _contactsPermanentlyDenied;

  /// Check if all required permissions are granted
  bool get allPermissionsGranted =>
      _microphonePermissionGranted && _contactsPermissionGranted;

  /// Get permission status as a descriptive string
  String get permissionStatus {
    if (_microphonePermissionGranted && _contactsPermissionGranted) {
      return 'All permissions granted';
    } else if (!_microphonePermissionGranted) {
      return 'Microphone permission denied';
    } else if (!_contactsPermissionGranted) {
      return 'Contacts permission denied';
    }
    return 'Permissions pending';
  }

  /// Dispose resources
  void dispose() {
    _microphonePermissionGranted = false;
    _contactsPermissionGranted = false;
    _microphonePermanentlyDenied = false;
    _contactsPermanentlyDenied = false;
  }
}