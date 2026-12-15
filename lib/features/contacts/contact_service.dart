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

  /// Find contacts matching [input], falling back to pronunciation/phonetic
  /// and fuzzy matching when exact/substring matching finds no candidates.
  Future<List<ContactInfo>> findBestMatchingContacts(String input) async {
    final directMatches = await findMatchingContacts(input);
    if (directMatches.isNotEmpty) {
      return directMatches;
    }

    final normalizedInput = input.toLowerCase().trim();
    if (normalizedInput.length < 3) {
      return const [];
    }

    final inputTokens = _tokenizeAlpha(normalizedInput);
    if (inputTokens.isEmpty) {
      return const [];
    }
    final inputFullPhonetic = _phoneticKey(normalizedInput);

    final fuzzyMatches = <ContactInfo>[];
    for (final contact in _contacts) {
      final contactName = contact.displayName.toLowerCase().trim();
      if (contactName.isEmpty) continue;

      if (_phoneticKey(contactName) == inputFullPhonetic) {
        fuzzyMatches.add(contact);
        continue;
      }

      final contactTokens = _tokenizeAlpha(contactName);
      if (contactTokens.isEmpty) continue;

      final allInputTokensMatched = inputTokens.every((inToken) {
        return contactTokens.any((cToken) => _tokensMatchFuzzy(inToken, cToken));
      });

      if (allInputTokensMatched) {
        fuzzyMatches.add(contact);
      }
    }

    return fuzzyMatches;
  }

  static List<String> _tokenizeAlpha(String text) {
    return text
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z\s]'), ' ')
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .toList();
  }

  static bool _tokensMatchFuzzy(String a, String b) {
    if (a == b) return true;
    final pa = _phoneticKey(a);
    final pb = _phoneticKey(b);
    if (pa.isNotEmpty && pa == pb) return true;
    if (a.length < 4 || b.length < 4) return false;
    if (pa.isEmpty || pb.isEmpty || pa[0] != pb[0]) return false;

    final maxDist = (a.length >= 7 && b.length >= 7) ? 2 : 1;
    return _levenshtein(a, b) <= maxDist || _levenshtein(pa, pb) <= 1;
  }

  /// Normalizes common English and Indian-English pronunciation variants
  /// (e.g. th->t, ph->f, sh->s, w->v, doubled vowels/consonants).
  static String _phoneticKey(String input) {
    var s = input.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
    if (s.isEmpty) return '';
    s = s
        .replaceAll('ph', 'f')
        .replaceAll('kh', 'k')
        .replaceAll('gh', 'g')
        .replaceAll('bh', 'b')
        .replaceAll('dh', 'd')
        .replaceAll('th', 't')
        .replaceAll('sh', 's')
        .replaceAll('zh', 'z')
        .replaceAll('ch', 'c')
        .replaceAll('ck', 'k')
        .replaceAll('qu', 'k')
        .replaceAll('q', 'k')
        .replaceAll('w', 'v')
        .replaceAll('ee', 'i')
        .replaceAll('oo', 'u');
    // Collapse consecutive duplicate characters (e.g., aa->a, tt->t)
    s = s.replaceAllMapped(RegExp(r'([a-z])\1+'), (m) => m.group(1)!);
    return s;
  }

  static int _levenshtein(String s, String t) {
    if (s == t) return 0;
    if (s.isEmpty) return t.length;
    if (t.isEmpty) return s.length;

    var prev = List<int>.generate(t.length + 1, (i) => i);
    var curr = List<int>.filled(t.length + 1, 0);

    for (int i = 0; i < s.length; i++) {
      curr[0] = i + 1;
      for (int j = 0; j < t.length; j++) {
        final cost = s[i] == t[j] ? 0 : 1;
        final del = prev[j + 1] + 1;
        final ins = curr[j] + 1;
        final sub = prev[j] + cost;
        curr[j + 1] = del < ins ? (del < sub ? del : sub) : (ins < sub ? ins : sub);
      }
      final tmp = prev;
      prev = curr;
      curr = tmp;
    }
    return prev[t.length];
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