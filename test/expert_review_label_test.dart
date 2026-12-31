// OST-017, row OS-18: the app, its store listing and its support answers never
// say or hint that an expert or a teacher designed, reviewed, approved or
// checked anything. They say nothing about an outside review either: the two
// sentences that did are gone from all 14 languages.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_message_ids.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/screens/settings_copy.dart';
import 'package:ostinato/app/ui_copy.dart';

/// The sentences the founder took out of the app (2026-12-31), per language:
/// no text the app ships may carry either of them again.
const Map<String, List<String>> _removed = {
  'ar': ['لم يراجع أي خبير خارجي الدروس.', 'لم يراجعها أي معلّم موسيقى خارجي.'],
  'de': [
    'Keine externe Fachperson hat die Lektionen geprüft.',
    'Keine externe Musiklehrkraft hat sie geprüft.',
  ],
  'en': [
    'No outside expert has reviewed the lessons.',
    'No outside music teacher has reviewed them.',
  ],
  'es-419': [
    'Ningún especialista externo ha revisado las lecciones.',
    'Ningún profesor de música externo los ha revisado.',
  ],
  'fr': [
    "Aucun spécialiste extérieur n'a relu les leçons.",
    'Aucun professeur de musique extérieur ne les a relues.',
  ],
  'hi': [
    'किसी बाहरी विशेषज्ञ ने पाठों की समीक्षा नहीं की है।',
    'किसी बाहरी संगीत शिक्षक ने इनकी समीक्षा नहीं की है।',
  ],
  'id': [
    'Tidak ada ahli dari luar yang meninjau pelajaran.',
    'Tidak ada guru musik dari luar yang meninjaunya.',
  ],
  'it': [
    'Nessun esperto esterno ha revisionato le lezioni.',
    'Nessun insegnante di musica esterno li ha revisionati.',
  ],
  'ja': ['外部の専門家はレッスンを確認していません。', '外部の音楽講師は確認していません。'],
  'ko': ['외부 전문가가 레슨을 검토하지 않았습니다.', '외부 음악 교사가 검토하지 않았어요.'],
  'pl': [
    'Żaden ekspert z zewnątrz nie ocenił lekcji.',
    'Żaden nauczyciel muzyki z zewnątrz ich nie sprawdził.',
  ],
  'pt-BR': [
    'Nenhum especialista externo revisou as aulas.',
    'Nenhum professor de música externo os revisou.',
  ],
  'tr': [
    'Dersleri dışarıdan bir uzman gözden geçirmedi.',
    'Dışarıdan bir müzik öğretmeni onları gözden geçirmedi.',
  ],
  'zh-Hans': ['没有外部专家审核过这些课程。', '没有外部音乐老师审阅过这些数值。'],
};

/// Every string of every catalog file of [tag] (`<tag>.json` and its
/// `<tag>.<kind>.json` sub-catalogs).
List<String> _catalogStrings(String tag) => [
  for (final f in Directory('assets/l10n').listSync().whereType<File>())
    if (f.path.split('/').last.startsWith('$tag.'))
      ...((jsonDecode(f.readAsStringSync()) as Map<String, dynamic>)['messages']
              as Map<String, dynamic>)
          .values
          .whereType<String>(),
];

Map<String, dynamic> _catalog(String tag) =>
    (jsonDecode(File('assets/l10n/$tag.json').readAsStringSync())
            as Map<String, dynamic>)['messages']
        as Map<String, dynamic>;

// The 13 hand-written store listings are not derived from the EN/TR pairs:
// none may name experts, teachers or instructors at all, in its own language.
const listingWords = <String, String>{
  // The English file's internal notes say "teachers disagree" about posture
  // angles (not a claim about our lessons), so "teacher" is not listed here;
  // the claim patterns above still scan it.
  'listing.json': r'expert|instructor|professional',
  'listing.tr-TR.json': r'uzman|öğretmen|eğitmen',
  'listing.ar.json': r'خبير|خبراء|معلم|مدرب|مدرّس',
  'listing.de.json': r'Experte|Fachleute|Lehrer|Lehrkr|Trainer',
  'listing.es-419.json': r'experto|especialista|profesor|maestro|instructor',
  'listing.fr.json': r'expert|spécialiste|professeur|enseignant|moniteur',
  'listing.hi.json': r'विशेषज्ञ|शिक्षक|प्रशिक्षक',
  'listing.id.json': r'\bahli\b|\bguru\b|instruktur|pengajar',
  'listing.it.json': r'espert|specialist|insegnant|maestr',
  'listing.ja.json': r'専門家|先生|教師|講師',
  'listing.ko.json': r'전문가|교사|선생|강사',
  'listing.pl.json': r'ekspert|specjalist|nauczyc|instruktor',
  'listing.pt-BR.json': r'especialista|professor|instrutor',
  'listing.zh-Hans.json': r'专家|老师|教师|导师',
};

String _listingOf(String tag) => tag == 'en'
    ? 'listing.json'
    : tag == 'tr'
    ? 'listing.tr-TR.json'
    : 'listing.$tag.json';

String _shown(String tag, UiCopy pair) {
  if (tag == 'en') return pair.$1;
  if (tag == 'tr') return pair.$2;
  final id = appMessageIds[pair];
  expect(id, isNotNull, reason: 'no id for ${pair.$1}');
  final text = _catalog(tag)[id];
  expect(text, isA<String>(), reason: '$tag is missing ${pair.$1}');
  return text as String;
}

void main() {
  test('every shipped language has its removed sentences listed', () {
    expect(_removed.keys.toSet(), supportedLanguageTags.toSet());
  });

  for (final tag in supportedLanguageTags) {
    group(tag, () {
      test('no app text carries a removed sentence', () {
        final texts = [
          ..._catalogStrings(tag),
          if (tag == 'en')
            for (final (en, _) in appMessageIds.keys) en,
          if (tag == 'tr')
            for (final (_, tr) in appMessageIds.keys) tr,
        ];
        expect(texts, isNotEmpty);
        for (final gone in _removed[tag]!) {
          expect(texts.where((t) => t.contains(gone)), isEmpty, reason: gone);
        }
      });

      test('"About this build" names no expert or teacher', () {
        final about = _shown(tag, SettingsCopy.aboutPosture);
        // Indonesian "pengajaran" (teaching, as in the footage) is not the
        // word for a teacher.
        final words = listingWords[_listingOf(tag)]!.replaceAll(
          'pengajar',
          'pengajar(?!an)',
        );
        expect(RegExp(words, caseSensitive: false).hasMatch(about), isFalse);
      });
    });
  }

  test('no support answer quotes a removed sentence', () {
    final files = Directory('docs/support').listSync().whereType<File>();
    expect(files.length, supportedLanguageTags.length - 1);
    for (final f in files) {
      final text = f.readAsStringSync();
      for (final gone in _removed.values.expand((v) => v)) {
        expect(text.contains(gone), isFalse, reason: '${f.path}: $gone');
      }
    }
  });

  // ── No "expert-made" claim anywhere in the app text or the store listing ──
  final claimEn = RegExp(
    r'(designed|created|written|built|crafted|developed|made|reviewed|approved|checked|vetted|endorsed|verified|validated|tested|taught|led|guided|backed|certified|curated|prepared|produced)\s+(by|with)\s+(\w+\s+){0,3}(experts?|professionals?|teachers?|musicians?|masters?|specialists?|educators?|instructors?|coaches|tutors?)|(expert|teacher|educator|instructor|musician)[- ](designed|made|crafted|written|reviewed|approved|built|verified|curated|led|taught|validated|certified|created|vetted)|passed\s+(an?\s+)?expert\s+review',
    caseSensitive: false,
  );
  final claimTr = RegExp(
    r'uzman\w*\s+(\w+\s+)?(tarafından|onaylı|onayladı|tasarladı|hazırladı|inceledi|incelemesinden|kontrolünden|gözünden|onayından|ekip|kadro)|(öğretmen|eğitmen|müzisyen)\w*\s+(\w+\s+)?(tarafından|onaylı|onayladı|hazırladı|tasarladı)|(öğretmen|eğitmen|müzisyen|uzman)lerce|uzmanlarca|uzman(lar)?\s+(tasarımı|onayı)',
    caseSensitive: false,
  );

  test('no app sentence claims expert design, review or approval (EN/TR)', () {
    final hits = <String>[];
    for (final (en, tr) in appMessageIds.keys) {
      if (claimEn.hasMatch(en)) hits.add('EN: $en');
      if (claimTr.hasMatch(tr)) hits.add('TR: $tr');
    }
    expect(hits, isEmpty);
  });

  test('no store listing or store draft claims expert design or approval', () {
    final files = Directory('docs/store')
        .listSync()
        .whereType<File>()
        .where(
          (f) =>
              RegExp(r'listing(\..+)?\.json$').hasMatch(f.path) ||
              f.path.endsWith('STORE-LISTING-TASLAK.md'),
        )
        .toList();
    // RELEASE-REVIEW.md is an internal review note that says expert approval
    // is NOT given ("uzman onayı değildir"): not store text, not scanned.
    expect(files.length, greaterThanOrEqualTo(15));
    final hits = <String>[];
    for (final f in files) {
      final text = f.readAsStringSync();
      for (final m in [claimEn, claimTr]) {
        final hit = m.firstMatch(text);
        if (hit != null) hits.add('${f.path}: ${hit.group(0)}');
      }
    }
    expect(hits, isEmpty);
  });

  for (final entry in listingWords.entries) {
    test('${entry.key} names no experts, teachers or instructors', () {
      final text = File('docs/store/${entry.key}').readAsStringSync();
      final hit = RegExp(entry.value, caseSensitive: false).firstMatch(text);
      expect(hit?.group(0), isNull, reason: entry.key);
    });
  }

  test('the claim patterns do catch claims (the scan is not vacuous)', () {
    for (final s in [
      'Lessons designed by expert teachers',
      'Expert-reviewed lessons',
      'Approved by leading music teachers',
      'Designed by certified music teachers',
      'Teacher-designed lessons',
      'Expert-led course',
      'Taught by experts',
      'Tested by music educators',
      'Built by music educators',
      'Passed an expert review',
    ]) {
      expect(claimEn.hasMatch(s), isTrue, reason: s);
    }
    for (final s in [
      'Uzmanlar tarafından hazırlandı',
      'öğretmen onaylı dersler',
      'Uzman incelemesinden geçti',
      'Uzman ekip tarafından tasarlandı',
      'Eğitmenlerce onaylandı',
      'Öğretmenlerce hazırlandı',
      'Uzman eğitmenler tarafından hazırlandı',
      'Müzik öğretmenleri tarafından onaylı',
      'Uzman gözünden geçti',
    ]) {
      expect(claimTr.hasMatch(s), isTrue, reason: s);
    }
  });

  test('the claim patterns leave honest sentences alone', () {
    for (final s in [
      'No outside expert has reviewed the lessons.',
      'Stop rather than try to fix pain by an exercise. Persistent voice problems need appropriate professional advice; individual technique questions can go to a qualified voice teacher.',
      'A teacher can help choose a starting span.',
      'Trunk alignment — checked against 7 independent guitar teachers who agree to within 2.24 degrees.',
      'Seek advice from a qualified healthcare professional.',
      'Recorded teacher reference range',
    ]) {
      expect(claimEn.hasMatch(s), isFalse, reason: s);
    }
    for (final s in [
      'Dersleri dışarıdan bir uzman gözden geçirmedi.',
      'Çalışırken ağrı olursa durun ve bir sağlık uzmanına danışın.',
      'Sürerse uygun bir uzmana danış.',
      'Geçmek için gereken değerler varsayılandır. Dışarıdan bir müzik öğretmeni onları gözden geçirmedi.',
    ]) {
      expect(claimTr.hasMatch(s), isFalse, reason: s);
    }
  });
}
