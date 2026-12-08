// ignore_for_file: dangling_library_doc_comments
/// Unit tests for GmailIntentService URI construction and email validation
import 'package:flutter_test/flutter_test.dart';
import 'package:voice_first_assistant/features/email/gmail_intent_service.dart';

void main() {
  late GmailIntentService service;

  setUp(() {
    service = GmailIntentService();
  });

  group('buildMailtoUri', () {
    test('uses %20 for spaces instead of + in subject and body', () {
      final uri = service.buildMailtoUri(
        recipient: 'alice@example.com',
        subject: 'Hello World',
        body: 'First line\r\nSecond line',
      );

      expect(uri.scheme, 'mailto');
      expect(uri.path, 'alice@example.com');
      expect(uri.query, contains('subject=Hello%20World'));
      expect(uri.query, contains('body=First%20line%0ASecond%20line'));
      expect(uri.query, isNot(contains('+')));
    });

    test('omits empty query parameters', () {
      final uri = service.buildMailtoUri(
        recipient: 'alice@example.com',
        subject: '',
        body: '',
      );
      expect(uri.toString(), 'mailto:alice@example.com');
    });
  });

  group('Email validation', () {
    test('validates standard email addresses', () {
      expect(service.isValidEmailFormat('user@gmail.com'), isTrue);
      expect(service.isValidEmailFormat('first.last+tag@domain.co.uk'), isTrue);
      expect(service.isValidEmailFormat('invalid-email'), isFalse);
      expect(service.isValidEmailFormat('user@domain'), isFalse);
    });

    test('validateAndNormalizeEmail trims whitespace', () {
      expect(
        service.validateAndNormalizeEmail('  user@gmail.com  '),
        'user@gmail.com',
      );
      expect(service.validateAndNormalizeEmail('bad'), isNull);
    });
  });
}
