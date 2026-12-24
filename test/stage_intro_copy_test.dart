// OST-148 (karar H-12 c): the one-time explanation for a learner who updates
// from 1.0.2 and finds the stage home instead of the library. The copy only
// names what the stage really shows (`StageCopy` labels) and promises nothing.
// Whether and when it shows is the interface owner's (OST-149 hand-over note).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_message_ids.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/first_minutes/first_minutes_copy.dart';
import 'package:ostinato/app/screens/v1_home_copy.dart';
import 'package:ostinato/app/stage/stage_copy.dart';
import 'package:ostinato/app/ui_copy.dart';

Map<String, dynamic> _catalog(String tag) =>
    (jsonDecode(File('assets/l10n/$tag.json').readAsStringSync())
            as Map<String, dynamic>)['messages']
        as Map<String, dynamic>;

String _shown(String tag, UiCopy pair) {
  if (tag == 'en') return pair.$1;
  if (tag == 'tr') return pair.$2;
  final id = appMessageIds[pair];
  expect(id, isNotNull, reason: 'no id for ${pair.$1}');
  final text = _catalog(tag)[id];
  expect(text, isA<String>(), reason: '$tag is missing ${pair.$1}');
  return text as String;
}

/// A label wrapped in the language's quotation marks (a no-break space may
/// sit inside French guillemets).
bool _quoted(String text, String label) {
  final l = RegExp.escape(label);
  return RegExp(
    '[“„«「"]\\s*$l\\s*[”“»」"]',
    caseSensitive: false,
  ).hasMatch(text);
}

void main() {
  test('three pairs, no duplicates', () {
    expect(StageIntroCopy.all, <UiCopy>[
      StageIntroCopy.title,
      StageIntroCopy.body,
      StageIntroCopy.dismiss,
    ]);
    expect(StageIntroCopy.all.toSet(), hasLength(3));
  });

  for (final tag in supportedLanguageTags) {
    group(tag, () {
      test('all three sentences exist in the catalog', () {
        for (final pair in StageIntroCopy.all) {
          expect(_shown(tag, pair).trim(), isNotEmpty);
        }
      });

      test('the four button names match the stage labels exactly', () {
        final body = _shown(tag, StageIntroCopy.body);
        for (final label in [
          StageCopy.play,
          StageCopy.handleOther,
          StageCopy.handlePath,
          StageCopy.tools,
        ]) {
          final name = _shown(tag, label);
          expect(
            _quoted(body, name),
            isTrue,
            reason: '$tag: "$body" must quote the button "$name"',
          );
        }
        // Metronome and loop are named without quotes, in the catalog's words.
        final lower = body.toLowerCase();
        for (final label in [StageCopy.metronome, StageCopy.loop]) {
          expect(
            lower.contains(_shown(tag, label).toLowerCase()),
            isTrue,
            reason: '$tag: "$body" names ${label.$1}',
          );
        }
      });

      test('says where ear training is, in the words of its card', () {
        expect(
          _shown(tag, StageIntroCopy.body).toLowerCase(),
          contains(_shown(tag, V1HomeCopy.earCardTitle).toLowerCase()),
        );
      });

      test('promises nothing: no number, percent, soon or expert', () {
        for (final pair in StageIntroCopy.all) {
          final text = _shown(tag, pair);
          expect(
            RegExp(r'[0-9０-９٠-٩०-९%％]').hasMatch(text),
            isFalse,
            reason: '$tag: "$text"',
          );
        }
      });

      if (tag == 'ar') {
        test('Arabic: no Latin letters, digits or notation to isolate', () {
          for (final pair in StageIntroCopy.all) {
            final text = _shown('ar', pair);
            expect(
              RegExp('[A-Za-z0-9♩→↔]').hasMatch(text),
              isFalse,
              reason: 'ar: "$text" needs direction isolation (OST-096)',
            );
          }
        });
      }
    });
  }

  test('English and Turkish sources promise nothing', () {
    final banned = RegExp(
      r'\bsoon\b|\bexpert|\bcoming\b|yakında|uzman|\bwrong\b|yanlış',
      caseSensitive: false,
    );
    for (final (en, tr) in StageIntroCopy.all) {
      expect(banned.hasMatch(en), isFalse, reason: en);
      expect(banned.hasMatch(tr), isFalse, reason: tr);
    }
  });

  test('does not promise the lesson the learner continues', () {
    // The stage reads the guitar course only (O2-116).
    final (en, tr) = StageIntroCopy.body;
    expect(en, contains('a guitar lesson'));
    expect(en.toLowerCase(), isNot(contains('continue')));
    expect(tr, contains('bir gitar dersi'));
    expect(tr.toLowerCase(), isNot(contains('devam')));
  });

  test('names no "library" (the stage has none)', () {
    for (final (en, tr) in StageIntroCopy.all) {
      expect(en.toLowerCase(), isNot(contains('library')));
      expect(tr.toLowerCase(), isNot(contains('kütüphane')));
    }
  });
}
