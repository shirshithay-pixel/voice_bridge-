/// Permission Service for handling runtime permissions
/// Requests and checks permissions needed by the voice assistant
import 'package:permission_handler/permission_handler.dart';

/// Permission Service for handling runtime permissions
/// Requests and checks permissions needed by the voice assistant
class PermissionService {
  bool _microphonePermissionGranted = false;
  bool _contactsPermissionGranted = false;

  /// Initialize permissions and request access
  /// Returns true if all required permissions are granted
  Future<bool> requestPermissions() async {
    bool allGranted = true;

    // Request microphone permission for speech recognition
    final microphoneStatus = await Permission.microphone.request();
    _microphonePermissionGranted = microphoneStatus.isGranted;
    if (!_microphonePermissionGranted) {
      allGranted = false;
    }

    // Request contacts permission for contact lookup
    final contactsStatus = await Permission.contacts.request();
    _contactsPermissionGranted = contactsStatus.isGranted;
    if (!_contactsPermissionGranted) {
      allGranted = false;
    }

    return allGranted;
  }

  /// Check if microphone permission is granted
  bool get microphonePermissionGranted => _microphonePermissionGranted;

  /// Check if contacts permission is granted
  bool get contactsPermissionGranted => _contactsPermissionGranted;

  /// Check if all required permissions are granted
  bool get allPermissionsGranted => _microphonePermissionGranted && _contactsPermissionGranted;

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
  }
}