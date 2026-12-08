/// Gmail Intent Service for composing emails
/// Uses Android Intents to open Gmail with pre-filled fields
import 'package:url_launcher/url_launcher.dart';

/// Result of attempting to open Gmail
enum GmailIntentResult {
  success,
  failed,
  noAppAvailable,
}

/// Gmail Intent Service for composing emails
/// Opens Gmail composer with pre-filled recipient, subject, and body
class GmailIntentService {
  /// Check if Gmail is available to handle mailto: URIs
  /// This is a best-effort check - actual availability can only be
  /// confirmed by attempting to launch
  Future<bool> isGmailAvailable() async {
    // Try to check if any email app is available
    final canLaunch = await canLaunchUrl(Uri(scheme: 'mailto'));
    return canLaunch;
  }

  /// Compose and open email in Gmail
  /// Returns the result of the launch attempt
  /// Note: Does NOT automatically send - user must press Send in Gmail
  Future<GmailIntentResult> composeEmail({
    required String recipient,
    required String subject,
    required String body,
  }) async {
    try {
      // Encode the email components for URI
      final encodedSubject = _encodeEmailField(subject);
      final encodedBody = _encodeEmailBody(body);

      // Construct mailto: URI with parameters
      final uri = Uri(
        scheme: 'mailto',
        path: recipient,
        queryParameters: {
          'subject': encodedSubject,
          'body': encodedBody,
        },
      );

      // Launch the email client
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );

      if (launched) {
        return GmailIntentResult.success;
      } else {
        return GmailIntentResult.failed;
      }
    } catch (e) {
      return GmailIntentResult.failed;
    }
  }

  /// Compose email with multiple recipients
  Future<GmailIntentResult> composeEmailToMultiple({
    required List<String> recipients,
    required String subject,
    required String body,
  }) async {
    try {
      final encodedSubject = _encodeEmailField(subject);
      final encodedBody = _encodeEmailBody(body);
      final recipientList = recipients.join(',');

      final uri = Uri(
        scheme: 'mailto',
        path: recipientList,
        queryParameters: {
          'subject': encodedSubject,
          'body': encodedBody,
        },
      );

      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );

      if (launched) {
        return GmailIntentResult.success;
      } else {
        return GmailIntentResult.failed;
      }
    } catch (e) {
      return GmailIntentResult.failed;
    }
  }

  /// Encode email field (subject) for URI
  /// Preserves Unicode characters, special chars, and newlines
  String _encodeEmailField(String field) {
    if (field.isEmpty) return '';

    // Use percent-encoding for URI
    // Flutter's Uri handles this automatically
    return field;
  }

  /// Encode email body, converting newlines to appropriate format
  String _encodeEmailBody(String body) {
    if (body.isEmpty) return '';

    // Convert CRLF to just LF (standard for email bodies)
    return body.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  }

  /// Check if the email address is valid and properly formatted
  bool isValidEmailFormat(String email) {
    if (email.isEmpty) return false;

    // Basic format check - must have @ and at least one . after @
    final atIndex = email.indexOf('@');
    if (atIndex <= 0) return false;
    if (atIndex == email.length - 1) return false;

    final domain = email.substring(atIndex + 1);
    if (!domain.contains('.')) return false;

    // Check for valid characters
    final emailRegex = RegExp(r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$');
    return emailRegex.hasMatch(email);
  }

  /// Validate and normalize an email address
  /// Returns null if invalid
  String? validateAndNormalizeEmail(String email) {
    final normalized = email.trim();
    if (isValidEmailFormat(normalized)) {
      return normalized;
    }
    return null;
  }

  /// Get availability status as a spoken message
  String getAvailabilityMessage() {
    return 'Checking email availability...';
  }

  /// Dispose resources (currently no resources to dispose)
  void dispose() {
    // No resources to dispose for url_launcher
  }
}