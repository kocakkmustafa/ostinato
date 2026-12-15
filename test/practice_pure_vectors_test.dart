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

  test('vektör dosyası sürüm 1 ve tam vaka sayısını içerir', () {
    expect(doc['version'], 1);
    expect(cases.length, 210);
    final perKind = <String, int>{};
    for (final c in cases) {
      perKind.update(c['kind'] as String, (n) => n + 1, ifAbsent: () => 1);
    }
    expect(perKind, {
      'bar_range': 6,
      'guitar_tab_position': 13,
      'ladder': 21,
      'marks': 1,
      'median_of': 5,
      'midi_name': 7,
      'rhythm_remark': 4,
      'rhythm_session': 6,
      'rhythm_tables': 1,
      'score_parse': 125,
      'score_starting_in': 5,
      'tempo': 16,
    });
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
    expect(ok, 62);
    expect(parse.length - ok, 63);
  });
}
