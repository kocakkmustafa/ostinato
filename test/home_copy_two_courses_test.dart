// OST-016 PR-2: the two home sentences that reach every new user (the
// onboarding welcome body and the library intro) name only what ships in 2.0:
// guitar and ear training. No voice or piano, no lesson count, no promise of
// what "follows" or "opens in turn".
//
// The check reads the TEXT THE USER GETS: the 14 language catalogs, looked up
// through the id table with the Dart source pair (so a stale id, a missing
// translation or an edit of only one language fails here).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_message_ids.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/screens/v1_home_copy.dart';
import 'package:ostinato/app/ui_copy.dart';

/// Voice / piano names, per language (case-insensitive).
final Map<String, RegExp> _closedCourseNames = {
  'tr': RegExp(r'\bses\b|\bsesi\b|piyano', caseSensitive: false),
  'en': RegExp(r'\bvoice\b|\bpiano\b', caseSensitive: false),
  'es-419': RegExp(r'\bvoz\b|\bpiano\b|\bcanto\b', caseSensitive: false),
  'pt-BR': RegExp(r'\bvoz\b|\bpiano\b|\bcanto\b', caseSensitive: false),
  'de': RegExp(r'Gesang|Singen|Stimme|Klavier|\bPiano\b', caseSensitive: false),
  'fr': RegExp(
    r'\bchant\b|\bchanter\b|\bvoix\b|\bpiano\b',
    caseSensitive: false,
  ),
  'ja': RegExp('ボーカル|ボイス|声楽|歌|ピアノ'),
  // No leading "ال": the lam prefix ("للغناء") must match too.
  'ar': RegExp('غناء|صوت|بيانو'),
  'it': RegExp(
    r'\bvoce\b|\bvocale\b|\bcanto\b|\bcantare\b|pianoforte|\bpiano\b',
    caseSensitive: false,
  ),
  'ko': RegExp('보컬|노래|성악|목소리|피아노'),
  'id': RegExp(r'vokal|suara|\bpiano\b', caseSensitive: false),
  'pl': RegExp(
    'wokal|vokal|śpiew|\\bgłos|fortepian|pianin',
    caseSensitive: false,
  ),
  'hi': RegExp('गायन|गाना|वोकल|आवाज़|आवाज|पियानो'),
  'zh-Hans': RegExp('声乐|人声|歌|钢琴'),
};

/// "Soon / in turn / later / will" per language (case-insensitive).
final Map<String, RegExp> _promiseWords = {
  'tr': RegExp(
    r'yakında|sırayla|sonra|eklenecek|açılacak|ilerleyen|ardından|gelecek',
    caseSensitive: false,
  ),
  'en': RegExp(
    r'\bsoon\b|\bfollow|\bin turn\b|\blater\b|\bwill\b|\bnext release\b|coming|\byet\b|\bcurrently\b|\bfor now\b|upcoming',
    caseSensitive: false,
  ),
  'es-419': RegExp(
    r'pronto|luego|más adelante|después|se abrirán|se sumarán|seguirán|\birán\b|vendrán',
    caseSensitive: false,
  ),
  'pt-BR': RegExp(
    r'em breve|\blogo\b|depois|em seguida|abrir[ãa]o',
    caseSensitive: false,
  ),
  'de': RegExp(
    r'\bbald\b|demnächst|danach|später|folgen|folgt|\bwerden\b|nach und nach',
    caseSensitive: false,
  ),
  'fr': RegExp(
    r'bientôt|ensuite|plus tard|prochainement|suivront|ouvriront|viendront',
    caseSensitive: false,
  ),
  'ja': RegExp('まもなく|近日|順次|今後|のちほど|追って|予定|追加|後日'),
  'ar': RegExp('قريب|لاحق|تباع|سوف|سيتم|ستفتح|ستُضاف|بعد ذلك'),
  'it': RegExp(
    r'presto|prossimamente|dopo|in seguito|seguiranno|a breve|più avanti|apriranno',
    caseSensitive: false,
  ),
  'ko': RegExp('곧|순차|추후|나중|예정|차례로|이후|앞으로'),
  'id': RegExp(
    r'segera|\bakan\b|nanti|menyusul|bertahap|kemudian|mendatang|\bbelum\b',
    caseSensitive: false,
  ),
  'pl': RegExp(
    r'wkrótce|później|kolejno|będą|następnie|po kolei|stopniowo|niebawem',
    caseSensitive: false,
  ),
  // Hindi future endings (-ेंगे / -ेगा / -ेगी) as well as the "soon" words.
  'hi': RegExp('जल्द|बाद में|क्रम से|आगे चलकर|ेंगे|ेगा|ेगी'),
  'zh-Hans': RegExp('即将|很快|陆续|稍后|之后|将会|将在|逐步|后续|尚未|随后|依次'),
};

/// "In this release / version / build" per language. Naming the release says
/// "the others come in another one", an implied promise (Management decision
/// 2026-12-03, same principle as OST-178): the sentence just says what is open.
final Map<String, RegExp> _releaseWords = {
  'tr': RegExp(r'sürüm|\bsürümde\b', caseSensitive: false),
  'en': RegExp(r'release|version|\bbuild\b', caseSensitive: false),
  'es-419': RegExp(r'versi[oó]n|lanzamiento', caseSensitive: false),
  'pt-BR': RegExp(r'vers[ãa]o|lançamento', caseSensitive: false),
  'de': RegExp(r'Version|Release|Ausgabe', caseSensitive: false),
  'fr': RegExp(r'version|publication', caseSensitive: false),
  'ja': RegExp('リリース|バージョン|版'),
  'ar': RegExp('الإصدار|إصدار|النسخة'),
  'it': RegExp(r'versione|rilascio', caseSensitive: false),
  'ko': RegExp('버전|릴리스|이번 판'),
  'id': RegExp(r'rilis|versi\b', caseSensitive: false),
  'pl': RegExp('wersj|wydani', caseSensitive: false),
  'hi': RegExp('रिलीज़|रिलीज|संस्करण|वर्शन'),
  'zh-Hans': RegExp('版本|发布'),
};

/// Positive twins: the guitar and the ear-training word in each language.
const Map<String, (String guitar, String ear)> _openCourseWords = {
  'tr': ('gitar', 'kulak'),
  'en': ('Guitar', 'Ear training'),
  'es-419': ('guitarra', 'auditivo'),
  'pt-BR': ('violão', 'percepção musical'),
  'de': ('Gitarre', 'Gehörbildung'),
  'fr': ('guitare', 'oreille'),
  'ja': ('ギター', '耳'),
  'ar': ('الغيتار', 'الأذن'),
  'it': ('chitarra', 'orecchio'),
  'ko': ('기타', '청음'),
  'id': ('gitar', 'pendengaran'),
  'pl': ('gitara', 'słuchu'),
  'hi': ('गिटार', 'कान'),
  'zh-Hans': ('吉他', '练耳'),
};

// Latin, Arabic-Indic, Extended Arabic-Indic, Devanagari and full-width digits.
final RegExp _anyDigit = RegExp(r'[0-9٠-٩۰-۹०-९０-９]');

Map<String, dynamic> _catalog(String tag) =>
    (jsonDecode(File('assets/l10n/$tag.json').readAsStringSync())
            as Map<String, dynamic>)['messages']
        as Map<String, dynamic>;

String _text(String tag, UiCopy pair) {
  final id = appMessageIds[pair];
  expect(id, isNotNull, reason: 'no id for ${pair.$1}');
  final text = _catalog(tag)[id];
  expect(text, isA<String>(), reason: '$tag lacks $id');
  return text as String;
}

/// O2-164: the texts of the piano line page that name the instrument.
const _pianoLineIds = [
  'section',
  'banner',
  'microphoneHow',
  'noMicrophone',
  'soundSynth',
  'soundSample',
];

/// O2-164: the texts of the tuning check that name the instrument.
const _pianoTuningIds = [
  'open',
  'banner',
  'saved',
  'savedAt',
  'otherKey',
  'uneven',
  'tooFar',
  'judgedByTuning',
];

void main() {
  final strings = <String, UiCopy>{
    'welcomeBody': V1HomeCopy.welcomeBody,
    'homeIntro': V1HomeCopy.homeIntro,
    'welcomeBodyMore': V1HomeCopy.welcomeBodyMore,
    'homeIntroMore': V1HomeCopy.homeIntroMore,
  };

  test('the scan covers all 14 languages', () {
    expect(supportedLanguageTags, hasLength(14));
    expect(_closedCourseNames.keys.toSet(), supportedLanguageTags.toSet());
    expect(_promiseWords.keys.toSet(), supportedLanguageTags.toSet());
    expect(_openCourseWords.keys.toSet(), supportedLanguageTags.toSet());
    expect(_releaseWords.keys.toSet(), supportedLanguageTags.toSet());
  });

  for (final tag in supportedLanguageTags) {
    for (final entry in strings.entries) {
      test('$tag ${entry.key}: names no voice or piano course', () {
        expect(
          _closedCourseNames[tag]!.hasMatch(_text(tag, entry.value)),
          isFalse,
          reason: _text(tag, entry.value),
        );
      });

      test('$tag ${entry.key}: has no lesson count and no digit', () {
        final text = _text(tag, entry.value);
        expect(_anyDigit.hasMatch(text), isFalse, reason: text);
        expect(text.contains('690'), isFalse, reason: text);
      });

      test('$tag ${entry.key}: promises nothing about later or in turn', () {
        final text = _text(tag, entry.value);
        expect(_promiseWords[tag]!.hasMatch(text), isFalse, reason: text);
      });

      test('$tag ${entry.key}: names no release or version', () {
        final text = _text(tag, entry.value);
        expect(_releaseWords[tag]!.hasMatch(text), isFalse, reason: text);
      });

      test('$tag ${entry.key}: does not talk about legal assurance', () {
        final text = _text(tag, entry.value);
        expect(
          RegExp(
            r'legal|légal|yasal|güvence|hukuk|juríd|jurid|juridi|rechtlich|garant|法的|법적|hukum|\bprawn|कानूनी|法律|قانون',
            caseSensitive: false,
          ).hasMatch(text),
          isFalse,
          reason: text,
        );
      });
    }

    test('$tag: welcomeBody says guitar and ear training are open', () {
      final text = _text(tag, V1HomeCopy.welcomeBody);
      final (guitar, ear) = _openCourseWords[tag]!;
      expect(text.toLowerCase(), contains(guitar.toLowerCase()));
      expect(text.toLowerCase(), contains(ear.toLowerCase()));
    });

    test('$tag: homeIntro says ear training is open', () {
      final text = _text(tag, V1HomeCopy.homeIntro);
      expect(
        text.toLowerCase(),
        contains(_openCourseWords[tag]!.$2.toLowerCase()),
      );
    });
  }

  test('ar: the two sentences carry no Latin letter, digit or note sign', () {
    final latinOrNote = RegExp(r'[A-Za-z♩♪♫♭♯→]');
    for (final entry in strings.entries) {
      final text = _text('ar', entry.value);
      expect(latinOrNote.hasMatch(text), isFalse, reason: text);
    }
  });

  test('the old EN source sentences are gone from the Dart source', () {
    final all = V1HomeCopy.all.expand((c) => [c.$1, c.$2]).toList();
    expect(
      all.where((s) => s.contains('690') || s.contains('voice and piano')),
      isEmpty,
    );
    // Positive twin: the scan sees real sentences, not an empty list.
    expect(all, contains(V1HomeCopy.welcomeBody.$1));
  });

  group('content/ui source pairs: voice / piano named only where known', () {
    // Every user-visible EN/TR source pair under content/ui that names the
    // voice or piano course, with the reason it may stay. A new hit fails the
    // test; a listed hit that disappears fails it too (remove it here).
    final known = <String, String>{
      'midi-keyboard.json#intro':
          'O2-162: the piano is the connected instrument, not the course; the '
          'page is closed behind ostinatoMidiKeyboardAvailable',
      'v1-course.json#reasonPiano':
          'reason text of the closed piano course, unreachable while it is closed',
      for (final id in [
        'v1-course.json#voiceTitle',
        'v1-course.json#voiceIntro',
        'v1-course.json#pianoTitle',
        'v1-course.json#pianoIntro',
        'v1-course.json#reasonPianoOpen',
        'settings.json#progressResetBodyVoice',
        'progress-sync.json#resetEverywhereBodyVoice',
      ])
        id:
            'waits for the opening of its course; test/openings_test.dart holds '
            'that it is shown only then',
      'retention.json#voiceRest':
          'OST-178: shown only while the voice course is open and practised',
      'retention.json#voiceRestNote':
          'OST-178: shown only while the voice course is open and practised',
      'voice.json#unreadable':
          'O2-116: names the data of the voice course that cannot be read; '
          'also shown on the age card of a sung lesson of the open ear course',
      'voice.json#closedUntil':
          'O2-155: says that the voice of the person rests, not the course; the '
          'screen belongs to the closed voice course',
      for (final id in _pianoLineIds)
        'piano-task.json#$id':
            'O2-164: the piano is the instrument in the room, not the course; '
            'the page opens only from a lesson of the closed piano course',
      for (final id in _pianoTuningIds)
        'piano-tuning.json#$id':
            'O2-164: the piano in the room; the check opens only from a lesson '
            'of the closed piano course',
      for (final id in ['resetToo', 'copyToo'])
        'piano-tuning.json#$id':
            'O2-164: the value measured there; OpeningCopy shows it only with '
            'the piano switch',
    };
    final enName = RegExp(
      r'\bvoice (course|rest)|\bpiano\b',
      caseSensitive: false,
    );
    final trName = RegExp(
      r'\bses (kursu|dinlenme)|piyano',
      caseSensitive: false,
    );

    Map<String, String> hits() {
      final out = <String, String>{};
      for (final f in Directory('content/ui').listSync()) {
        if (f is! File || !f.path.endsWith('.json')) continue;
        final json = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
        for (final m in json['messages'] as List<dynamic>) {
          final en = (m as Map)['en'] as String;
          final tr = m['tr'] as String;
          if (enName.hasMatch(en) || trName.hasMatch(tr)) {
            out['${f.uri.pathSegments.last}#${m['id']}'] = en;
          }
        }
      }
      return out;
    }

    test('hits are exactly the known list (ids)', () {
      final found = hits().keys.toSet();
      // Positive twin: the scan really finds the known sentences.
      expect(found, isNotEmpty);
      expect(found, known.keys.toSet());
    });
  });
}
