// YENİ-20 artığı: hiçbir kaynağın kullanmadığı iki ileti kimliği katalogdan
// (kimlik tablosu + 14 dil dosyası) çıkarıldı; geri gelmemeli.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_message_ids.dart';

const _orphans = ['0b453d0d09f5dd1d', 'b5b3f089d44db8bc'];

void main() {
  test('the two orphan message ids are gone from the id table', () {
    expect(
      appMessageIds.values.toSet().intersection(_orphans.toSet()),
      isEmpty,
    );
  });

  test('the two orphan message ids are gone from every l10n file', () {
    final files = Directory('assets/l10n')
        .listSync()
        .whereType<File>()
        .where((f) => RegExp(r'/[A-Za-z-]+\d*\.json$').hasMatch(f.path))
        .toList();
    expect(files, hasLength(14));
    for (final f in files) {
      final data = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
      for (final id in _orphans) {
        expect(data.containsKey(id), isFalse, reason: '${f.path} has $id');
      }
    }
  });
}
