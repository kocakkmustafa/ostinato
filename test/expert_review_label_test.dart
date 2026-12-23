// OST-017 (karar B / Kılavuz §4): the 2.0 app and its store listing never say
// the course was "designed / reviewed / approved by experts" (all 690 lessons
// carry `expertPending: true`: no music teacher has signed off). Where the app
// talks about itself ("About this build") it says so honestly, in all 14
// languages: 'No outside expert has reviewed the lessons.' No time promise
// ("yet", "soon") and no number.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_message_ids.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/screens/settings_copy.dart';
import 'package:ostinato/app/ui_copy.dart';

/// The honest sentence, hand-reviewed, per language (the app's own words for
/// "expert review" are kept to specialists/experts, never "teacher-made").
const Map<String, String> _expected = {
  'ar': 'محتوى الدروس بانتظار مراجعة الخبراء.',
  'de': 'Die Lektionsinhalte warten auf die Prüfung durch Fachleute.',
  'en': 'No outside expert has reviewed the lessons.',
  'es-419': 'El contenido de las lecciones espera la revisión de especialistas.',
  'fr': "Le contenu des leçons attend d'être examiné par des spécialistes.",
  'hi': 'पाठों की सामग्री विशेषज्ञ समीक्षा की प्रतीक्षा में है।',
  'id': 'Isi pelajaran menunggu tinjauan ahli.',
  'it': 'I contenuti delle lezioni attendono la revisione di esperti.',
  'ja': 'レッスンの内容は専門家によるレビュー待ちです。',
  'ko': '레슨 내용은 전문가 검토를 기다리고 있습니다.',
  'pl': 'Treść lekcji czeka na ocenę ekspertów.',
  'pt-BR': 'O conteúdo das lições aguarda a revisão de especialistas.',
  'tr': 'Dersleri dışarıdan bir uzman gözden geçirmedi.',
  'zh-Hans': '课程内容正在等待专家审核。',
};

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

void main() {
  test('every shipped language has a reviewed sentence', () {
    expect(_expected.keys.toSet(), supportedLanguageTags.toSet());
  });

  for (final tag in supportedLanguageTags) {
    group(tag, () {
      test('the standalone label says it, word for word', () {
        expect(_shown(tag, SettingsCopy.expertReviewPending), _expected[tag]);
      });

      test('"About this build" carries the label', () {
        expect(
          _shown(tag, SettingsCopy.aboutPosture),
          contains(_expected[tag]!),
          reason: '$tag About card',
        );
      });

      test('the label promises nothing: no number, no time word', () {
        final text = _expected[tag]!;
        expect(RegExp(r'[0-9０-９٠-٩०-९]').hasMatch(text), isFalse);
      });

      if (tag == 'ar') {
        test('Arabic: no Latin letters, digits or notation to isolate', () {
          expect(RegExp('[A-Za-z0-9♩→↔]').hasMatch(_expected['ar']!), isFalse);
        });
      }
    });
  }

  test('English and Turkish labels carry no time promise', () {
    final banned = RegExp(
      r'\byet\b|\bsoon\b|\bcoming\b|\bwill\b|henüz|yakında|yakinda',
      caseSensitive: false,
    );
    expect(banned.hasMatch(SettingsCopy.expertReviewPending.$1), isFalse);
    expect(banned.hasMatch(SettingsCopy.expertReviewPending.$2), isFalse);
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
      _expected['en']!,
      'Stop rather than try to fix pain by an exercise. Persistent voice problems need appropriate professional advice; individual technique questions can go to a qualified voice teacher.',
      'A teacher can help choose a starting span.',
      'Trunk alignment — checked against 7 independent guitar teachers who agree to within 2.24 degrees.',
      'Seek advice from a qualified healthcare professional.',
      'Recorded teacher reference range',
    ]) {
      expect(claimEn.hasMatch(s), isFalse, reason: s);
    }
    for (final s in [
      _expected['tr']!,
      'Çalışırken ağrı olursa durun ve bir sağlık uzmanına danışın.',
      'Sürerse uygun bir uzmana danış.',
      'Eşikler varsayılan değerlerdir. Dışarıdan bir müzik öğretmeni onları gözden geçirmedi.',
    ]) {
      expect(claimTr.hasMatch(s), isFalse, reason: s);
    }
  });
}
