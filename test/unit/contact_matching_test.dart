// ignore_for_file: dangling_library_doc_comments
/// Unit tests for ContactService contact matching
import 'package:flutter_test/flutter_test.dart';
import 'package:voice_first_assistant/features/contacts/contact_service.dart';

void main() {
  late ContactService service;

  setUp(() {
    service = ContactService();
  });

  Future<void> seedContacts() async {
    service.seedContacts([
      ContactInfo(
        displayName: 'John Smith',
        phoneNumbers: ['+1234567890'],
        emails: ['john.smith@gmail.com'],
      ),
      ContactInfo(
        displayName: 'John Doe',
        phoneNumbers: ['+0987654321'],
        emails: ['john.doe@yahoo.com'],
      ),
      ContactInfo(
        displayName: 'Jane Smith',
        phoneNumbers: ['+1122334455'],
        emails: ['jane.smith@outlook.com'],
      ),
      ContactInfo(
        displayName: 'No Email Contact',
        phoneNumbers: ['+5556667777'],
        emails: [],
      ),
    ]);
  }

  group('Exact Name Match', () {
    test('finds contact by exact name', () async {
      await seedContacts();
      final result = await service.findContactByName('john smith');
      expect(result, isNotNull);
      expect(result?.displayName, 'John Smith');
      expect(result?.emails, ['john.smith@gmail.com']);
    });

    test('returns null for non-existent contact', () async {
      await seedContacts();
      final result = await service.findContactByName('Nobody');
      expect(result, isNull);
    });

    test('name matching is case insensitive', () async {
      await seedContacts();
      final result = await service.findContactByName('JOHN SMITH');
      expect(result, isNotNull);
      expect(result?.displayName, 'John Smith');
    });
  });

  group('Partial Name Match', () {
    test('finds contact by partial name (starts with)', () async {
      await seedContacts();
      final result = await service.findContactByName('john');
      expect(result, isNotNull);
      expect(result?.displayName, 'John Smith');
    });

    test('returns null when no partial match', () async {
      await seedContacts();
      final result = await service.findContactByName('zara');
      expect(result, isNull);
    });
  });

  group('Ambiguous Name Matching', () {
    test('findMatchingContacts returns all matching contacts', () async {
      await seedContacts();
      final matches = await service.findMatchingContacts('john');
      expect(matches.length, 2);
      expect(matches.any((c) => c.displayName == 'John Smith'), isTrue);
      expect(matches.any((c) => c.displayName == 'John Doe'), isTrue);
    });

    test('exact match clears partial matches', () async {
      await seedContacts();
      final matches = await service.findMatchingContacts('john smith');
      expect(matches.length, 1);
      expect(matches.first.displayName, 'John Smith');
    });

    test('findMatchingContacts returns empty when no match', () async {
      await seedContacts();
      final matches = await service.findMatchingContacts('xyz');
      expect(matches.isEmpty, isTrue);
    });
  });

  group('Contact Without Email', () {
    test('contact with no emails is detected', () async {
      await seedContacts();
      final result = await service.findContactByName('no email contact');
      expect(result, isNotNull);
      expect(result?.emails.isEmpty, isTrue);
      expect(result?.hasEmail, isFalse);
    });

    test('hasValidEmail returns false for contact without email', () async {
      await seedContacts();
      final result = await service.findContactByName('no email contact');
      expect(service.hasValidEmail(result!), isFalse);
    });

    test('hasValidEmail returns true for contact with email', () async {
      await seedContacts();
      final result = await service.findContactByName('john smith');
      expect(service.hasValidEmail(result!), isTrue);
    });
  });

  group('First Email', () {
    test('returns first email address', () async {
      await seedContacts();
      final result = await service.findContactByName('john smith');
      expect(result?.firstEmail, 'john.smith@gmail.com');
    });

    test('returns empty string when no emails', () async {
      await seedContacts();
      final result = await service.findContactByName('no email contact');
      expect(result?.firstEmail, '');
    });
  });

  group('Contact Count', () {
    test('returns correct contact count', () async {
      await seedContacts();
      expect(service.contactCount, 4);
    });

    test('returns zero when no contacts loaded', () {
      expect(service.contactCount, 0);
    });
  });

  group('getAllContacts', () {
    test('returns all loaded contacts', () async {
      await seedContacts();
      final contacts = await service.getAllContacts();
      expect(contacts.length, 4);
    });
  });

  group('Dispose', () {
    test('clears contacts and resets initialization', () async {
      await seedContacts();
      service.dispose();
      expect(service.contactCount, 0);
      expect(service.isInitialized, isFalse);
    });
  });

  group('Pronunciation and Fuzzy Matching', () {
    test('matches Indian English pronunciation variations', () async {
      service.seedContacts([
        ContactInfo(
          displayName: 'Karthik Rao',
          phoneNumbers: ['111'],
          emails: ['karthik@example.com'],
        ),
        ContactInfo(
          displayName: 'Phani Kumar',
          phoneNumbers: ['222'],
          emails: ['phani@example.com'],
        ),
        ContactInfo(
          displayName: 'Vikas Sharma',
          phoneNumbers: ['333'],
          emails: ['vikas@example.com'],
        ),
        ContactInfo(
          displayName: 'Priya Nair',
          phoneNumbers: ['444'],
          emails: ['priya@example.com'],
        ),
      ]);

      final kartik = await service.findBestMatchingContacts('Kartik');
      expect(kartik.length, 1);
      expect(kartik.first.displayName, 'Karthik Rao');

      final fani = await service.findBestMatchingContacts('Fani');
      expect(fani.length, 1);
      expect(fani.first.displayName, 'Phani Kumar');

      final vikash = await service.findBestMatchingContacts('Vikash');
      expect(vikash.length, 1);
      expect(vikash.first.displayName, 'Vikas Sharma');

      final pria = await service.findBestMatchingContacts('Pria');
      expect(pria.length, 1);
      expect(pria.first.displayName, 'Priya Nair');

      final none = await service.findBestMatchingContacts('Zebra');
      expect(none, isEmpty);
    });
  });
}
