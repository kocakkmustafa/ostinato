// OST-080 PR-2: the copy of the "exercises you found tricky" card (ear
// course). Seven strings in 14 languages. The card only restates the learner's
// own recent first-try results from this device: no promise, no diagnosis,
// no number written by hand (counts come from placeholders). Whether and
// where the card shows is the interface owner's (OST-080 hand-over note).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_message_ids.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/course/ear_weak_points_copy.dart';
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

final RegExp _placeholder = RegExp(r'\{(v\d+)\}');

Set<String> _names(String text) =>
    _placeholder.allMatches(text).map((m) => m[1]!).toSet();

String _withoutPlaceholders(String text) => text.replaceAll(_placeholder, '');

void main() {
  test('seven pairs, no duplicates, in the documented order', () {
    expect(EarWeakPointsCopy.all, <UiCopy>[
      EarWeakPointsCopy.title,
      EarWeakPointsCopy.row,
      EarWeakPointsCopy.action,
      EarWeakPointsCopy.note,
      EarWeakPointsCopy.actionLabel,
      // O2-087-T2: what became of the list's file.
      EarWeakPointsCopy.listNewerVersion,
      EarWeakPointsCopy.listDamaged,
    ]);
    expect(EarWeakPointsCopy.all.toSet(), hasLength(7));
  });

  final expectedPlaceholders = <UiCopy, Set<String>>{
    EarWeakPointsCopy.title: <String>{},
    // {v0} lesson title, {v1} first tries right, {v2} first tries counted.
    EarWeakPointsCopy.row: <String>{'v0', 'v1', 'v2'},
    EarWeakPointsCopy.action: <String>{},
    EarWeakPointsCopy.note: <String>{},
    EarWeakPointsCopy.actionLabel: <String>{'v0'},
    EarWeakPointsCopy.listNewerVersion: <String>{},
    EarWeakPointsCopy.listDamaged: <String>{},
  };

  for (final tag in supportedLanguageTags) {
    group(tag, () {
      test('all seven strings exist in the catalog', () {
        for (final pair in EarWeakPointsCopy.all) {
          expect(_shown(tag, pair).trim(), isNotEmpty);
        }
      });

      test('placeholders are exactly the documented ones', () {
        for (final entry in expectedPlaceholders.entries) {
          final text = _shown(tag, entry.key);
          expect(_names(text), entry.value, reason: '$tag: "$text"');
        }
      });

      test('no number or percent written by hand', () {
        for (final pair in EarWeakPointsCopy.all) {
          final text = _withoutPlaceholders(_shown(tag, pair));
          expect(
            RegExp(r'[0-9０-９٠-٩०-९%％]').hasMatch(text),
            isFalse,
            reason: '$tag: "$text"',
          );
        }
      });

      if (tag == 'ar') {
        test('Arabic: no Latin letters or notation outside placeholders', () {
          for (final pair in EarWeakPointsCopy.all) {
            final text = _withoutPlaceholders(_shown('ar', pair));
            expect(
              RegExp('[A-Za-z♩→↔]').hasMatch(text),
              isFalse,
              reason: 'ar: "$text" needs direction isolation (OST-096)',
            );
          }
        });
      }

      if (tag == 'fr') {
        test('French: a colon is preceded by a no-break space', () {
          for (final pair in EarWeakPointsCopy.all) {
            final text = _shown('fr', pair);
            expect(
              RegExp(r'[^ ]:').hasMatch(text),
              isFalse,
              reason: 'fr: "$text" needs U+00A0 before the colon',
            );
          }
        });
      }
    });
  }

  test('English and Turkish promise and diagnose nothing', () {
    final banned = RegExp(
      r'\bweak|\bfail|guarantee|\bexpert|\bsoon\b|improv|diagnos|'
      r'zayıf|başarısız|garanti|uzman|yakında|geliş|teşhis',
      caseSensitive: false,
    );
    for (final (en, tr) in EarWeakPointsCopy.all) {
      expect(banned.hasMatch(en), isFalse, reason: en);
      expect(banned.hasMatch(tr), isFalse, reason: tr);
    }
  });

  test('English and Turkish name no account, cloud or sync', () {
    final banned = RegExp(
      r'account|cloud|sync|server|hesab|bulut|eşitle|sunucu',
      caseSensitive: false,
    );
    for (final (en, tr) in EarWeakPointsCopy.all) {
      expect(banned.hasMatch(en), isFalse, reason: en);
      expect(banned.hasMatch(tr), isFalse, reason: tr);
    }
  });

  test('the footnote says the data stays on this device', () {
    expect(EarWeakPointsCopy.note.$1.toLowerCase(), contains('this device'));
    expect(EarWeakPointsCopy.note.$2.toLowerCase(), contains('bu cihaz'));
  });
}
