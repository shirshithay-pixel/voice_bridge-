// ignore_for_file: dangling_library_doc_comments
/// Unit tests for the EmailSpellingEngine
import 'package:flutter_test/flutter_test.dart';
import 'package:voice_first_assistant/features/email/email_spelling_engine.dart';

void main() {
  late EmailSpellingEngine engine;

  setUp(() {
    engine = EmailSpellingEngine();
  });

  group('NATO Phonetic Alphabet', () {
    test('maps alpha to A', () {
      expect(engine.processSpokenChunk('alpha'), 'A');
    });

    test('maps bravo to B', () {
      expect(engine.processSpokenChunk('bravo'), 'B');
    });

    test('maps zulu to Z', () {
      expect(engine.processSpokenChunk('zulu'), 'Z');
    });

    test('maps all 26 letters', () {
      final mappings = [
        ('alpha', 'A'), ('bravo', 'B'), ('charlie', 'C'), ('delta', 'D'),
        ('echo', 'E'), ('foxtrot', 'F'), ('golf', 'G'), ('hotel', 'H'),
        ('india', 'I'), ('juliet', 'J'), ('kilo', 'K'), ('lima', 'L'),
        ('mike', 'M'), ('november', 'N'), ('oscar', 'O'), ('papa', 'P'),
        ('quebec', 'Q'), ('romeo', 'R'), ('sierra', 'S'), ('tango', 'T'),
        ('uniform', 'U'), ('victor', 'V'), ('whiskey', 'W'), ('xray', 'X'),
        ('yankee', 'Y'), ('zulu', 'Z'),
      ];
      for (final (input, expected) in mappings) {
        engine.restart();
        final result = engine.processSpokenChunk(input);
        expect(result, expected);
      }
    });
  });

  group('Number Recognition', () {
    test('maps zero to 0', () {
      expect(engine.processSpokenChunk('zero'), '0');
    });

    test('maps nine to 9', () {
      expect(engine.processSpokenChunk('nine'), '9');
    });

    test('builds multi-digit numbers', () {
      engine.restart();
      engine.processSpokenChunk('one');
      engine.processSpokenChunk('two');
      engine.processSpokenChunk('three');
      expect(engine.getPartialAddress(), '123');
    });
  });

  group('Symbol Recognition', () {
    test('maps dot to period', () {
      engine.restart();
      engine.processSpokenChunk('alpha');
      expect(engine.processSpokenChunk('dot'), 'A.');
    });

    test('maps at to @', () {
      engine.restart();
      engine.processSpokenChunk('alpha');
      expect(engine.processSpokenChunk('at'), 'A@');
    });

    test('maps underscore', () {
      engine.restart();
      engine.processSpokenChunk('alpha');
      expect(engine.processSpokenChunk('underscore'), 'A_');
    });

    test('maps hyphen', () {
      engine.restart();
      engine.processSpokenChunk('alpha');
      expect(engine.processSpokenChunk('hyphen'), 'A-');
    });

    test('maps plus', () {
      engine.restart();
      engine.processSpokenChunk('alpha');
      expect(engine.processSpokenChunk('plus'), 'A+');
    });
  });

  group('Chunked Email Input', () {
    test('rahul@gmail.com', () {
      engine.restart();
      engine.processSpokenChunk('r');
      engine.processSpokenChunk('a');
      engine.processSpokenChunk('h');
      engine.processSpokenChunk('u');
      engine.processSpokenChunk('l');
      engine.processSpokenChunk('at');
      engine.processSpokenChunk('g');
      engine.processSpokenChunk('m');
      engine.processSpokenChunk('a');
      engine.processSpokenChunk('i');
      engine.processSpokenChunk('l');
      engine.processSpokenChunk('dot');
      engine.processSpokenChunk('c');
      engine.processSpokenChunk('o');
      engine.processSpokenChunk('m');
      expect(engine.getPartialAddress(), 'RAHUL@GMAIL.COM');
    });

    test('john_smith@yahoo.com', () {
      engine.restart();
      engine.processSpokenChunk('j');
      engine.processSpokenChunk('o');
      engine.processSpokenChunk('h');
      engine.processSpokenChunk('n');
      engine.processSpokenChunk('underscore');
      engine.processSpokenChunk('s');
      engine.processSpokenChunk('m');
      engine.processSpokenChunk('i');
      engine.processSpokenChunk('t');
      engine.processSpokenChunk('h');
      engine.processSpokenChunk('at');
      engine.processSpokenChunk('y');
      engine.processSpokenChunk('a');
      engine.processSpokenChunk('h');
      engine.processSpokenChunk('o');
      engine.processSpokenChunk('o');
      engine.processSpokenChunk('dot');
      engine.processSpokenChunk('c');
      engine.processSpokenChunk('o');
      engine.processSpokenChunk('m');
      expect(engine.getPartialAddress(), 'JOHN_SMITH@YAHOO.COM');
    });
  });

  group('Character Deletion', () {
    test('deletes last character', () {
      engine.restart();
      engine.processSpokenChunk('a');
      engine.processSpokenChunk('b');
      engine.processSpokenChunk('c');
      engine.deleteLastCharacter();
      expect(engine.getPartialAddress(), 'AB');
    });

    test('delete on empty does nothing', () {
      engine.restart();
      engine.deleteLastCharacter();
      expect(engine.getPartialAddress(), '');
    });
  });

  group('Restart', () {
    test('clears all email data', () {
      engine.restart();
      engine.processSpokenChunk('a');
      engine.processSpokenChunk('at');
      engine.processSpokenChunk('c');
      engine.processSpokenChunk('o');
      engine.processSpokenChunk('m');
      engine.restart();
      expect(engine.getPartialAddress(), '');
    });
  });

  group('Email Validation', () {
    test('valid email format', () {
      expect(engine.validateEmail('user@gmail.com'), true);
    });

    test('email with plus', () {
      expect(engine.validateEmail('user+tag@gmail.com'), true);
    });

    test('invalid no at symbol', () {
      expect(engine.validateEmail('usergmail.com'), false);
    });

    test('invalid empty email', () {
      expect(engine.validateEmail(''), false);
    });

    test('invalid leading dot', () {
      expect(engine.validateEmail('.user@gmail.com'), false);
    });

    test('invalid consecutive dots', () {
      expect(engine.validateEmail('user..name@gmail.com'), false);
    });

    test('invalid no TLD', () {
      expect(engine.validateEmail('user@gmail'), false);
    });
  });

  group('Readback', () {
    test('read back email address', () {
      engine.restart();
      engine.processSpokenChunk('r');
      engine.processSpokenChunk('a');
      engine.processSpokenChunk('h');
      engine.processSpokenChunk('u');
      engine.processSpokenChunk('l');
      engine.processSpokenChunk('at');
      engine.processSpokenChunk('g');
      engine.processSpokenChunk('m');
      engine.processSpokenChunk('a');
      engine.processSpokenChunk('i');
      engine.processSpokenChunk('l');
      engine.processSpokenChunk('dot');
      engine.processSpokenChunk('c');
      engine.processSpokenChunk('o');
      engine.processSpokenChunk('m');
      final readback = engine.readBackAddress();
      expect(readback, contains('R A H U L'));
      expect(readback, contains('at'));
      expect(readback, contains('G M A I L'));
      expect(readback, contains('dot'));
      expect(readback, contains('C O M'));
      expect(readback, contains('Say confirm, correct, or delete.'));
    });

    test('read back empty', () {
      final readback = engine.readBackAddress();
      expect(readback, contains('No email address'));
    });
  });

  group('Multi-Token Phrases and Providers', () {
    test('parses multi-word spelling with provider', () {
      engine.restart();
      engine.processSpokenChunk('r a h u l at gmail dot com');
      expect(engine.getPartialAddress(), 'RAHUL@GMAIL.COM');
      expect(engine.getFormattedEmail(), 'rahul@gmail.com');
    });

    test('parses direct email from STT', () {
      engine.restart();
      engine.processSpokenChunk('alice.bob@outlook.com');
      expect(engine.getFormattedEmail(), 'alice.bob@outlook.com');
      expect(engine.validateEmail(engine.getFormattedEmail()), isTrue);
    });

    test('expands common provider after at sign', () {
      engine.restart();
      engine.processSpokenChunk('j o h n at yahoo');
      expect(engine.getFormattedEmail(), 'john@yahoo.com');
    });

    test('does not match at inside words like cat', () {
      engine.restart();
      engine.processSpokenChunk('c as in cat');
      expect(engine.getPartialAddress(), 'C');
    });
  });

  group('ContactNameSpellingEngine', () {
    test('reconstructs contact name from letters, NATO words, and space', () {
      final nameEngine = ContactNameSpellingEngine();
      nameEngine.processSpokenChunk('k');
      nameEngine.processSpokenChunk('alpha');
      nameEngine.processSpokenChunk('romeo');
      nameEngine.processSpokenChunk('t');
      nameEngine.processSpokenChunk('space');
      nameEngine.processSpokenChunk('r a o');
      expect(nameEngine.getSpelledName(), 'KART RAO');

      nameEngine.restart();
      nameEngine.processSpokenChunk('p r i y a');
      expect(nameEngine.getSpelledName(), 'PRIYA');
      expect(ContactNameSpellingEngine.looksLikeSpelledName('p r i y a'), isTrue);
      expect(ContactNameSpellingEngine.looksLikeSpelledName('Priya'), isFalse);
    });
  });
}