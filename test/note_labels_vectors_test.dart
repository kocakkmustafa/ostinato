// OST-066 R4 (O2-137): the Dart note labels must give the expected answer on
// every case of the ONE shared vector file that the Rust port
// (`rust/parity/tests/r4_notes.rs`) is also tested against.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'support/listening_vectors.dart';
import 'support/note_labels_eval.dart';

const _file = 'rust/parity/fixtures/note_labels.v1.json';

void main() {
  final product =
      jsonDecode(
            File('assets/config/guitar-observation.v2.json').readAsStringSync(),
          )
          as Json;
  final defaults = {
    'pitchGate': product['pitchGate'],
    'guard': product['guard'],
  };

  if (writeVectors) {
    test('write', () {
      final cases = buildNoteLabelCases(defaults);
      writeVectorFile(_file, {
        'note':
            'O2-137: note labels, answers written by the Dart code '
            '(test/note_labels_vectors_test.dart, WRITE_VECTORS).',
        'defaults': defaults,
      }, cases);
    });
    return;
  }

  final doc = jsonDecode(File(_file).readAsStringSync()) as Json;
  final cases = (doc['cases'] as List).cast<Json>();

  test('the file uses the limits of the product', () {
    expect(doc['defaults'], defaults);
  });

  test('every label and reason has a case', () {
    Set<Object?> seen(List<String> kinds, String field) => {
      for (final c in cases)
        if (kinds.contains(c['kind'])) (c['expect'] as Json)[field],
    }..remove(null);
    expect(seen(['single'], 'verdict'), {
      'match',
      'differentNote',
      'noVerdict',
    });
    expect(
      seen(['single', 'observe'], 'reason'),
      {
        'observed',
        'insufficientSamples',
        'tooQuiet',
        'notPeriodic',
        'attackWindow',
        'coachSpeaking',
        'unstablePitch',
        'ambiguousCenter',
        'invalidSamples',
        'clippedSignal',
        'multipleSources',
      },
      reason:
          'insufficientReliableWindows cannot be reached: a window that '
          'is not counted always has a reason of its own',
    );
    expect(seen(['verify'], 'verdict'), {
      'correct',
      'differentNote',
      'couldNotHear',
    });
    expect(seen(['verify'], 'reason'), {
      'matched',
      'octaveResolvedToExpected',
      'otherNote',
      'fifthResolved',
      'otherOctave',
      'invalidSamples',
      'insufficientSamples',
      'tooQuiet',
      'notPeriodic',
      'unstablePitch',
      'ambiguous',
    });
    expect({
      for (final c in cases) '${c['kind']} ${c['id']}',
    }, hasLength(cases.length));
  });

  for (final c in cases) {
    test('${c['kind']} ${c['id']}', () {
      final got = evaluateNoteLabel(
        c['kind'] as String,
        c['input'] as Json,
        defaults.cast(),
      );
      expect(firstDifference(c['expect'], got, 1e-4), isNull);
    });
  }
}
