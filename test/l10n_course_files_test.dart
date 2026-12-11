// YENİ-13: lesson text lives in per-course language files, opened lazily.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_message_ids.dart';
import 'package:ostinato/app/app_translation_catalog.dart';

/// Reads assets from the working tree and records every path it was asked for.
class _DiskBundle extends CachingAssetBundle {
  final requested = <String>[];
  final missing = <String>{};

  @override
  Future<ByteData> load(String key) async {
    requested.add(key);
    if (missing.contains(key)) throw FlutterError('missing $key');
    final bytes = File(key).readAsBytesSync();
    return ByteData.sublistView(bytes);
  }
}

Map<String, dynamic> _golden() =>
    jsonDecode(
          File('test/fixtures/l10n_course_golden.v1.json').readAsStringSync(),
        )
        as Map<String, dynamic>;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final golden = _golden();
  final samples = (golden['samples'] as List).cast<Map<String, dynamic>>();
  final translations = golden['translations'] as Map<String, dynamic>;
  final mainDe =
      (jsonDecode(File('assets/l10n/de.json').readAsStringSync())
              as Map<String, dynamic>)['messages']
          as Map<String, dynamic>;
  Map<String, dynamic> courseOnly(String course) => samples.firstWhere(
    (s) => s['course'] == course && !mainDe.containsKey(s['id']),
  );

  test('the main catalog carries no voc/pno lesson text', () {
    final main =
        (jsonDecode(File('assets/l10n/de.json').readAsStringSync())
                as Map<String, dynamic>)['messages']
            as Map<String, dynamic>;
    var total = 0, inMain = 0;
    for (final course in ['voc', 'pno']) {
      for (final f in Directory('content/v1/$course').listSync()) {
        final lesson =
            jsonDecode((f as File).readAsStringSync()) as Map<String, dynamic>;
        final title = lesson['title'] as Map<String, dynamic>;
        final id =
            appMessageIds[(title['en'] as String, title['tr'] as String)];
        if (id != null && !_sharedWithShipped(title)) {
          total++;
          if (main.containsKey(id)) inMain++;
        }
      }
    }
    // A title another run-time source spells out (e.g. "The bass clef") stays
    // in the main catalog; the exact derivation is tools/test_l10n_course_split.py.
    expect(total, greaterThan(100));
    expect(
      inMain,
      lessThan(5),
      reason: '$inMain of $total voc/pno titles in main',
    );
  });

  for (final tag in supportedLanguageTags) {
    test(
      '$tag: gtr and ear lesson text opens as before (course file)',
      () async {
        final bundle = _DiskBundle();
        final delegate = AppTranslationsDelegate(bundle: bundle);
        final t = await delegate.load(localeForLanguageTag(tag));
        await AppTranslationsDelegate.ensureCourse('gtr', bundle: bundle);
        await AppTranslationsDelegate.ensureCourse('ear', bundle: bundle);
        final want = translations[tag] as Map<String, dynamic>;
        for (final s in samples) {
          expect(
            t.text(s['en'] as String, s['tr'] as String),
            want[s['id']],
            reason: '$tag ${s['lesson']} ${s['slot']}',
          );
        }
      },
    );
  }

  test(
    'the packaged asset list has 14 main + 12 gtr + 12 ear files (en/tr whole) and no voc/pno',
    () async {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      final l10n = manifest
          .listAssets()
          .where((a) => a.startsWith('assets/l10n/'))
          .toSet();
      expect(
        l10n.where((a) => a.endsWith('.voc.json') || a.endsWith('.pno.json')),
        isEmpty,
      );
      expect(l10n.length, 14 + 2 * 12);
      for (final tag in supportedLanguageTags) {
        final whole = tag == 'en' || tag == 'tr';
        for (final suffix in ['', '.gtr', '.ear']) {
          final path = 'assets/l10n/$tag$suffix.json';
          if (whole && suffix.isNotEmpty) {
            expect(l10n, isNot(contains(path)));
          } else {
            expect(l10n, contains(path));
          }
        }
      }
    },
  );

  test('a course file is read only when its course opens', () async {
    final bundle = _DiskBundle();
    final delegate = AppTranslationsDelegate(bundle: bundle);
    final t = await delegate.load(localeForLanguageTag('de'));
    final gtr = courseOnly('gtr');
    expect(bundle.requested.where((p) => p.endsWith('.gtr.json')), isEmpty);
    expect(
      bundle.requested.where(
        (p) => p.endsWith('.voc.json') || p.endsWith('.pno.json'),
      ),
      isEmpty,
    );
    // Not opened yet: source text, no crash.
    expect(t.text(gtr['en'] as String, gtr['tr'] as String), gtr['en']);
    await AppTranslationsDelegate.ensureCourse('gtr', bundle: bundle);
    expect(bundle.requested, contains('assets/l10n/de.gtr.json'));
    expect(bundle.requested.where((p) => p.endsWith('.ear.json')), isEmpty);
    expect(
      t.text(gtr['en'] as String, gtr['tr'] as String),
      (translations['de'] as Map)[gtr['id']],
    );
  });

  test(
    'a missing course file falls back to the source text without crashing',
    () async {
      AppCatalogLoadDiagnostics.resetForTest();
      final bundle = _DiskBundle()..missing.add('assets/l10n/ja.gtr.json');
      final t = await AppTranslationsDelegate(
        bundle: bundle,
      ).load(localeForLanguageTag('ja'));
      await AppTranslationsDelegate.ensureCourse('gtr', bundle: bundle);
      final gtr = courseOnly('gtr');
      expect(t.text(gtr['en'] as String, gtr['tr'] as String), gtr['en']);
      expect(AppCatalogLoadDiagnostics.failuresByTag['ja'], 1);
    },
  );

  test(
    'a language loaded after the course opened still gets its file',
    () async {
      final bundle = _DiskBundle();
      await AppTranslationsDelegate.ensureCourse('ear', bundle: bundle);
      final t = await AppTranslationsDelegate(
        bundle: bundle,
      ).load(localeForLanguageTag('fr'));
      final ear = courseOnly('ear');
      expect(
        t.text(ear['en'] as String, ear['tr'] as String),
        (translations['fr'] as Map)[ear['id']],
      );
    },
  );
}

bool _sharedWithShipped(Map<String, dynamic> title) {
  for (final course in ['gtr', 'ear']) {
    for (final f in Directory('content/v1/$course').listSync()) {
      final t =
          (jsonDecode((f as File).readAsStringSync())
                  as Map<String, dynamic>)['title']
              as Map<String, dynamic>;
      if (t['en'] == title['en'] && t['tr'] == title['tr']) return true;
    }
  }
  return false;
}
