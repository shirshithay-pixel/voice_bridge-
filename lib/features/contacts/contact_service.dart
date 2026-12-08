/// Contact Service for retrieving and matching contacts
/// Uses flutter_contacts to access device contacts
// ignore_for_file: dangling_library_doc_comments
import 'package:flutter_contacts/flutter_contacts.dart';

/// Contact information data class
class ContactInfo {
  final String displayName;
  final List<String> phoneNumbers;
  final List<String> emails;
  final String? avatarPath;

  ContactInfo({
    required this.displayName,
    required this.phoneNumbers,
    required this.emails,
    this.avatarPath,
  });

  /// Check if contact has at least one email address
  bool get hasEmail => emails.isNotEmpty;

  /// Get the first email address
  String get firstEmail => emails.isNotEmpty ? emails.first : '';
}

/// Contact Service for retrieving and matching contacts
class ContactService {
  bool _isInitialized = false;
  List<ContactInfo> _contacts = [];

  /// Initialize the contact service
  /// Requests permissions and loads contacts
  Future<void> initialize() async {
    try {
      final bool canAccess = await FlutterContacts.permissions
          .request(PermissionType.read) == PermissionStatus.granted;
      if (!canAccess) {
        _isInitialized = true;
        return;
      }
      await loadContacts();
      _isInitialized = true;
    } catch (e) {
      _isInitialized = true;
    }
  }

  /// Load all contacts from device
  Future<void> loadContacts() async {
    try {
      final contacts = await FlutterContacts.getAll(
        properties: {
          ContactProperty.name,
          ContactProperty.phone,
          ContactProperty.email,
        },
      );
      _contacts = contacts.map((c) {
        return ContactInfo(
          displayName: c.displayName ?? '',
          phoneNumbers: c.phones.map((p) => p.number).toList(),
          emails: c.emails.map((e) => e.address).toList(),
          avatarPath: null,
        );
      }).toList();
    } catch (e) {
      _contacts = [];
    }
  }

  /// Get all contacts
  Future<List<ContactInfo>> getAllContacts() async {
    return _contacts;
  }

  /// Count of loaded contacts
  int get contactCount => _contacts.length;

  /// Find a contact by name
  /// Searches by exact name match or partial match
  /// Returns ContactInfo if found, null otherwise
  Future<ContactInfo?> findContactByName(String input) async {
    final normalizedInput = input.toLowerCase().trim();

    for (final contact in _contacts) {
      final name = contact.displayName.toLowerCase();

      // Check for exact match
      if (name == normalizedInput) {
        return contact;
      }

      // Check for partial match (starts with)
      if (name.startsWith(normalizedInput)) {
        return contact;
      }
    }

    return null;
  }

  /// Find a contact by partial name match
  /// Returns the matched name string for backwards compatibility
  Future<String?> findContactByPartialName(String input) async {
    final result = await findContactByName(input);
    return result?.displayName;
  }

  /// Find contacts that match the input (for disambiguation)
  /// Returns all matching contacts
  Future<List<ContactInfo>> findMatchingContacts(String input) async {
    final normalizedInput = input.toLowerCase().trim();
    final matches = <ContactInfo>[];

    for (final contact in _contacts) {
      final name = contact.displayName.toLowerCase();

      // Check for exact match first
      if (name == normalizedInput) {
        matches.clear();
        matches.add(contact);
        return matches;
      }

      // Check for partial match (starts with or contains)
      if (name.startsWith(normalizedInput) || name.contains(normalizedInput)) {
        matches.add(contact);
      }
    }

    return matches;
  }

  /// Check if initialized
  bool get isInitialized => _isInitialized;

  /// Check if the contact has a valid email
  bool hasValidEmail(ContactInfo contact) {
    return contact.hasEmail && contact.firstEmail.contains('@');
  }

  /// Get a contact by index
  Future<ContactInfo?> getContactAtIndex(int index) async {
    if (index < 0 || index >= _contacts.length) {
      return null;
    }
    return _contacts[index];
  }

  /// Refresh contacts from device
  Future<void> refresh() async {
    await loadContacts();
  }

  /// Seed contacts for testing
  void seedContacts(List<ContactInfo> contacts) {
    _contacts = contacts;
    _isInitialized = true;
  }

  /// Dispose of the contact service
  /// Clears all contacts and resets initialization state
  void dispose() {
    _contacts = [];
    _isInitialized = false;
  }
}