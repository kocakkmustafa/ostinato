// OST-017 (karar B / Kılavuz §4): the 2.0 app and its store listing never say
// the course was "designed / reviewed / approved by experts" (all 690 lessons
// carry `expertPending: true`: no music teacher has signed off). Where the app
// talks about itself ("About this build") it says so honestly, in all 14
// languages: "Lesson content is awaiting expert review." No time promise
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
  'en': 'Lesson content is awaiting expert review.',
  'es-419': 'El contenido de las lecciones espera la revisión de especialistas.',
  'fr': 'Le contenu des leçons attend une relecture par des spécialistes.',
  'hi': 'पाठों की सामग्री विशेषज्ञ समीक्षा की प्रतीक्षा में है।',
  'id': 'Isi pelajaran menunggu tinjauan ahli.',
  'it': 'I contenuti delle lezioni attendono la revisione di esperti.',
  'ja': 'レッスンの内容は専門家による確認待ちです。',
  'ko': '레슨 내용은 전문가 검토를 기다리고 있어요.',
  'pl': 'Treść lekcji czeka na recenzję ekspertów.',
  'pt-BR': 'O conteúdo das lições aguarda a revisão de especialistas.',
  'tr': 'Ders içeriği uzman incelemesi bekliyor.',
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
    r'(designed|created|written|built|crafted|developed|made|reviewed|approved|checked|vetted|endorsed|verified)\s+(by|with)\s+(\w+\s+)?(experts?|professionals?|teachers?|musicians?|masters?|specialists?)|expert[- ](designed|made|crafted|written|reviewed|approved|built|verified|curated)|(teacher|expert)[- ]approved',
    caseSensitive: false,
  );
  final claimTr = RegExp(
    r'uzman(lar)?\s+(tarafından|onaylı|onayladı|tasarladı|hazırladı|inceledi)|uzman(lar)?\s+(tasarımı|onayı)|öğretmen\s+(onaylı|tarafından)|müzisyenlerce|uzmanlarca',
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

  test('no store listing claims expert design, review or approval', () {
    final files = Directory('docs/store')
        .listSync()
        .whereType<File>()
        .where((f) => RegExp(r'listing(\..+)?\.json$').hasMatch(f.path))
        .toList();
    expect(files, isNotEmpty);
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

  test('the claim patterns do catch a claim (the scan is not vacuous)', () {
    expect(claimEn.hasMatch('Lessons designed by expert teachers'), isTrue);
    expect(claimEn.hasMatch('Expert-reviewed lessons'), isTrue);
    expect(claimTr.hasMatch('Uzmanlar tarafından hazırlandı'), isTrue);
    expect(claimTr.hasMatch('öğretmen onaylı dersler'), isTrue);
    expect(claimEn.hasMatch(_expected['en']!), isFalse);
    expect(claimTr.hasMatch(_expected['tr']!), isFalse);
  });
}
