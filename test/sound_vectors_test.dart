// OST-067 R5 (O2-138): the Dart latency measurement and sound makers must give
// the expected answer on every case of the two shared vector files that the
// Rust port (`rust/parity/tests/r5_sound.rs`) is also tested against.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'support/listening_vectors.dart';
import 'support/sound_vectors_eval.dart';

const _files = {
  'rust/parity/fixtures/latency.v1.json': buildLatencyCases,
  'rust/parity/fixtures/sound.v1.json': buildSoundCases,
};

void main() {
  for (final MapEntry(key: path, value: build) in _files.entries) {
    if (writeVectors) {
      test('write $path', () {
        writeVectorFile(path, {
          'note':
              'O2-138: written by the Dart code '
              '(test/sound_vectors_test.dart, WRITE_VECTORS).',
        }, build());
      });
      continue;
    }
    final doc = jsonDecode(File(path).readAsStringSync()) as Json;
    final cases = (doc['cases'] as List).cast<Json>();
    test('case ids are unique in $path', () {
      expect({for (final c in cases) c['id']}, hasLength(cases.length));
    });
    for (final c in cases) {
      test('${c['id']}', () {
        final kind = c['kind'] as String;
        final got = evaluateSound(kind, c['input'] as Json);
        // Another machine may differ in the last bit of `sin` or `exp`; that can
        // move a 32-bit output by one step.
        final step = {'passage', 'drill'}.contains(kind) ? 1 / (1 << 24) : 0;
        expect(firstDifference(c['expect'], got, 1e-9 + step), isNull);
      });
    }
  }
}
