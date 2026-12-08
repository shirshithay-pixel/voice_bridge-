/// Gmail Intent Service for composing emails.
/// Uses Android mailto: Intents to open Gmail or another email app with pre-filled fields.
library;

import 'package:url_launcher/url_launcher.dart';

/// Result of attempting to open Gmail / an email composer
enum GmailIntentResult {
  success,
  failed,
  noAppAvailable,
}

/// Gmail Intent Service for composing emails.
/// Opens the email composer with pre-filled recipient, subject, and body.
class GmailIntentService {
  /// Check if an email app is available to handle mailto: URIs
  Future<bool> isGmailAvailable() async {
    try {
      return await canLaunchUrl(Uri(scheme: 'mailto'));
    } catch (_) {
      return false;
    }
  }

  /// Build a properly percent-encoded mailto: URI (uses %20 instead of + for spaces)
  Uri buildMailtoUri({
    required String recipient,
    required String subject,
    required String body,
  }) {
    final encodedSubject = Uri.encodeComponent(_encodeEmailField(subject));
    final encodedBody = Uri.encodeComponent(_encodeEmailBody(body));
    final queryParts = <String>[];
    if (encodedSubject.isNotEmpty) {
      queryParts.add('subject=$encodedSubject');
    }
    if (encodedBody.isNotEmpty) {
      queryParts.add('body=$encodedBody');
    }
    return Uri(
      scheme: 'mailto',
      path: recipient.trim(),
      query: queryParts.isEmpty ? null : queryParts.join('&'),
    );
  }

  /// Compose and open email in the device's email app.
  /// Note: Does NOT automatically send - user must press Send in the email app.
  Future<GmailIntentResult> composeEmail({
    required String recipient,
    required String subject,
    required String body,
  }) async {
    final normalizedRecipient = validateAndNormalizeEmail(recipient);
    if (normalizedRecipient == null) {
      return GmailIntentResult.failed;
    }
    return _launchMailto(
      recipientPath: normalizedRecipient,
      subject: subject,
      body: body,
    );
  }

  /// Compose email with multiple recipients
  Future<GmailIntentResult> composeEmailToMultiple({
    required List<String> recipients,
    required String subject,
    required String body,
  }) async {
    final validRecipients = recipients
        .map(validateAndNormalizeEmail)
        .whereType<String>()
        .toList();
    if (validRecipients.isEmpty) {
      return GmailIntentResult.failed;
    }
    return _launchMailto(
      recipientPath: validRecipients.join(','),
      subject: subject,
      body: body,
    );
  }

  Future<GmailIntentResult> _launchMailto({
    required String recipientPath,
    required String subject,
    required String body,
  }) async {
    try {
      final available = await isGmailAvailable();
      if (!available) {
        return GmailIntentResult.noAppAvailable;
      }

      final uri = buildMailtoUri(
        recipient: recipientPath,
        subject: subject,
        body: body,
      );

      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );

      return launched ? GmailIntentResult.success : GmailIntentResult.failed;
    } catch (_) {
      return GmailIntentResult.failed;
    }
  }

  /// Normalize subject field before percent-encoding
  String _encodeEmailField(String field) {
    if (field.isEmpty) return '';
    return field.trim();
  }

  /// Normalize newlines in email body before percent-encoding
  String _encodeEmailBody(String body) {
    if (body.isEmpty) return '';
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