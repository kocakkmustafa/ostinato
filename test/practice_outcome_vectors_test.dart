// OST-068 R6 dilim 3a: Dart <-> Rust eşitliğinin Dart yarısı. Paylaşılan vektör
// dosyasındaki her vakada Dart uygulaması beklenen çıkışı vermelidir; Rust
// yarısı `rust/parity/tests/practice_outcome.rs` aynı dosyayı okur.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'support/practice_outcome_eval.dart';

const _file = 'rust/parity/fixtures/practice_outcome.v1.json';
const _caseCount = 79;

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
    test('${c['kind']} ${c['id']}', () {
      final actual = jsonDecode(
        jsonEncode(
          evaluate(c['kind'] as String, c['input'] as Map<String, dynamic>),
        ),
      );
      expect(actual, c['expect']);
    });
  }
}
