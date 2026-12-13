// OST-148 (karar H-12 c): the first-minutes screen hands over to the stage
// home when `ostinatoStageHomeEnabled` is on and to the library otherwise, so
// no sentence of it may name "the library". And it must not promise a
// duration the starter lesson's data does not support (`minutes` is 8 for
// gtr-s1-m01-01).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_message_ids.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/first_minutes/first_minutes_copy.dart';
import 'package:ostinato/app/ui_copy.dart';

/// The word for "library" in each shipped language (lower case).
final Map<String, RegExp> _library = {
  'en': RegExp('library'),
  'tr': RegExp('kütüphane'),
  'ar': RegExp('مكتبة|المكتبة'),
  'de': RegExp('bibliothek'),
  'es-419': RegExp('biblioteca'),
  'fr': RegExp('bibliothèque'),
  'hi': RegExp('लाइब्रेरी'),
  'id': RegExp('perpustakaan'),
  'it': RegExp('libreria'),
  'ja': RegExp('ライブラリ'),
  'ko': RegExp('라이브러리'),
  'pl': RegExp('bibliotek'),
  'pt-BR': RegExp('biblioteca'),
  'zh-Hans': RegExp('资料库|课程库'),
};

Map<String, dynamic> _catalog(String tag) =>
    (jsonDecode(File('assets/l10n/$tag.json').readAsStringSync())
            as Map<String, dynamic>)['messages']
        as Map<String, dynamic>;

/// [pair] as shown in [tag]: the source pair itself in en/tr, else the
/// catalog entry under the pair's id (null = missing).
String? _shown(String tag, UiCopy pair) {
  if (tag == 'en') return pair.$1;
  if (tag == 'tr') return pair.$2;
  final id = appMessageIds[pair];
  return id == null ? null : _catalog(tag)[id] as String?;
}

void main() {
  test('every language is covered by the library word table', () {
    expect(_library.keys.toSet(), supportedLanguageTags.toSet());
  });

  for (final tag in supportedLanguageTags) {
    test('$tag: no first-minutes sentence says "the library"', () {
      for (final pair in FirstMinutesCopy.all) {
        final text = _shown(tag, pair);
        expect(text, isNotNull, reason: '$tag ${pair.$1}');
        expect(
          _library[tag]!.hasMatch(text!.toLowerCase()),
          isFalse,
          reason: '$tag: "$text" names the library',
        );
      }
    });

    test('$tag: the next-step card promises no duration', () {
      for (final pair in [
        FirstMinutesCopy.nextTitle,
        FirstMinutesCopy.nextBody,
      ]) {
        final text = _shown(tag, pair)!;
        expect(
          RegExp(r'[0-9０-９٠-٩०-९]').hasMatch(text),
          isFalse,
          reason: '$tag: "$text" carries a number',
        );
      }
    });
  }

  test('the next-step card names no duration (source pairs)', () {
    final text = [
      FirstMinutesCopy.nextTitle.$1,
      FirstMinutesCopy.nextBody.$1,
    ].join(' ').toLowerCase();
    final textTr = [
      FirstMinutesCopy.nextTitle.$2,
      FirstMinutesCopy.nextBody.$2,
    ].join(' ').toLowerCase();
    expect(text, isNot(contains('minute')));
    expect(text, isNot(contains('five')));
    expect(textTr, isNot(contains('dakika')));
    expect(textTr, isNot(contains('beş')));
  });

  test('the starter lesson is longer than the old five-minute promise', () {
    // The stage opens a new learner on the first measured guitar lesson; if
    // this ever drops to 5 minutes the sentence may come back (OST-148).
    final lesson =
        jsonDecode(File('content/v1/gtr/gtr-s1-m01-01.json').readAsStringSync())
            as Map<String, dynamic>;
    expect(lesson['minutes'] as int, greaterThan(5));
  });

  test('the old library pairs are gone from the table and the catalogs', () {
    const stale = <UiCopy>[
      ('Skip to the library', 'Kütüphaneye geç'),
      // ('Open the library', 'Kütüphaneyi aç') stays: the onboarding screen
      // (the interface owner's) still uses it on its last page.
      (
        'Go straight to the library and the lessons.',
        'Doğrudan kütüphaneye ve derslere git.',
      ),
      ('Next five minutes', 'Sonraki beş dakika'),
      (
        'Open the library and try the starter lesson. It takes about five minutes.',
        'Kütüphaneyi aç ve başlangıç dersini dene. Yaklaşık beş dakika sürer.',
      ),
      (
        'Microphone permission granted. The clapping lessons in Ear training use it; open the library to find them.',
        'Mikrofon izni verildi. Kulak eğitimindeki alkış dersleri onu kullanır; bulmak için kütüphaneyi aç.',
      ),
    ];
    for (final pair in stale) {
      expect(appMessageIds.containsKey(pair), isFalse, reason: pair.$1);
    }
  });
}
