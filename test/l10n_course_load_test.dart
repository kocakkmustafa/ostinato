// YENİ-13 review fix: a language load alone brings every shipped course's
// lesson text (no screen path depends on ensureCourse).
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_translation_catalog.dart';

class _DiskBundle extends CachingAssetBundle {
  final requested = <String>[];
  final failFirst = <String>{};

  @override
  Future<ByteData> load(String key) async {
    requested.add(key);
    if (failFirst.remove(key)) throw FlutterError('transient $key');
    return ByteData.sublistView(File(key).readAsBytesSync());
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final golden =
      jsonDecode(
            File('test/fixtures/l10n_course_golden.v1.json').readAsStringSync(),
          )
          as Map<String, dynamic>;
  final samples = (golden['samples'] as List).cast<Map<String, dynamic>>();
  final de = (golden['translations'] as Map)['de'] as Map<String, dynamic>;
  final mainDe =
      (jsonDecode(File('assets/l10n/de.json').readAsStringSync())
              as Map<String, dynamic>)['messages']
          as Map<String, dynamic>;
  Map<String, dynamic> courseOnly(String course) => samples.firstWhere(
    (s) => s['course'] == course && !mainDe.containsKey(s['id']),
  );

  test('de: load alone translates a gtr and an ear lesson title', () async {
    final t = await AppTranslationsDelegate(
      bundle: _DiskBundle(),
    ).load(localeForLanguageTag('de'));
    for (final course in ['gtr', 'ear']) {
      final s = courseOnly(course);
      final got = t.text(s['en'] as String, s['tr'] as String);
      expect(got, de[s['id']], reason: course);
      expect(got, isNot(s['en']), reason: '$course fell back to English');
    }
  });

  test('a failed course read is retried by the next call', () async {
    AppCatalogLoadDiagnostics.resetForTest();
    final bundle = _DiskBundle()..failFirst.add('assets/l10n/fr.gtr.json');
    final t = await AppTranslationsDelegate(
      bundle: bundle,
    ).load(localeForLanguageTag('fr'));
    final s = courseOnly('gtr');
    expect(t.text(s['en'] as String, s['tr'] as String), s['en']);
    await AppTranslationsDelegate.ensureCourse('gtr', bundle: bundle);
    expect(
      t.text(s['en'] as String, s['tr'] as String),
      ((golden['translations'] as Map)['fr'] as Map)[s['id']],
    );
  });
}
