// OST-195 (decision H-19, addendum 2): the in-app course sentence says
// "N lessons and M level tests", in all 14 languages, with the numbers handed
// in by the caller (derived from the loaded catalogue, never typed into a
// string) and never the old "all {n} lessons" claim (the catalogue length
// counts the level tests, so it said 240 and 50).
import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_course_copy.dart';

import 'support/course_file_counts.dart';

const _tags = [
  'ar', 'de', 'en', 'es-419', 'fr', 'hi', 'id', //
  'it', 'ja', 'ko', 'pl', 'pt-BR', 'tr', 'zh-Hans',
];

Locale _locale(String tag) {
  final parts = tag.split('-');
  return parts.length == 1
      ? Locale(parts[0])
      : tag == 'zh-Hans'
      ? Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hans')
      : Locale(parts[0], parts[1]);
}

AppTranslations _catalog(String tag) => AppTranslations.fromJson(
  _locale(tag),
  jsonDecode(File('assets/l10n/$tag.json').readAsStringSync()),
);

/// [number] as a whole number in [text] (5 is not found inside 235).
Matcher _hasNumber(String number) => contains(
  RegExp('(?<!\\p{N})${RegExp.escape(number)}(?!\\p{N})', unicode: true),
);

void main() {
  const copies = {'gtr': V1CourseCopy.intro, 'ear': V1CourseCopy.earIntro};

  test('both source sentences take lesson and level-test counts', () {
    for (final entry in copies.entries) {
      final (en, tr) = entry.value;
      for (final text in [en, tr]) {
        expect(text, contains('{v0}'), reason: '${entry.key}: $text');
        expect(text, contains('{v1}'), reason: '${entry.key}: $text');
      }
      expect(en, isNot(contains('All {v0}')), reason: entry.key);
      expect(tr, isNot(contains('tamamı')), reason: entry.key);
    }
  });

  for (final tag in _tags) {
    test(
      '$tag: the sentence names lessons and level tests, from the files',
      () {
        final catalog = _catalog(tag);
        final format = NumberFormat.decimalPattern(
          intlLocaleName(_locale(tag)),
        );
        for (final entry in copies.entries) {
          final counts = courseFileCounts(entry.key);
          final (en, tr) = entry.value;
          final text = catalog.text(
            en,
            tr,
            values: {'v0': counts.lessons, 'v1': counts.tests},
          );
          expect(
            text,
            _hasNumber(format.format(counts.lessons)),
            reason: '$tag ${entry.key}: lessons missing in "$text"',
          );
          expect(
            text,
            _hasNumber(format.format(counts.tests)),
            reason: '$tag ${entry.key}: tests missing in "$text"',
          );
          // Not the unsubstituted template, and never the old wrong totals.
          expect(text, isNot(contains('{v')), reason: '$tag ${entry.key}');
          final total = format.format(counts.lessons + counts.tests);
          expect(
            text,
            isNot(_hasNumber(total)),
            reason: '$tag ${entry.key}: the summed total must not be written',
          );
          // The pair must be in the catalogue: a missing id would fall back to
          // English outside Turkish and English.
          if (tag != 'en' && tag != 'tr') {
            expect(
              text,
              isNot(
                en
                    .replaceAll('{v0}', '${counts.lessons}')
                    .replaceAll('{v1}', '${counts.tests}'),
              ),
              reason: '$tag ${entry.key}: still the English fallback',
            );
          }
        }
      },
    );
  }
}
