// OST-067 R5 (O2-139): the Dart practice judge must give the expected answer
// on every case of the shared vector file that the Rust port
// (`rust/parity/tests/r5_judge.rs`) is also tested against.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/practice/loop/practice_judge.dart';
import 'package:ostinato/app/practice/setup/latency_calibration.dart'
    show medianLevelDb;

import 'support/listening_vectors.dart';
import 'support/practice_judge_cases.dart';
import 'support/practice_judge_eval.dart';

const _path = 'rust/parity/fixtures/practice_judge.v1.json';

void main() {
  if (writeVectors) {
    test('write $_path', () {
      writeVectorFile(_path, {
        'note':
            'O2-139: written by the Dart code '
            '(test/practice_judge_vectors_test.dart, WRITE_VECTORS).',
      }, buildJudgeCases());
    });
    return;
  }
  final doc = jsonDecode(File(_path).readAsStringSync()) as Json;
  final cases = (doc['cases'] as List).cast<Json>();
  test('case ids are unique', () {
    expect({for (final c in cases) c['id']}, hasLength(cases.length));
  });
  // JSON has no NaN; the Rust half asserts the same two answers.
  test('a level that is not a number', () {
    final m = HearingMonitor()..observeLevel(double.nan);
    expect(m.meter, 1);
    expect(medianLevelDb([-60, -50, -double.nan]), -50);
  });
  for (final c in cases) {
    test('${c['id']}', () {
      final got = evaluateJudge(c['kind'] as String, c['input'] as Json);
      // Another machine may differ in the last bit of `sin` or `log`.
      expect(firstDifference(c['expect'], got, 1e-9), isNull);
      if (c['kind'] == 'judge') {
        expect(
          (c['input'] as Json)['noteStarts'],
          judgeNoteStarts(c['input'] as Json)?['noteStarts'],
        );
      }
    });
  }
}
