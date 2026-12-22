// OST-066 R4 (O2-137): tuner advice, string progress and the measurements
// behind them must give the expected answer on every case of the ONE shared
// vector file that the Rust port (`rust/parity/tests/r4_tuner_guidance.rs`) is
// also tested against.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/audio/guitar_note_observation_controller.dart';
import 'package:ostinato/app/tuner/tuner_guidance.dart';

import 'support/listening_vectors.dart';
import 'support/tuner_vectors_eval.dart';

const _file = 'rust/parity/fixtures/tuner_guidance.v1.json';

void main() {
  if (writeVectors) {
    test('write', () {
      writeVectorFile(_file, {
        'note':
            'O2-137: tuner advice and measurement, answers written by the Dart '
            'code (test/tuner_guidance_vectors_test.dart, WRITE_VECTORS).',
      }, buildTunerCases());
    });
    return;
  }

  final doc = jsonDecode(File(_file).readAsStringSync()) as Json;
  final cases = (doc['cases'] as List).cast<Json>();

  test('every advice, direction and state has a case', () {
    Set<Object?> seen(String kind, String field) => {
      for (final c in cases)
        if (c['kind'] == kind) (c['expect'] as Json)[field],
    }..remove(null);
    expect(seen('guide', 'kind'), {
      for (final k in TunerReadoutKind.values) k.name,
    });
    expect(seen('guide', 'direction'), {
      for (final d in TuneDirection.values) d.name,
    });
    expect(seen('guide', 'reason'), {
      for (final r in CouldNotMeasureReason.values) r.name,
    });
    expect(seen('state', 'next'), {
      for (final t in NoteTuning.values)
        if (t != NoteTuning.unknown) t.name,
    });
    expect(seen('analyze', 'confident'), {true, false});
    expect({
      for (final c in cases) '${c['kind']} ${c['id']}',
    }, hasLength(cases.length));
  });

  for (final c in cases) {
    test('${c['kind']} ${c['id']}', () {
      final got = evaluateTuner(c['kind'] as String, c['input'] as Json);
      expect(firstDifference(c['expect'], got, 1e-4), isNull);
    });
  }
}
