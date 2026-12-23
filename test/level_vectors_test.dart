// OST-068 R6 (O2-142): the Dart level engine must give the expected answer on
// every case of the shared vector file that the Rust port
// (`rust/parity/tests/r6_level.rs`) is also tested against. After a wanted
// change of a rule or a new drill kind: run this file with
// `--dart-define=WRITE_VECTORS=true`, then the Rust half.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'support/level_cases.dart';
import 'support/listening_vectors.dart';

const _path = 'rust/parity/fixtures/level.v1.json';

void main() {
  if (writeVectors) {
    test('write $_path', () {
      writeVectorFile(_path, {
        'note':
            'O2-142: written by the Dart code '
            '(test/level_vectors_test.dart, WRITE_VECTORS).',
      }, buildLevelCases());
    });
    return;
  }
  final doc = jsonDecode(File(_path).readAsStringSync()) as Json;
  final cases = (doc['cases'] as List).cast<Json>();
  test('case ids are unique', () {
    expect({for (final c in cases) c['id']}, hasLength(cases.length));
  });
  for (final c in cases) {
    test('${c['id']}', () {
      final got = evaluateLevel(c['kind'] as String, c['input'] as Json);
      expect(firstDifference(c['expect'], got, 0), isNull);
    });
  }
}
