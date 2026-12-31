// OS-06: what the package holds of a language file is smaller than the file of
// the repository: ids of 12 signs, and of English and Turkish only the plural
// forms. This test reads the packed form the way the app does and finds every
// text of the table, in all 14 languages, as the repository has it.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_message_ids.dart';
import 'package:ostinato/app/app_translation_catalog.dart';

import '../tool/l10n_compact/compact_json.dart';

const _courses = ['gtr', 'ear', 'voc', 'pno'];

String _source(String name) =>
    File('assets/l10n/$name.json').readAsStringSync();

Map<String, dynamic> _messages(String source) =>
    (jsonDecode(source) as Map<String, dynamic>)['messages']
        as Map<String, dynamic>;

AppTranslations _load(String tag, String Function(String) pack) {
  final Locale locale = localeForLanguageTag(tag);
  final whole = sourceLanguages.contains(tag);
  return AppTranslations(
    locale,
    AppTranslations.fromJson(locale, jsonDecode(pack(_source(tag)))).messages,
    {
      if (!whole)
        for (final course in _courses)
          ...AppTranslations.fromJson(
            locale,
            jsonDecode(pack(_source('$tag.$course'))),
          ).messages,
    },
  );
}

void main() {
  test('no two texts share the short id', () {
    final ids = {...appMessageIds.values, ...appMessagePluralSources.keys};
    expect(ids.length, greaterThan(12000));
    expect({
      for (final id in ids) id.substring(0, packedIdLength),
    }, hasLength(ids.length));
    // The loader finds whole plural ids among the ones with a placeholder.
    expect(
      appMessagePlaceholders.keys,
      containsAll(appMessagePluralSources.keys),
    );
  });

  for (final tag in supportedLanguageTags) {
    test('$tag: every text and plural reads as from the whole file', () {
      final whole = _load(tag, (s) => s);
      final packed = _load(tag, packedCatalogJson);
      var differing = 0;
      for (final MapEntry(key: (en, tr), value: id) in appMessageIds.entries) {
        final values = {
          for (final name in (appMessagePlaceholders[id] ?? const {}).keys)
            name: '7',
        };
        for (final count in [
          null,
          if (appMessagePluralSources.containsKey(id)) ...[0, 1, 2, 5, 11],
        ]) {
          String read(AppTranslations t) =>
              t.text(en, tr, values: values, pluralCount: count);
          if (read(packed) != read(whole)) differing++;
        }
      }
      expect(differing, 0);
    });
  }

  test('English and Turkish leave out only what the app carries itself', () {
    for (final (tag, own) in [
      ('en', ((String, String) p) => p.$1),
      ('tr', ((String, String) p) => p.$2),
    ]) {
      final pairs = {for (final e in appMessageIds.entries) e.value: e.key};
      final source = _messages(_source(tag));
      final packed = _messages(packedCatalogJson(_source(tag)));
      var left = 0;
      for (final MapEntry(key: id, :value) in source.entries) {
        if (packed.containsKey(id.substring(0, packedIdLength))) continue;
        left++;
        expect(value, own(pairs[id]!), reason: '$tag $id');
      }
      expect(left, greaterThan(12000));
      expect(packed, isNotEmpty, reason: 'the plural forms stay');
    }
  });

  test('bites: two ids with one beginning stop the build', () {
    String catalog(String second) => jsonEncode({
      'schemaVersion': 1,
      'locale': 'de',
      'messages': {'0123456789ab0000': 'a', second: 'b'},
    });
    expect(
      () => packedCatalogJson(catalog('0123456789ab1111')),
      throwsStateError,
    );
    expect(_messages(packedCatalogJson(catalog('0123456789ac1111'))), {
      '0123456789ab': 'a',
      '0123456789ac': 'b',
    });
  });
}
