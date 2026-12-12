// OST-017: the "designed / prepared / approved by experts or teachers" claim
// scan, over the app text of all 14 languages (assets/l10n/*.json). The
// honest "awaiting expert review" sentence must not be caught.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_message_ids.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/screens/settings_copy.dart';

/// Per language: expert/teacher word near a made/designed/approved verb.
final Map<String, RegExp> _claims = {
  'en': RegExp(
    r'(designed|created|written|prepared|made|reviewed|approved|verified|vetted|certified)\s+(by|with)\s+(\S+\s+){0,3}(experts?|teachers?|musicians?|specialists?|instructors?)|(expert|teacher)[- ](designed|made|reviewed|approved|verified)',
    caseSensitive: false,
  ),
  'tr': RegExp(
    r'(uzman|öğretmen|eğitmen)\S*\s+(\S+\s+)?(tarafından|onaylı|onayladı|tasarladı|hazırladı)|(uzman|öğretmen)lerce',
    caseSensitive: false,
  ),
  'ar': RegExp(
    r'(^|\s)(صمم|صمّم|أعد|أعدّ|اعتمد|صُمم|أُعد)\S*\s+(\S+\s+){0,2}(خبراء|الخبراء|معلمون|المعلمون|المعلمين|مدرسون)|(بواسطة|من قبل|من طرف)\s+(\S+\s+){0,2}(خبراء|الخبراء|المعلمين|معلمين)',
  ),
  'de': RegExp(
    r'(von|durch)\s+(\S+\s+){0,3}(Expert\S*|Fachleute\S*|Lehrer\S*|Musiklehrer\S*)\s+(\S+\s+)?(entwickelt|gestaltet|erstellt|geprüft|freigegeben|erarbeitet)|(entwickelt|gestaltet|erstellt|geprüft|freigegeben)\s+(von|durch)\s+(\S+\s+){0,3}(Expert|Fachleute|Lehrer|Musiklehrer)',
    caseSensitive: false,
  ),
  'es-419': RegExp(
    r'(diseñad[oa]s?|cread[oa]s?|elaborad[oa]s?|revisad[oa]s?|aprobad[oa]s?|preparad[oa]s?)\s+por\s+(\S+\s+){0,3}(expert\S+|profesor\S*|maestr\S+|especialistas?)',
    caseSensitive: false,
  ),
  'fr': RegExp(
    r'(conçu\S*|créé\S*|élaboré\S*|approuvé\S*|validé\S*|préparé\S*|rédigé\S*)\s+par\s+(\S+\s+){0,3}(expert\S*|professeur\S*|enseignant\S*|spécialistes?)',
    caseSensitive: false,
  ),
  'hi': RegExp(
    r'(विशेषज्ञ\S*|शिक्षक\S*|अध्यापक\S*)\s+(\S+\s+){0,2}(द्वारा|ने)\s+(\S+\s+){0,2}(तैयार|डिज़ाइन|डिजाइन|बनाए|बनाया|मंज़ूर|स्वीकृत|जाँचे)|विशेषज्ञ[- ]द्वारा',
  ),
  'id': RegExp(
    r'(dirancang|dibuat|disusun|disiapkan|disetujui|ditinjau|diverifikasi)\s+oleh\s+(\S+\s+){0,3}(ahli|guru|pakar|instruktur)',
    caseSensitive: false,
  ),
  'it': RegExp(
    r'(progettat\S+|creat\S+|realizzat\S+|preparat\S+|approvat\S+|revisionat\S+|verificat\S+)\s+(da|con)\s+(\S+\s+){0,3}(espert\S+|insegnanti|maestri|specialisti)',
    caseSensitive: false,
  ),
  'ja': RegExp(r'(専門家|先生|教師|講師|プロ)(が|による|の)(監修|設計|作成|制作|承認)|(専門家|教師|講師)監修'),
  'ko': RegExp(
    r'(전문가|교사|선생님|강사)(가|이|에\s*의해|들이|의)\s*(직접\s*)?(설계|제작|검수|승인|감수|만든|만들)|(전문가|교사)\s*(감수|검수|제작)',
  ),
  'pl': RegExp(
    r'(zaprojektowan\S+|stworzon\S+|przygotowan\S+|zatwierdzon\S+|sprawdzon\S+|opracowan\S+)\s+przez\s+(\S+\s+){0,3}(ekspert\S+|nauczyciel\S+|specjalist\S+)',
    caseSensitive: false,
  ),
  'pt-BR': RegExp(
    r'(projetad[oa]s?|criad[oa]s?|elaborad[oa]s?|revisad[oa]s?|aprovad[oa]s?|preparad[oa]s?)\s+por\s+(\S+\s+){0,3}(especialistas?|professor\S*|instrutor\S*)',
    caseSensitive: false,
  ),
  'zh-Hans': RegExp(
    r'(专家|老师|教师|导师)(设计|制作|审核通过|审定|编写|研发|把关)|由(?!于)(\S{0,4})(专家|老师|教师)\S{0,3}(设计|制作|编写|审核|审定)',
  ),
};

/// Claim sentences that the scan must catch (not vacuous), per language.
const Map<String, String> _claimExample = {
  'en': 'Lessons designed by expert teachers',
  'tr': 'Uzmanlar tarafından hazırlandı',
  'ar': 'دروس صممها خبراء الموسيقى',
  'de': 'Lektionen, entwickelt von Fachleuten',
  'es-419': 'Lecciones diseñadas por expertos',
  'fr': 'Leçons conçues par des enseignants',
  'hi': 'विशेषज्ञों द्वारा तैयार पाठ',
  'id': 'Pelajaran dirancang oleh para ahli',
  'it': 'Lezioni progettate da esperti',
  'ja': '専門家による監修のレッスン',
  'ko': '전문가가 설계한 레슨',
  'pl': 'Lekcje zaprojektowane przez ekspertów',
  'pt-BR': 'Lições criadas por especialistas',
  'zh-Hans': '专家设计的课程',
};

/// Every `*.json` file in assets/l10n, listed from the directory.
List<String> _l10nJsonFiles() => [
  for (final e in Directory('assets/l10n').listSync())
    if (e is File && e.path.endsWith('.json')) e.path,
]..sort();

/// The language tag a catalog file belongs to: `<tag>.json` or
/// `<tag>.<kind>.json` (tags hold no dots).
String _tagOf(String path) => path.split('/').last.split('.').first;

/// The files the claim scan reads for a language: main plus every
/// sub-catalog (any kind) found in the directory.
List<String> _scanFiles(String tag) => [
  for (final f in _l10nJsonFiles())
    if (_tagOf(f) == tag) f,
];

/// All string values, descending into nested objects and lists (plural/ICU).
Iterable<String> _flatten(Object? v) sync* {
  if (v is String) {
    yield v;
  } else if (v is Map) {
    for (final x in v.values) {
      yield* _flatten(x);
    }
  } else if (v is List) {
    for (final x in v) {
      yield* _flatten(x);
    }
  }
}

Map<String, dynamic> _fileMessages(String path) =>
    (jsonDecode(File(path).readAsStringSync())
            as Map<String, dynamic>)['messages']
        as Map<String, dynamic>;

Map<String, dynamic> _messages(String tag) =>
    _fileMessages('assets/l10n/$tag.json');

/// Every string the scan reads for [tag] (main plus sub-catalogs).
List<String> _scanStrings(String tag) => [
  for (final f in _scanFiles(tag)) ..._flatten(_fileMessages(f)),
];

/// Extra natural claim sentences (ar, ja, zh-Hans) the scan must catch.
const Map<String, List<String>> _moreClaims = {
  'ar': [
    'دروس صممها خبراء الموسيقى',
    'تم اعتماد الدروس من قبل المعلمين',
    'أعدها معلمون محترفون',
    'دروس صُمّمت بواسطة خبراء',
  ],
  'ja': ['専門家が設計したレッスン', '専門家による監修のレッスン', '先生が作成したコース', '講師監修のカリキュラム'],
  'zh-Hans': ['专家设计的课程', '由专家团队制作的课程', '老师审核通过的内容', '课程由老师编写'],
};

/// Honest "awaiting expert review" sentences the scan must NOT catch.
const Map<String, List<String>> _honest = {
  'ar': ['محتوى الدروس بانتظار مراجعة الخبراء.', 'بانتظار مراجعة المعلمين'],
  'ja': ['レッスンの内容は専門家によるレビュー待ちです。', '専門家のレビュー待ち'],
  'zh-Hans': ['课程内容正在等待专家审核。', '等待老师审核', '由于专家建议，课程已更新。', '由于专家建议审核流程调整'],
};

/// Minimum string messages a language catalog must hold, so an empty or
/// truncated catalog cannot give a false green.
const int _minMessagesPerLanguage = 1000;

/// Floor for strings read from all sub-catalogs together.
const int _minSubTexts = 100000; // 110172 on 2026-12-12

void main() {
  test('the repo supports exactly 14 languages', () {
    expect(supportedLanguageTags.length, 14);
  });

  test('the scan input equals the catalog files found on disk', () {
    final onDisk = _l10nJsonFiles();
    final scanned = [
      for (final tag in supportedLanguageTags) ..._scanFiles(tag),
    ]..sort();
    // No catalog file may belong to an unsupported/unknown tag.
    for (final f in onDisk) {
      expect(supportedLanguageTags, contains(_tagOf(f)), reason: f);
    }
    expect(scanned, onDisk);
    final subFiles = onDisk.where(
      (f) => f.split('/').last.split('.').length > 2,
    );
    final subTexts = subFiles.fold<int>(
      0,
      (n, f) => n + _flatten(_fileMessages(f)).length,
    );
    // 14 main + 48 sub-catalogs today; the floors guard against dropping files.
    expect(subFiles.length, greaterThanOrEqualTo(48));
    expect(subTexts, greaterThanOrEqualTo(_minSubTexts));
  });

  test('the scan reads a non-empty catalog in every language', () {
    var total = 0;
    for (final tag in supportedLanguageTags) {
      final n = _messages(tag).values.whereType<String>().length;
      expect(
        n,
        greaterThanOrEqualTo(_minMessagesPerLanguage),
        reason: '$tag has only $n strings',
      );
      total += n;
    }
    expect(total, greaterThan(0));
  });

  for (final tag in ['ar', 'ja', 'zh-Hans']) {
    group('$tag claim patterns', () {
      for (final c in _moreClaims[tag]!) {
        test('catches claim: $c', () {
          expect(_claims[tag]!.hasMatch(c), isTrue);
        });
      }
      for (final h in _honest[tag]!) {
        test('does not catch honest: $h', () {
          expect(_claims[tag]!.hasMatch(h), isFalse);
        });
      }
    });
  }

  test('a pattern and a claim example exist for every language', () {
    expect(_claims.keys.toSet(), supportedLanguageTags.toSet());
    expect(_claimExample.keys.toSet(), supportedLanguageTags.toSet());
  });

  for (final tag in supportedLanguageTags) {
    group(tag, () {
      test('the scan catches a claim sentence (not vacuous)', () {
        expect(_claims[tag]!.hasMatch(_claimExample[tag]!), isTrue);
      });

      test('the honest "awaiting expert review" sentence is not caught', () {
        final honest = tag == 'en'
            ? SettingsCopy.expertReviewPending.$1
            : tag == 'tr'
            ? SettingsCopy.expertReviewPending.$2
            : _messages(tag)[appMessageIds[SettingsCopy.expertReviewPending]]
                  as String;
        expect(_claims[tag]!.hasMatch(honest), isFalse, reason: honest);
      });

      test('no app text claims expert or teacher design or approval', () {
        final hits = <String>[];
        var scanned = 0;
        for (final v in _scanStrings(tag)) {
          scanned++;
          if (_claims[tag]!.hasMatch(v)) hits.add(v);
        }
        expect(scanned, greaterThanOrEqualTo(_minMessagesPerLanguage));
        expect(hits, isEmpty);
      });
    });
  }
}
