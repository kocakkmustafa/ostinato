// O2-115: the three store fields of a release that stand outside the listing
// files (App Store What's New, Google Play What's new, Google Play title), in
// 14 languages, in `docs/store/WHATS-NEW-2.0.md`.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_message_ids.dart';
import 'package:ostinato/app/course/ear_weak_points_copy.dart';
import 'package:ostinato/app/ostinato_release_policy.dart';
import 'package:ostinato/app/stage/stage_copy.dart';
import 'package:ostinato/app/ui_copy.dart';

const int _playWhatsNewLimit = 500;
const int _appStoreWhatsNewLimit = 4000;
const int _playTitleLimit = 30;

/// Tag → the word in the heading of its text, in the order of the file.
const Map<String, String> _headings = <String, String>{
  'en': 'English',
  'tr': 'Türkçe',
  'ar': 'العربية',
  'de': 'Deutsch',
  'es-419': 'Español',
  'fr': 'Français',
  'hi': 'हिन्दी',
  'id': 'Bahasa Indonesia',
  'it': 'Italiano',
  'ja': '日本語',
  'ko': '한국어',
  'pl': 'Polski',
  'pt-BR': 'Português',
  'zh-Hans': '简体中文',
};

/// Camera, piano, voice as a course, and sync, in each language.
const Map<String, String> _closedWords = <String, String>{
  'en': r'camera|piano|voice|vocal|singing|sync',
  'tr': r'kamera|piyano|vokal|şan |eşitle',
  'ar': r'كاميرا|بيانو|غناء|مزامنة',
  'de': r'kamera|klavier|gesang|stimme\b|synchron',
  'es-419': r'cámara|piano|voz|canto|sincroniz',
  'fr': r'caméra|piano|voix|chant|synchronis',
  'hi': r'कैमर|पियानो|गायन|सिंक',
  'id': r'kamera|piano|vokal|sinkron',
  'it': r'fotocamera|pianoforte|voce|canto|sincronizz',
  'ja': r'カメラ|ピアノ|ボーカル|歌|同期',
  'ko': r'카메라|피아노|보컬|노래|동기화',
  'pl': r'kamer|aparat|fortepian|pianin|śpiew|synchroniz',
  'pt-BR': r'câmera|piano|voz|canto|sincroniz',
  'zh-Hans': r'相机|摄像头|钢琴|声乐|人声|同步',
};

const UiCopy _help = ('Help and feedback', 'Yardım ve geri bildirim');

final String _file = File('docs/store/WHATS-NEW-2.0.md').readAsStringSync();

/// The texts in the order of the file: (heading line, text).
final List<(String, String)> _blocks = <(String, String)>[
  for (final m in RegExp(
    r'^## (.+)\n\n```\n([\s\S]*?)\n```$',
    multiLine: true,
  ).allMatches(_file))
    (m.group(1)!, m.group(2)!),
];

String _text(String tag) => _blocks[_headings.keys.toList().indexOf(tag)].$2;

String _appText(String tag, UiCopy copy) {
  if (tag == 'en') return copy.$1;
  if (tag == 'tr') return copy.$2;
  final catalog =
      (jsonDecode(File('assets/l10n/$tag.json').readAsStringSync())
              as Map<String, dynamic>)['messages']
          as Map<String, dynamic>;
  return catalog[appMessageIds[copy]!] as String;
}

String _listingName(String tag) {
  final name = switch (tag) {
    'en' => 'listing.json',
    'tr' => 'listing.tr-TR.json',
    _ => 'listing.$tag.json',
  };
  final listing =
      jsonDecode(File('docs/store/$name').readAsStringSync())
          as Map<String, dynamic>;
  return (listing['appStore'] as Map<String, dynamic>)['name'] as String;
}

void main() {
  test('one text for each of the 14 languages, in the known order', () {
    expect(_blocks.length, 14);
    var i = 0;
    for (final word in _headings.values) {
      expect(_blocks[i++].$1, startsWith(word));
    }
  });

  for (final tag in _headings.keys) {
    group(tag, () {
      test('What\'s New fits both stores', () {
        final text = _text(tag);
        expect(text.trim(), text);
        expect(text.length, lessThanOrEqualTo(_playWhatsNewLimit));
        expect(text.length, lessThanOrEqualTo(_appStoreWhatsNewLimit));
        expect('\n• '.allMatches(text).length, 5, reason: 'five points');
      });

      test('the quoted buttons are the app\'s own texts', () {
        for (final copy in <UiCopy>[
          StageCopy.play,
          EarWeakPointsCopy.action,
          _help,
        ]) {
          final label = RegExp.escape(_appText(tag, copy));
          expect(
            RegExp('["\'„“«「]\\s?$label\\s?["\'“”»」]').hasMatch(_text(tag)),
            isTrue,
            reason: '$tag: ${copy.$1} = $label',
          );
        }
      });

      test('no lesson number: only "2.0" and "level 1"', () {
        expect(
          RegExp(r'\d+(\.\d+)?').allMatches(_text(tag)).map((m) => m.group(0)),
          <String>['2.0', '1'],
        );
      });

      test('names nothing that is closed in this version', () {
        final hit = RegExp(
          _closedWords[tag]!,
          caseSensitive: false,
        ).firstMatch(_text(tag));
        expect(hit?.group(0), isNull);
      });

      test('the Google Play title is the App Store name and fits', () {
        final name = _listingName(tag);
        expect(name.length, lessThanOrEqualTo(_playTitleLimit));
        expect(_file, contains('\n| $tag | $name |\n'));
      });
    });
  }

  test('what the closed words stand for is still closed', () {
    // When one of these opens, the texts are written again and its words leave
    // the list above.
    expect(ostinatoCameraLessonsOpen, isFalse);
    expect(ostinatoCameraPracticeAvailable, isFalse);
    expect(ostinatoProgressSyncAvailable, isFalse);
    expect(ostinatoOpenInstruments, <String>{'guitar'});
  });
}
