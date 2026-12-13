// OST-068 R6 dilim 2: Dart <-> Rust eşitliğinin Dart yarısı. Paylaşılan vektör
// dosyasındaki her vakada Dart uygulaması beklenen çıkışı vermelidir; Rust
// yarısı `rust/parity/tests/practice_pure.rs` aynı dosyayı okur.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'support/practice_pure_eval.dart';

const _file = 'rust/parity/fixtures/practice_pure.v1.json';

void main() {
  final doc =
      jsonDecode(File(_file).readAsStringSync()) as Map<String, dynamic>;
  final cases = (doc['cases'] as List).cast<Map<String, dynamic>>();

  test('vektör dosyası sürüm 1 ve en az 30 vaka içerir', () {
    expect(doc['version'], 1);
    expect(cases.length, greaterThanOrEqualTo(30));
    final ids = cases.map((c) => c['id']).toSet();
    expect(ids.length, cases.length, reason: 'vaka kimlikleri tekil');
  });

  for (final c in cases) {
    test('${c['kind']} ${c['id']}', () {
      final input = c['input'] as Map<String, dynamic>;
      if (c['kind'] == 'ladder') {
        expect(ladderGate(input), input['gate'], reason: 'kapı özeti');
      }
      // Beklenen JSON ile aynı türde (int/double) karşılaştırmak için aynı
      // yoldan geçirilir.
      final actual = jsonDecode(
        jsonEncode(evaluate(c['kind'] as String, input)),
      );
      expect(actual, c['expect']);
    });
  }

  test('geçersiz ve geçerli ayrıştırma vakaları ikisini de içerir', () {
    final parse = cases.where((c) => c['kind'] == 'score_parse');
    final ok = parse.where((c) => (c['expect'] as Map)['ok'] == true).length;
    expect(ok, greaterThan(10));
    expect(parse.length - ok, greaterThan(10));
  });
}
