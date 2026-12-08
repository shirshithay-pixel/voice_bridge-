/// Email Spelling Engine.
/// Handles normalization of spoken input into valid email addresses.
/// Supports NATO phonetic alphabet, letter names, numbers, symbols, and common providers.
class EmailSpellingEngine {
  // NATO phonetic alphabet mapping
  static const Map<String, String> _natoPhonetic = {
    'alpha': 'A', 'alfa': 'A', 'a': 'A',
    'bravo': 'B', 'b': 'B',
    'charlie': 'C', 'c': 'C',
    'delta': 'D', 'd': 'D',
    'echo': 'E', 'e': 'E',
    'foxtrot': 'F', 'f': 'F',
    'golf': 'G', 'g': 'G',
    'hotel': 'H', 'h': 'H',
    'india': 'I', 'i': 'I',
    'juliet': 'J', 'juliett': 'J', 'j': 'J',
    'kilo': 'K', 'k': 'K',
    'lima': 'L', 'l': 'L',
    'mike': 'M', 'm': 'M',
    'november': 'N', 'n': 'N',
    'oscar': 'O', 'o': 'O',
    'papa': 'P', 'p': 'P',
    'quebec': 'Q', 'q': 'Q',
    'romeo': 'R', 'r': 'R',
    'sierra': 'S', 's': 'S',
    'tango': 'T', 't': 'T',
    'uniform': 'U', 'u': 'U',
    'victor': 'V', 'v': 'V',
    'whiskey': 'W', 'w': 'W',
    'xray': 'X', 'x-ray': 'X', 'x': 'X',
    'yankee': 'Y', 'y': 'Y',
    'zulu': 'Z', 'z': 'Z',
  };

  // Letter name mappings
  static const Map<String, String> _letterNames = {
    'a as in alpha': 'A', 'a as in alfa': 'A', 'a as in apple': 'A', 'a as in anchor': 'A',
    'b as in brave': 'B', 'b as in bravo': 'B', 'b as in boy': 'B', 'b as in ball': 'B',
    'c as in cat': 'C', 'c as in car': 'C', 'c as in charlie': 'C',
    'd as in dog': 'D', 'd as in delta': 'D',
    'e as in easy': 'E', 'e as in echo': 'E',
    'f as in fox': 'F', 'f as in foxtrot': 'F', 'f as in five': 'F',
    'g as in good': 'G', 'g as in golf': 'G',
    'h as in hotel': 'H', 'h as in hat': 'H',
    'i as in intel': 'I', 'i as in india': 'I', 'i as in ice': 'I',
    'j as in just': 'J', 'j as in juliet': 'J', 'j as in john': 'J',
    'k as in king': 'K', 'k as in kilo': 'K', 'k as in kitty': 'K',
    'l as in love': 'L', 'l as in lima': 'L',
    'm as in mike': 'M', 'm as in moon': 'M',
    'n as in november': 'N', 'n as in nice': 'N',
    'o as in orange': 'O', 'o as in oscar': 'O',
    'p as in peter': 'P', 'p as in papa': 'P',
    'q as in queen': 'Q', 'q as in quebec': 'Q', 'q as in quincy': 'Q',
    'r as in rose': 'R', 'r as in romeo': 'R',
    's as in sam': 'S', 's as in sierra': 'S', 's as in sarah': 'S',
    't as in tom': 'T', 't as in tango': 'T',
    'u as in uncle': 'U', 'u as in uniform': 'U',
    'v as in victor': 'V', 'v as in van': 'V',
    'w as in willie': 'W', 'w as in whiskey': 'W', 'w as in william': 'W',
    'x as in xray': 'X', 'x as in x-ray': 'X', 'x as in xerxes': 'X',
    'y as in yankee': 'Y', 'y as in yes': 'Y',
    'z as in zebra': 'Z', 'z as in zulu': 'Z',
  };

  // Number mappings
  static const Map<String, String> _numbers = {
    'zero': '0', 'oh': '0',
    'one': '1', 'two': '2', 'three': '3', 'four': '4',
    'five': '5', 'six': '6', 'seven': '7', 'eight': '8', 'nine': '9',
  };

  // Common email provider domains when spoken in domain position
  static const Map<String, String> _commonProviders = {
    'gmail': 'GMAIL.COM',
    'gmail.com': 'GMAIL.COM',
    'googlemail': 'GOOGLEMAIL.COM',
    'yahoo': 'YAHOO.COM',
    'yahoo.com': 'YAHOO.COM',
    'outlook': 'OUTLOOK.COM',
    'outlook.com': 'OUTLOOK.COM',
    'hotmail': 'HOTMAIL.COM',
    'hotmail.com': 'HOTMAIL.COM',
    'icloud': 'ICLOUD.COM',
    'icloud.com': 'ICLOUD.COM',
    'proton': 'PROTON.ME',
    'protonmail': 'PROTONMAIL.COM',
    'protonmail.com': 'PROTONMAIL.COM',
    'live': 'LIVE.COM',
    'live.com': 'LIVE.COM',
    'aol': 'AOL.COM',
    'aol.com': 'AOL.COM',
  };

  // Common top-level domains
  static const Set<String> _commonTlds = {
    'com', 'org', 'net', 'edu', 'gov', 'io', 'co', 'in', 'uk', 'us', 'me',
  };

  String _partialEmail = '';
  bool _isSpellingMode = false;

  /// Process a spoken chunk (single token or multi-token phrase) and append to the email
  String processSpokenChunk(String chunk) {
    if (chunk.trim().isEmpty) return _partialEmail;

    final normalized = chunk.toLowerCase().trim();

    // Ignore conversational control words handled by the coordinator
    if (normalized == 'stop' ||
        normalized == 'cancel' ||
        normalized == 'help' ||
        normalized == 'confirm') {
      return _partialEmail;
    }

    // Direct email string returned by STT (e.g. "john.smith@gmail.com")
    if (_looksLikeDirectEmail(normalized)) {
      _partialEmail = normalized.toUpperCase();
      _isSpellingMode = true;
      return _partialEmail;
    }

    // Delete / backspace commands
    if (normalized == 'delete' ||
        normalized == 'remove' ||
        normalized == 'backspace' ||
        normalized == 'delete last' ||
        normalized == 'remove last') {
      deleteLastCharacter();
      return _partialEmail;
    }

    // Restart commands
    if (normalized == 'start over' ||
        normalized == 'restart' ||
        normalized == 'clear' ||
        normalized == 'cancel email') {
      restart();
      return _partialEmail;
    }

    // "X as in Y" phrase
    final letterMatch = _letterNames[normalized];
    if (letterMatch != null) {
      _partialEmail += letterMatch;
      return _partialEmail;
    }

    // Handle multi-word phrases (e.g., "r a h u l at gmail dot com")
    final tokens = _tokenizePhrase(normalized);
    if (tokens.length > 1) {
      _processTokenSequence(tokens);
      return _partialEmail;
    }

    _processSingleToken(tokens.first, nextToken: null);
    return _partialEmail;
  }

  bool _looksLikeDirectEmail(String input) {
    return !input.contains(' ') && validateEmail(input);
  }

  /// Normalizes multi-word symbol phrases into single parser tokens
  List<String> _tokenizePhrase(String normalized) {
    var phrase = normalized
        .replaceAll('at the rate of', ' at ')
        .replaceAll('at the rate', ' at ')
        .replaceAll('at symbol', ' at ')
        .replaceAll('at sign', ' at ')
        .replaceAll('under score', ' underscore ')
        .replaceAll('plus sign', ' plus ');

    return phrase
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .toList();
  }

  void _processTokenSequence(List<String> tokens) {
    for (int i = 0; i < tokens.length; i++) {
      final token = tokens[i];
      // Support inline "X as in Y" inside a longer utterance
      if (i + 3 < tokens.length && tokens[i + 1] == 'as' && tokens[i + 2] == 'in') {
        final fourWord = '${tokens[i]} as in ${tokens[i + 3]}';
        final match = _letterNames[fourWord];
        if (match != null) {
          _partialEmail += match;
          i += 3;
          continue;
        }
      }
      final nextToken = i + 1 < tokens.length ? tokens[i + 1] : null;
      _processSingleToken(token, nextToken: nextToken);
    }
  }

  void _processSingleToken(String token, {required String? nextToken}) {
    if (token.isEmpty) return;

    if (token == 'dot' || token == 'period' || token == 'point' || token == '.') {
      if (_partialEmail.isNotEmpty && !_partialEmail.endsWith('.')) {
        _partialEmail += '.';
      }
      return;
    }

    if (token == 'at' || token == '@') {
      if (_partialEmail.isNotEmpty && !_partialEmail.contains('@')) {
        _partialEmail += '@';
        _isSpellingMode = true;
      }
      return;
    }

    if (token == 'underscore' || token == '_') {
      if (_partialEmail.isNotEmpty) {
        _partialEmail += '_';
      }
      return;
    }

    if (token == 'hyphen' || token == 'dash' || token == 'minus' || token == '-') {
      if (_partialEmail.isNotEmpty) {
        _partialEmail += '-';
      }
      return;
    }

    if (token == 'plus' || token == '+') {
      if (_partialEmail.isNotEmpty) {
        _partialEmail += '+';
      }
      return;
    }

    // Spoken number words
    final digit = _numbers[token];
    if (digit != null) {
      _partialEmail += digit;
      return;
    }

    // Raw digits from STT (e.g. "42")
    if (RegExp(r'^\d+$').hasMatch(token)) {
      _partialEmail += token;
      return;
    }

    // NATO phonetic alphabet or single letter
    final natoChar = _natoPhonetic[token];
    if (natoChar != null) {
      _partialEmail += natoChar;
      return;
    }

    // Common email provider right after '@' (or at domain root)
    if (_partialEmail.endsWith('@')) {
      final providerDomain = _commonProviders[token];
      if (providerDomain != null) {
        // If followed by "dot ..." (e.g. "gmail dot com"), only append provider name
        if (nextToken == 'dot' || nextToken == 'period' || nextToken == '.') {
          _partialEmail += token.toUpperCase();
        } else {
          _partialEmail += providerDomain;
        }
        return;
      }
    }

    // Common TLD right after a trailing dot in domain (e.g. "dot com")
    if (_partialEmail.contains('@') &&
        _partialEmail.endsWith('.') &&
        _commonTlds.contains(token)) {
      _partialEmail += token.toUpperCase();
      return;
    }

    // Multi-character alphanumeric word inside a multi-token email phrase or spelling
    if (RegExp(r'^[a-z0-9._+-]+$').hasMatch(token)) {
      _partialEmail += token.toUpperCase();
    }
  }

  /// Get the current partial email address
  String getPartialAddress() {
    return _partialEmail;
  }

  /// Get normalized lowercase email address suitable for sending
  String getFormattedEmail() {
    return _partialEmail.trim().toLowerCase();
  }

  /// Delete the last character from the email
  void deleteLastCharacter() {
    if (_partialEmail.isNotEmpty) {
      _partialEmail = _partialEmail.substring(0, _partialEmail.length - 1);
      if (!_partialEmail.contains('@')) {
        _isSpellingMode = false;
      }
    }
  }

  /// Restart spelling mode - clear everything
  void restart() {
    _partialEmail = '';
    _isSpellingMode = false;
  }

  /// Reset the spelling engine
  void reset() {
    restart();
  }

  /// Validate if the email address has a valid format
  bool validateEmail(String email) {
    if (email.isEmpty) return false;

    final atIndex = email.indexOf('@');
    if (atIndex <= 0) return false;
    if (atIndex == email.length - 1) return false;
    if (email.indexOf('@', atIndex + 1) != -1) return false;

    final localPart = email.substring(0, atIndex);
    final domain = email.substring(atIndex + 1);

    if (localPart.isEmpty || domain.isEmpty) return false;
    if (localPart.startsWith('.') || localPart.endsWith('.')) return false;
    if (localPart.contains('..')) return false;

    final domainParts = domain.split('.');
    if (domainParts.length < 2) return false;
    if (domainParts.any((part) => part.isEmpty)) return false;

    final tld = domainParts.last;
    if (tld.length < 2 || tld.length > 6) return false;
    if (!RegExp(r'^[a-zA-Z]+$').hasMatch(tld)) return false;

    return true;
  }

  /// Read back the email address in a spoken-friendly format
  String readBackAddress() {
    return readBackGivenAddress(_partialEmail);
  }

  /// Read back any email address string in a spoken-friendly format
  String readBackGivenAddress(String email) {
    if (email.isEmpty) {
      return 'No email address has been entered';
    }

    final buffer = StringBuffer();
    buffer.write('The email address is: ');

    if (email.contains('@')) {
      final parts = email.split('@');
      _appendSpokenCharacters(parts[0], buffer);
      buffer.write(', at, ');
      _appendSpokenCharacters(parts.sublist(1).join('@'), buffer);
    } else {
      _appendSpokenCharacters(email, buffer);
    }

    buffer.write('. Say confirm, correct, or delete.');
    return buffer.toString();
  }

  void _appendSpokenCharacters(String segment, StringBuffer buffer) {
    const numNames = [
      'zero', 'one', 'two', 'three', 'four',
      'five', 'six', 'seven', 'eight', 'nine',
    ];
    for (int i = 0; i < segment.length; i++) {
      final char = segment[i];
      if (i > 0) buffer.write(' ');
      if (char == '.') {
        buffer.write('dot');
      } else if (char == '_') {
        buffer.write('underscore');
      } else if (char == '-') {
        buffer.write('hyphen');
      } else if (char == '+') {
        buffer.write('plus');
      } else if (char.codeUnitAt(0) >= 48 && char.codeUnitAt(0) <= 57) {
        buffer.write(numNames[int.parse(char)]);
      } else {
        buffer.write(char);
      }
    }
  }

  /// Check if current email is complete (has @ and valid format)
  bool isComplete() => _partialEmail.isNotEmpty && _partialEmail.contains('@');

  /// Check if the engine is in spelling mode
  bool get isSpellingMode => _isSpellingMode;

  /// Get current state description
  String getStateDescription() {
    if (_partialEmail.isEmpty) {
      return 'No email address entered. Start spelling.';
    }
    if (!_partialEmail.contains('@')) {
      return 'Spelling local part: $_partialEmail';
    }
    return 'Spelling complete email: $_partialEmail';
  }
}