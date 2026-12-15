// YENİ-20 artığı: hiçbir kaynağın kullanmadığı iki ileti kimliği katalogdan
// (kimlik tablosu + dil dosyaları) çıkarıldı; geri gelmemeli.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_message_ids.dart';
import 'package:ostinato/app/app_translation_catalog.dart';

const _orphans = ['0b453d0d09f5dd1d', 'b5b3f089d44db8bc'];

void main() {
  test('the two orphan message ids are gone from the id table', () {
    expect(
      appMessageIds.values.toSet().intersection(_orphans.toSet()),
      isEmpty,
    );
  });

  test('every supported language has its main l10n file', () {
    // Dil listesi koddan türetilir: yeni dil eklenince test sebepsiz kırılmaz,
    // dosyası eksik dil ise sessizce atlanmaz.
    expect(supportedLanguageTags, isNotEmpty);
    for (final tag in supportedLanguageTags) {
      expect(
        File('assets/l10n/$tag.json').existsSync(),
        isTrue,
        reason: 'assets/l10n/$tag.json is missing',
      );
    }
  });

  test('the two orphan message ids are gone from every l10n file', () {
    // Ana dil dosyaları + kurs başına bölünmüş *.ear/.gtr/.pno/.voc.json.
    final files = Directory('assets/l10n')
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.json'))
        .toList();
    expect(files, isNotEmpty);
    expect(
      files.length,
      greaterThanOrEqualTo(supportedLanguageTags.length),
    );
    for (final f in files) {
      final data = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
      for (final id in _orphans) {
        expect(data.containsKey(id), isFalse, reason: '${f.path} has $id');
      }
    }
  });
}
