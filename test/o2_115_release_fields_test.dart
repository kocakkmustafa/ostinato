// O2-115: the three store fields of a release that stand outside the listing
// files (App Store What's New, Google Play What's new, Google Play title), in
// 14 languages, in `docs/store/WHATS-NEW-2.0.md`.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_message_ids.dart';
import 'package:ostinato/app/course/ear_weak_points_copy.dart';
import 'package:ostinato/app/ostinato_release_policy.dart';
import 'package:ostinato/app/practice/camera/camera_lesson.dart';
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

/// Camera, piano, voice as a course, music keyboard and sync, in each language.
/// All but the camera are closed. The camera part of seven guitar lessons is
/// open since O2-078; the texts leave it out.
const Map<String, String> _closedWords = <String, String>{
  'en': r'camera|piano|voice|vocal|singing|sync|keyboard',
  'tr':
      r'kamera|piyano|vokal|(^|\s)şan |ses kursu|ses dersi|eşitle|senkron|klavye',
  'ar':
      r'كاميرا|بيانو|غناء|دورة الصوت|دروس الصوت|مزامنة|لوحة مفاتيح|لوحة المفاتيح',
  'de':
      r'kamera|klavier|gesang|singstimme|stimmbildung|synchron|keyboard|tastatur',
  'es-419': r'cámara|piano|\bvoz\b|\bcanto\b|sincroniz|teclado',
  'fr': r'caméra|piano|\bvoix\b|\bchant\b|synchronis|clavier',
  'hi': r'कैमर|पियानो|गायन|आवाज़ कोर्स|आवाज़ का कोर्स|सिंक|कीबोर्ड',
  'id': r'kamera|piano|vokal|kursus suara|sinkron|keyboard',
  'it': r'fotocamera|pianoforte|\bvoce\b|\bcanto\b|sincronizz|tastiera',
  'ja': r'カメラ|ピアノ|ボーカル|(?<!音)声|歌|同期|キーボード|鍵盤',
  'ko': r'카메라|피아노|보컬|목소리|노래|동기화|키보드|건반',
  'pl': r'kamer|aparat|fortepian|pianin|śpiew|\bgłos|synchroniz|klawiatur',
  'pt-BR': r'câmera|piano|\bvoz\b|\bcanto\b|sincroniz|teclado',
  'zh-Hans': r'相机|摄像头|钢琴|声乐|人声|同步|键盘',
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

      test('quotes exactly three buttons, the app\'s own texts', () {
        final quotes = <String>[
          for (final m in RegExp(
            '"([^"]+)"|\'([^\']+)\'|„([^“”]+)[“”]|“([^”]+)”|«([^»]+)»|「([^」]+)」',
          ).allMatches(_text(tag)))
            <int>[1, 2, 3, 4, 5, 6].map(m.group).nonNulls.single.trim(),
        ];
        expect(quotes, <String>[
          for (final copy in <UiCopy>[
            StageCopy.play,
            EarWeakPointsCopy.action,
            _help,
          ])
            _appText(tag, copy),
        ]);
      });

      test('no lesson number: only "2.0" and "level 1"', () {
        expect(
          RegExp(
            r'\p{Nd}+(\.\p{Nd}+)?',
            unicode: true,
          ).allMatches(_text(tag)).map((m) => m.group(0)),
          <String>['2.0', '1'],
        );
      });

      test('names nothing that is closed in this version, nor the camera', () {
        final hit = RegExp(
          '${_closedWords[tag]!}|midi',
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

  test('the Google Play long text: its own payment paragraph, no Apple', () {
    // The listing files hold the App Store text; for Google Play this one
    // paragraph is exchanged when the text is entered.
    final files = <File>[
      for (final f in Directory('docs/store').listSync().whereType<File>())
        if (RegExp(r'^listing(\..+)?\.json$').hasMatch(f.uri.pathSegments.last))
          f,
    ];
    expect(files.length, 14);
    for (final file in files) {
      final listing =
          jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      final appStore = listing['description'] as String;
      final paragraph =
          listing[r'$descriptionPlayPaymentParagraph'] as Map<String, dynamic>;
      final asc = paragraph['asc'] as String;
      expect(asc.allMatches(appStore).length, 1, reason: file.path);
      expect(appStore, isNot(contains('Google')), reason: file.path);
      final play = appStore.replaceFirst(asc, paragraph['play'] as String);
      expect(play, contains('Google Play'), reason: file.path);
      expect(play, isNot(contains('Apple')), reason: file.path);
      expect(play.length, lessThanOrEqualTo(4000), reason: file.path);
    }
  });

  test('what the closed words stand for is still closed', () {
    // When one of these opens, the texts are written again and its words leave
    // the list above.
    // O2-078 took the two camera switches out: the camera part of these seven
    // lessons is always there. A switch that comes back, or another lesson,
    // means that the texts are read again. That the texts do not name the
    // camera is held above, in each language.
    expect(
      RegExp(
        r'^const .*camera',
        caseSensitive: false,
        multiLine: true,
      ).hasMatch(
        File('lib/app/ostinato_release_policy.dart').readAsStringSync(),
      ),
      isFalse,
    );
    expect(
      <String>{...v1CameraLessons.keys, ...v1MirrorRehearsals.keys},
      {
        'gtr-s1-m01-02',
        'gtr-s1-m01-03',
        'gtr-s1-m03-07',
        'gtr-s2-m06-01',
        'gtr-s2-m06-02',
        'gtr-s2-m08-05',
        'gtr-s3-m12-01',
      },
    );
    expect(ostinatoProgressSyncAvailable, isFalse);
    // The voice course is open (O2-158), and the piano course with both ways to
    // connect a keyboard (O2-161, O2-162, O2-164).
    expect(ostinatoMidiKeyboardAvailable, isTrue);
    expect(ostinatoMidiBluetoothAvailable, isTrue);
    expect(ostinatoOpenInstruments, <String>{'guitar', 'voice', 'piano'});
  });
}
