// O2-157: the pitch finder's option `deeperMultiple`, off and on, on ONE shared
// vector file that the Rust copy (`rust/parity/tests/r2_yin_multiple.rs`) is
// tested against too. The `off` answers were written by the class as it was
// before the option existed: the tuner and the practice judge read with it off,
// so they must stay bit for bit as they were.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato_audio/ostinato_audio.dart';

import 'support/listening_vectors.dart';

const _file = 'rust/parity/fixtures/yin_deeper_multiple.v1.json';

/// Sums, products and quotients only, so every machine gets the same bits.
List<double> _signal(Json input) {
  final parts = [
    for (final p in input['parts'] as List)
      (((p as List)[0] as num).toDouble(), (p[1] as num).toDouble()),
  ];
  final noise = (input['noise'] as num).toDouble();
  var seed = 12345;
  return [
    for (var i = 0; i < (input['n'] as int); i++)
      () {
        var sum = 0.0;
        for (final (period, gain) in parts) {
          final turn = i / period;
          sum += gain * (4 * (turn - turn.floorToDouble() - .5).abs() - 1);
        }
        seed = (seed * 1103515245 + 12345) & 0x7fffffff;
        return sum + noise * (seed / 1073741824 - 1);
      }(),
  ];
}

String _bits(double v) => (ByteData(8)..setFloat64(0, v)).buffer
    .asUint8List()
    .map((b) => b.toRadixString(16).padLeft(2, '0'))
    .join();

Json _read(Json input, {required bool on}) {
  double at(String key) => (input[key] as num).toDouble();
  final r = YinPitchSource(
    minHz: at('minHz'),
    maxHz: at('maxHz'),
    threshold: at('threshold'),
    expectedHzPrior: (input['prior'] as num?)?.toDouble(),
    deeperMultiple: on,
  ).analyze(_signal(input), sampleRate: input['rate'] as int, tStartUs: 0);
  return {
    'f0': r.f0Hz == null ? null : _bits(r.f0Hz!),
    'periodicity': _bits(r.periodicity),
  };
}

/// The settings of the three readers: the voice line (until 2026-12-26, kept
/// as cases), the tuner, the judge.
const _voice = {
  'n': 2048,
  'rate': 22050,
  'minHz': 60.0,
  'maxHz': 1100.0,
  'threshold': 0.15,
  'noise': 0.0,
};
const _tuner = {
  'n': 4096,
  'rate': 44100,
  'minHz': 60.0,
  'maxHz': 1400.0,
  'threshold': 0.15,
  'noise': 0.0,
};
final _judge = {..._tuner, 'minHz': 55.0, 'maxHz': 1200.0};

/// The voice line of today: half the window, from 63 Hz.
final _line = {..._voice, 'n': 1024, 'minHz': 63.0};

/// Name, then the settings, then `[period in samples, gain]` of each part.
final Map<String, Json> _cases = {
  for (final (reader, base, scale) in [
    ('voice', _voice, 1.0),
    ('tuner', _tuner, 2.0),
    ('judge', _judge, 2.0),
  ]) ...{
    for (final (name, parts) in const [
      ('plain', [(200.0, 1.0)]),
      ('third is strong', [(67.0, 1.0), (201.0, .25)]),
      ('third is strong, fraction', [(66.8, 1.0), (200.4, .3)]),
      ('second is strong', [(100.0, 1.0), (200.0, .25)]),
      ('second is strong, fraction', [(90.35, 1.0), (180.7, .3)]),
      ('first dip is sure', [(70.0, 1.0), (210.0, .05)]),
      ('multiple is out of reach', [(150.0, 1.0), (450.0, .25)]),
      ('multiple is at the last lag', [(122.66, 1.0), (367.98, .3)]),
      ('two notes', [(80.0, 1.0), (127.0, .3)]),
    ])
      '$reader, $name': {
        ...base,
        'parts': [
          for (final (period, gain) in parts) [period * scale, gain],
        ],
      },
    '$reader, noise over a note': {
      ...base,
      'noise': .25,
      'parts': [
        [80.0 * scale, 1.0],
      ],
    },
    '$reader, noise over a strong third': {
      ...base,
      'noise': .05,
      'parts': [
        [67.0 * scale, 1.0],
        [201.0 * scale, .3],
      ],
    },
    '$reader, noise alone': {...base, 'noise': 1.0, 'parts': <Object>[]},
    '$reader, silence': {...base, 'parts': <Object>[]},
  },
  // Either side of the depth that is believed at once, and of the quarter.
  for (final (name, gain, noise) in const [
    ('a little deeper than the limit', .115, 0.0),
    ('a little less deep than the limit', .12, 0.0),
    ('multiple under a quarter', .25, .18),
    ('multiple over a quarter', .25, .2),
  ])
    'voice, $name': {
      ..._voice,
      'noise': noise,
      'parts': [
        [67.0, 1.0],
        [201.0, gain],
      ],
    },
  // A clean high note whose dip lies between two samples.
  for (final period in const [25.5, 27.5])
    'voice, high note, $period samples': {
      ..._voice,
      'parts': [
        [period, 1.0],
        [period / 2, .6],
        [period / 3, .4],
      ],
    },
  for (final (name, noise, parts) in const [
    ('plain', 0.0, [(200.0, 1.0)]),
    ('third is strong', 0.0, [(67.0, 1.0), (201.0, .25)]),
    ('mains', 0.0, [(367.5, 1.0)]),
    // Ripples of a bright vowel on the way down to the period.
    ('ripples', 0.0, [(172.0, 1.0), (86.0, .8), (9.7, .2)]),
    ('ripples, low', 0.0, [(240.0, 1.0), (120.0, .8), (9.7, .25)]),
    // One period and two are equally clear.
    ('a note in noise', .42, [(84.3, 1.0)]),
    ('a note in more noise', .46, [(84.3, 1.0)]),
    ('a low note in noise', .42, [(171.4, 1.0)]),
    ('noise alone', 1.0, <(double, double)>[]),
    // Each tells one number of the rule from a smaller or a larger one.
    ('a fifth of the lag', .46, [(40.3, 1.0)]),
    ('a dip just as good', .47, [(61.3, 1.0)]),
    ('a dip not as good', .36, [(40.3, 1.0), (80.6, .17)]),
    ('a ripple nearly a tenth away', 0.0, [(96.3, 1.0), (7.3, .2)]),
    ('a dip further than a tenth', 0.0, [(40.3, 1.0), (7.3, .3)]),
  ])
    'line, $name': {
      ..._line,
      'noise': noise,
      'parts': [
        for (final (period, gain) in parts) [period, gain],
      ],
    },
  'judge, prior is the note': {
    ..._judge,
    'prior': 110.0,
    'parts': [
      [134.0, 1.0],
      [402.0, .25],
    ],
  },
  'judge, prior is the third': {
    ..._judge,
    'prior': 330.0,
    'parts': [
      [134.0, 1.0],
      [402.0, .25],
    ],
  },
};

void main() {
  if (writeVectors) {
    test('write', () {
      // An off answer that is there already is kept: it is the old reader's.
      final old = {
        if (File(_file).existsSync())
          for (final c
              in ((jsonDecode(File(_file).readAsStringSync()) as Json)['cases']
                      as List)
                  .cast<Json>())
            c['id']: c,
      };
      writeVectorFile(
        _file,
        {
          'note':
              'O2-157: the option deeperMultiple off and on, bits written by '
              'the Dart code (test/yin_deeper_multiple_vectors_test.dart, '
              'WRITE_VECTORS). The off answers never change with the rule.',
        },
        [
          for (final MapEntry(key: id, value: input) in _cases.entries)
            {
              'id': id,
              'input': input,
              'off': jsonEncode(old[id]?['input']) == jsonEncode(input)
                  ? old[id]!['off']
                  : _read(input, on: false),
              'on': _read(input, on: true),
            },
        ],
      );
    });
    return;
  }

  final doc = jsonDecode(File(_file).readAsStringSync()) as Json;
  final cases = (doc['cases'] as List).cast<Json>();

  test('the file holds the cases of this test', () {
    expect({
      for (final c in cases) c['id']: c['input'],
    }, jsonDecode(jsonEncode(_cases)));
  });

  test('off: every reading is, bit for bit, the one before the option', () {
    for (final c in cases) {
      expect(
        _read(c['input'] as Json, on: false),
        c['off'],
        reason: '${c['id']}',
      );
    }
  });

  test('on: only the readings named here move', () {
    final moved = <String>{};
    for (final c in cases) {
      final on = _read(c['input'] as Json, on: true);
      expect(on, c['on'], reason: '${c['id']}');
      if (jsonEncode(on) != jsonEncode(c['off'])) moved.add(c['id'] as String);
    }
    expect(moved, _moves);
  });

  test('off is the default, and only the voice line turns it on', () {
    expect(YinPitchSource().deeperMultiple, isFalse);
    final users = [
      for (final root in ['lib', 'packages/ostinato_audio/lib', 'rust/src'])
        for (final f in Directory(root).listSync(recursive: true))
          if (f is File &&
              RegExp(
                r'deeperMultiple|deeper_multiple',
              ).hasMatch(f.readAsStringSync()))
            f.path,
    ];
    expect(users..sort(), [
      'lib/app/voice/voice_tracker.dart',
      'packages/ostinato_audio/lib/src/pitch/yin.dart',
      'rust/src/dsp/yin.rs',
    ]);
  });
}

const _moves = {
  'voice, third is strong',
  'voice, third is strong, fraction',
  'voice, second is strong',
  'voice, two notes',
  'voice, noise over a strong third',
  'tuner, third is strong',
  'tuner, third is strong, fraction',
  'tuner, second is strong',
  'tuner, two notes',
  'tuner, noise over a strong third',
  'judge, third is strong',
  'judge, third is strong, fraction',
  'judge, second is strong',
  'judge, multiple is at the last lag',
  'judge, two notes',
  'judge, noise over a strong third',
  'voice, a little less deep than the limit',
  'voice, multiple under a quarter',
  'line, third is strong',
  'line, mains',
  'line, ripples',
  'line, ripples, low',
  'line, a note in noise',
  'line, a note in more noise',
  'line, a low note in noise',
  'line, a fifth of the lag',
  'line, a dip just as good',
  'line, a ripple nearly a tenth away',
  'judge, prior is the note',
  'judge, prior is the third',
};
