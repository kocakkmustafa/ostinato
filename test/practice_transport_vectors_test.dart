// OST-068 R6 dilim 3b: Dart <-> Rust eşitliğinin Dart yarısı (PracticeTransport).
// Paylaşılan vektör dosyasındaki her vakada Dart uygulaması beklenen çıkışı
// vermelidir; Rust yarısı `rust/parity/tests/practice_transport.rs` aynı
// dosyayı okur.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'support/practice_transport_eval.dart';

const _file = 'rust/parity/fixtures/practice_transport.v1.json';
const _caseCount = 45;

void main() {
  final doc =
      jsonDecode(File(_file).readAsStringSync()) as Map<String, dynamic>;
  final cases = (doc['cases'] as List).cast<Map<String, dynamic>>();

  test('vektör dosyası sürüm 1 ve tam $_caseCount vaka içerir', () {
    expect(doc['version'], 1);
    expect(cases.length, _caseCount);
    final ids = cases.map((c) => c['id']).toSet();
    expect(ids.length, cases.length, reason: 'vaka kimlikleri tekil');
  });

  for (final c in cases) {
    test('transport ${c['id']}', () {
      final actual = jsonDecode(
        jsonEncode(evaluateTransport(c['input'] as Map<String, dynamic>)),
      );
      expect(actual, c['expect']);
    });
  }

  test('döngülü, döngüsüz, bekleme ve geçersiz vakalar bulunur', () {
    bool any(bool Function(Map<String, dynamic>) f) =>
        cases.any((c) => f(c['input'] as Map<String, dynamic>));
    expect(any((i) => i['loop'] != null), isTrue);
    expect(any((i) => i['loop'] == null), isTrue);
    expect(any((i) => i['wait_mode'] == true), isTrue);
    expect(cases.any((c) => (c['expect'] as Map)['ok'] == false), isTrue);
  });
}
