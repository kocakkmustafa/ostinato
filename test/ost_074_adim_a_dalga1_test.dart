import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_translation_catalog.dart';

import 'support/l10n_union.dart';

/// OST-074 camera step A, wave 1: two lesson sentences promised something the
/// camera screens do not do.
///  - gtr-s1-m01-02 task: no guitar-angle hint exists (the screen hints only
///    about the upper body lean).
///  - gtr-s1-m01-03 errors: the mirror gives no hint and reads no frame, so
///    "Hint: wrist bent sharply." and "I can't see." are replaced by what the
///    learner sees in the mirror.
Map<String, dynamic> _lesson(String id) =>
    jsonDecode(File('content/v1/gtr/$id.json').readAsStringSync())
        as Map<String, dynamic>;

void main() {
  // old id -> new id (sha256(en NUL tr), first 16 hex digits)
  const swapped = <String, String>{
    'fa8077c07c53b43b': '0daee48f0f87b794', // m01-02 task
    '4cdcb599c3a31448': 'e158528dd1c11b4a', // m01-03 error "Hint: wrist ..."
  };
  const addedOnly =
      'd4b111567443e57f'; // m01-03 "the hands are out of the frame"

  group('lesson sources', () {
    test('gtr-s1-m01-02 task names no guitar-angle hint', () {
      final task = (_lesson('gtr-s1-m01-02')['practice'] as Map)['task'] as Map;
      expect(task['en'], isNot(contains('guitar angle')));
      expect(task['tr'], isNot(contains('gitar açısı')));
      expect(task['en'], contains('hint about your upper body, then tick'));
    });

    test('gtr-s1-m01-03 errors promise no hint and no "I can\'t see"', () {
      final errors = (_lesson('gtr-s1-m01-03')['commonErrors'] as List)
          .map((e) => (e as Map)['error'] as Map)
          .toList();
      for (final e in errors) {
        expect(e['en'], isNot(startsWith('Hint:')), reason: '${e['en']}');
        expect(e['tr'], isNot(startsWith('İpucu:')), reason: '${e['tr']}');
        expect(e['en'], isNot("I can't see."), reason: '${e['en']}');
      }
      final en = errors.map((e) => e['en']).toList();
      expect(en, contains('In the mirror: wrist bent sharply.'));
      expect(en, contains('In the mirror: the hands are out of the frame.'));
    });
  });

  group('message catalogs (14 languages)', () {
    for (final tag in supportedLanguageTags) {
      test('$tag has the new ids and none of the replaced old ones', () {
        final messages = l10nMessages(tag);
        for (final e in swapped.entries) {
          expect(messages.containsKey(e.key), isFalse, reason: '$tag ${e.key}');
          expect(messages[e.value], isA<String>(), reason: '$tag ${e.value}');
        }
        expect(messages[addedOnly], isA<String>(), reason: '$tag $addedOnly');
      });
    }

    test('en and tr catalogs carry the new source sentences', () {
      expect(
        l10nMessages('en')['0daee48f0f87b794'],
        'Sit with the guitar in view of the camera and hold the position for '
        '60 seconds. Follow any hint about your upper body, then tick the '
        'checklist.',
      );
      expect(
        l10nMessages('en')['e158528dd1c11b4a'],
        'In the mirror: wrist bent sharply.',
      );
      expect(l10nMessages('tr')[addedOnly], 'Aynada: eller kadrajın dışında.');
    });
  });
}
