/// Email Spelling Engine
/// Handles normalization of spoken input into valid email addresses
/// Supports NATO phonetic alphabet, letter names, numbers, and email symbols
class EmailSpellingEngine {
  // NATO phonetic alphabet mapping
  static const Map<String, String> _natoPhonetic = {
    'alpha': 'A', 'a': 'A',
    'bravo': 'B', 'b': 'B',
    'charlie': 'C', 'c': 'C',
    'delta': 'D', 'd': 'D',
    'echo': 'E', 'e': 'E',
    'foxtrot': 'F', 'f': 'F',
    'golf': 'G', 'g': 'G',
    'hotel': 'H', 'h': 'H',
    'india': 'I', 'i': 'I',
    'juliet': 'J', 'j': 'J',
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
    'xray': 'X', 'x': 'X',
    'yankee': 'Y', 'y': 'Y',
    'zulu': 'Z', 'z': 'Z',
  };

  // Letter name mappings
  static const Map<String, String> _letterNames = {
    'a as in alpha': 'A', 'a as in alfa': 'A', 'a as in apple': 'A', 'a as in anchor': 'A',
    'b as in brave': 'B', 'b as in boy': 'B', 'b as in ball': 'B',
    'c as in cat': 'C', 'c as in car': 'C',
    'd as in dog': 'D', 'd as in delta': 'D',
    'e as in easy': 'E', 'e as in echo': 'E',
    'f as in fox': 'F', 'f as in five': 'F',
    'g as in good': 'G', 'g as in golf': 'G',
    'h as in hotel': 'H', 'h as in hat': 'H',
    'i as in intel': 'I', 'i as in ice': 'I',
    'j as in just': 'J', 'j as in john': 'J',
    'k as in king': 'K', 'k as in kitty': 'K',
    'l as in love': 'L', 'l as in lima': 'L',
    'm as in mike': 'M', 'm as in moon': 'M',
    'n as in november': 'N', 'n as in nice': 'N',
    'o as in orange': 'O', 'o as in oscar': 'O',
    'p as in peter': 'P', 'p as in papa': 'P',
    'q as in queen': 'Q', 'q as in quincy': 'Q',
    'r as in rose': 'R', 'r as in romeo': 'R',
    's as in sam': 'S', 's as in sarah': 'S',
    't as in tom': 'T', 't as in tango': 'T',
    'u as in uncle': 'U', 'u as in uniform': 'U',
    'v as in victor': 'V', 'v as in van': 'V',
    'w as in willie': 'W', 'w as in william': 'W',
    'x as in xray': 'X', 'x as in xerxes': 'X',
    'y as in yankee': 'Y', 'y as in yes': 'Y',
    'z as in zebra': 'Z', 'z as in zulu': 'Z',
  };

  // Number mappings
  static const Map<String, String> _numbers = {
    'zero': '0', 'one': '1', 'two': '2', 'three': '3', 'four': '4',
    'five': '5', 'six': '6', 'seven': '7', 'eight': '8', 'nine': '9',
  };

  String _partialEmail = '';
  bool _isSpellingMode = false;

  /// Process a spoken chunk and add it to the email address
  String processSpokenChunk(String chunk) {
    if (chunk.isEmpty) return _partialEmail;

    final normalized = chunk.toLowerCase().trim();

    // Check for special commands
    if (normalized.contains('stop') ||
        normalized.contains('cancel') ||
        normalized.contains('help')) {
      return _partialEmail;
    }

    // Check for delete commands
    if (normalized.contains('delete') ||
        normalized.contains('remove') ||
        normalized.contains('backspace') ||
        normalized.contains('last')) {
      deleteLastCharacter();
      return _partialEmail;
    }

    // Check for restart commands
    if (normalized.contains('start over') ||
        normalized.contains('restart') ||
        normalized.contains('cancel email')) {
      restart();
      return _partialEmail;
    }

    // Check for dot symbol
    if (normalized.contains('dot')) {
      if (_partialEmail.isNotEmpty) {
        _partialEmail += '.';
      }
      return _partialEmail;
    }

    // Check for at symbol
    if (normalized.contains('at') ||
        normalized.contains('at symbol') ||
        normalized.contains('at sign')) {
      if (_partialEmail.isNotEmpty) {
        _partialEmail += '@';
        _isSpellingMode = true;
      }
      return _partialEmail;
    }

    // Check for underscore
    if (normalized.contains('underscore') || normalized.contains('under score')) {
      if (_partialEmail.isNotEmpty) {
        _partialEmail += '_';
      }
      return _partialEmail;
    }

    // Check for hyphen
    if (normalized.contains('hyphen') || normalized.contains('dash') || normalized.contains('minus')) {
      if (_partialEmail.isNotEmpty) {
        _partialEmail += '-';
      }
      return _partialEmail;
    }

    // Check for plus
    if (normalized.contains('plus') || normalized.contains('plus sign')) {
      if (_partialEmail.isNotEmpty) {
        _partialEmail += '+';
      }
      return _partialEmail;
    }

    // Check for numbers
    if (_numbers.containsKey(normalized)) {
      final digit = _numbers[normalized];
      if (digit != null) {
        _partialEmail += digit;
      }
      return _partialEmail;
    }

    // Check for NATO phonetic alphabet
    final ntoChar = _natoPhonetic[normalized];
    if (ntoChar != null) {
      _partialEmail += ntoChar;
      return _partialEmail;
    }

    // Check for letter as in phrases
    final letterMatch = _letterNames[normalized];
    if (letterMatch != null) {
      _partialEmail += letterMatch;
      return _partialEmail;
    }

    // Check for individual letters A-Z (not as words like "at")
    if (normalized.length == 1 &&
        normalized.codeUnitAt(0) >= 97 &&
        normalized.codeUnitAt(0) <= 122) {
      final letter = normalized.toUpperCase();
      // Don't add letters in domain mode without @
      if (!_isSpellingMode || _partialEmail.contains('@')) {
        _partialEmail += letter;
      }
      return _partialEmail;
    }

    return _partialEmail;
  }

  /// Get the current partial email address
  String getPartialAddress() {
    return _partialEmail;
  }

  /// Delete the last character from the email
  void deleteLastCharacter() {
    if (_partialEmail.isNotEmpty) {
      _partialEmail = _partialEmail.substring(0, _partialEmail.length - 1);
      // Reset domain mode if we removed @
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

    final localPart = email.substring(0, atIndex);
    final domain = email.substring(atIndex + 1);

    if (localPart.isEmpty) return false;
    if (domain.isEmpty) return false;

    // Check local part
    if (localPart.startsWith('.') || localPart.endsWith('.')) return false;
    if (localPart.contains('..')) return false;

    // Check domain
    final domainParts = domain.split('.');
    if (domainParts.length < 2) return false;

    final tld = domainParts.last;
    if (tld.length < 2 || tld.length > 6) return false;
    if (!RegExp(r'^[a-zA-Z]+$').hasMatch(tld)) return false;

    return true;
  }

  /// Read back the email address in a spoken-friendly format
  String readBackAddress() {
    if (_partialEmail.isEmpty) {
      return 'No email address has been entered';
    }

    final buffer = StringBuffer();
    buffer.write('The email address is: ');

    if (_partialEmail.contains('@')) {
      final parts = _partialEmail.split('@');
      final localPart = parts[0];
      final domain = parts[1];

      // Read local part character by character
      for (int i = 0; i < localPart.length; i++) {
        final char = localPart[i];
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
          final numNames = ['zero', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'nine'];
          final num = int.parse(char);
          buffer.write(numNames[num]);
        } else {
          buffer.write('$char');
        }
      }

      buffer.write(', at, ');

      // Read domain
      final domainChars = domain.split('');
      for (int i = 0; i < domainChars.length; i++) {
        final char = domainChars[i];
        if (i > 0) buffer.write(' ');
        if (char == '.') {
          buffer.write('dot');
        } else if (char == '_') {
          buffer.write('underscore');
        } else if (char == '-') {
          buffer.write('hyphen');
        } else {
          buffer.write('$char');
        }
      }
    } else {
      // No @ yet - treat as local part only
      for (int i = 0; i < _partialEmail.length; i++) {
        final char = _partialEmail[i];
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
          final numNames = ['zero', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'nine'];
          final num = int.parse(char);
          buffer.write(numNames[num]);
        } else {
          buffer.write('$char');
        }
      }
    }

    buffer.write('. Say confirm, correct, or delete.');
    return buffer.toString();
  }

  /// Check if current email is complete (has @)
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