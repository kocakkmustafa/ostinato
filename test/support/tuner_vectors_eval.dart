// Tuner vectors (OST-066 R4, O2-137): the Dart answer for one case, and the
// list of cases. Rust half: `rust/parity/tests/r4_tuner_guidance.rs`.
import 'package:ostinato/app/audio/guitar_note_observation_controller.dart';
import 'package:ostinato/app/tuner/tuner_analysis.dart';
import 'package:ostinato/app/tuner/tuner_guidance.dart';
import 'package:ostinato/app/tuner/tunings.dart';
import 'package:ostinato_audio/ostinato_audio.dart';

import 'listening_vectors.dart';

Json _readout(TunerReadout r) => {
  'kind': r.kind.name,
  'string': r.stringIndex,
  'target': r.targetMidi,
  'cents': r.cents,
  'nearest': r.nearestMidi,
  'direction': r.direction.name,
  'reason': r.reason?.name,
};

Json _measurement(TuningMeasurement m) => {
  'hz': m.f0Hz,
  'midi': m.midi,
  'cents': m.centsFromNearest,
  'spread': m.spreadCents,
  'readings': m.readings.length,
  'late': m.fromLateReadings,
  'attack': m.attackIndex,
  'b': m.inharmonicityB,
  'partials': [for (final r in m.readings) r.partials],
};

TunerReadout _guide(Json i) {
  final refusal = i['refusal'] as String?;
  final hz = i['hz'] as num?;
  return guideTuner(
    mode: TunerMode.values.byName(i['mode'] as String),
    preset: TuningPresets.byId(i['preset'] as String),
    reading: hz == null
        ? null
        : TunerPitch(
            f0Hz: hz.toDouble(),
            confident: i['confident'] as bool? ?? true,
          ),
    refusal: refusal == null ? null : TunerRefusal.values.byName(refusal),
    selectedString: i['selected'] as int?,
    a4Hz: (i['a4'] as num? ?? 440).toDouble(),
    toleranceCents: (i['tolerance'] as num? ?? kDefaultTunerToleranceCents)
        .toDouble(),
  );
}

/// The Dart answer; `{error: true}` where Dart throws.
Json evaluateTuner(String kind, Json i) {
  try {
    return _evaluate(kind, i);
  } on TypeError {
    rethrow; // a wrong case, not an answer
  } on Error {
    return {'error': true};
  }
}

Json _evaluate(String kind, Json i) {
  switch (kind) {
    case 'guide':
      return _readout(_guide(i));
    case 'session':
      final preset = TuningPresets.byId(i['preset'] as String);
      final session = TunerSessionState(
        preset,
        confirmations: i['confirmations'] as int? ?? 2,
      );
      return {
        'steps': [
          for (final step in (i['steps'] as List).cast<Json>())
            () {
              final select = step['select'] as int?;
              if (select != null) session.select(select);
              final confirmed =
                  select == null &&
                  session.apply(_guide({'preset': preset.id, ...step}));
              return {
                'new': confirmed,
                'states': [for (final s in session.states) s.name].join(' '),
                'focus': session.focus,
                'done': session.inTuneCount,
                'all': session.allInTune,
              };
            }(),
        ],
      };
    case 'state':
      return {
        'next': nextNoteTuning(
          NoteTuning.values.byName(i['current'] as String),
          (i['cents'] as num).toDouble(),
        ).name,
      };
    case 'presets':
      return {
        'presets': [
          for (final p in TuningPresets.all)
            {
              'id': p.id,
              'midis': p.midis,
              'names': [
                for (var s = 0; s < p.stringCount; s++) p.noteName(s),
              ].join(' '),
              'bufferMs': tunerBufferMs(p.instrument.profile),
            },
        ],
      };
    case 'names':
      return {
        'names': [
          for (var m = 0; m < 128; m++)
            '${midiNoteName(m)} ${midiNoteName(m, flats: true)}',
        ].join(' '),
      };
    case 'note_hz':
      final hz = midiToHz(i['midi'] as num, a4Hz: (i['a4'] as num).toDouble());
      return {
        'hz': hz,
        'cents': 100 * hzToMidi(hz, a4Hz: (i['a4'] as num).toDouble()),
      };
  }
  final samples = buildSignal(i['signal'] as Json);
  final rate = i['rate'] as int? ?? (i['signal'] as Json)['rate'] as int;
  final floor = (i['floor'] as num?)?.toDouble();
  if (kind == 'session_tuning') {
    final m = measureSessionTuning(samples, rate, floor ?? -70);
    return {if (m != null) ..._measurement(m)};
  }
  final profile = TunerInstrument.values
      .byName(i['profile'] as String? ?? 'guitar')
      .profile;
  final a4 = (i['a4'] as num? ?? 440).toDouble();
  if (kind == 'measure') {
    final r = PreciseTuner(profile: profile, referenceA4Hz: a4).measure(
      samples,
      sampleRate: rate,
      roomFloorDb: floor,
      targetHz: (i['target'] as num?)?.toDouble(),
    );
    final m = r.measurement;
    return m == null ? {'refusal': r.refusal!.name} : _measurement(m);
  }
  assert(kind == 'analyze');
  final a = analyzeTunerBuffer(
    samples,
    sampleRate: rate,
    profile: profile,
    roomFloorDb: floor,
    a4Hz: a4,
  );
  return {
    'hz': a.reading?.f0Hz,
    'confident': a.reading?.confident,
    'refusal': a.refusal?.name,
  };
}

/// All cases; only used to write the file again.
List<Json> buildTunerCases() {
  final cases = <Json>[];
  void add(String kind, String id, Json input) => cases.add({
    'kind': kind,
    'id': id,
    'input': jsonCopy(input),
    'expect': evaluateTuner(kind, jsonCopy(input)),
  });
  void limit(
    String kind,
    String id,
    Json input,
    List<Object> path,
    num lo,
    num hi,
    String Function(Json answer) label,
  ) {
    final pair = besideLimit(
      input,
      path,
      lo,
      hi,
      (i) => label(evaluateTuner(kind, i)),
    );
    add(kind, '$id before', pair[0]);
    add(kind, '$id after', pair[1]);
  }

  add('presets', 'all', const {});
  add('names', 'all', const {});
  for (final midi in [23, 40, 69, 40.25]) {
    for (final a4 in [415, 440, 442.5]) {
      add('note_hz', '$midi @$a4', {'midi': midi, 'a4': a4});
    }
  }

  // Advice: every change of the advice between two notes, on both sides.
  String advice(Json a) =>
      '${a['kind']} ${a['string']} ${a['direction']} ${a['nearest']}';
  void scan(String id, Json base, double from, double to) {
    Json input(double midi) => {...base, 'hz': noteHz(midi)};
    // Off the quarter-tone grid, so that no scan point sits on a limit.
    var last = from + .013;
    for (var m = last + .1; m < to; m += .1) {
      final a = advice(evaluateTuner('guide', input(last)));
      if (a != advice(evaluateTuner('guide', input(m)))) {
        limit(
          'guide',
          '$id near ${m.toStringAsFixed(1)}',
          input(last),
          ['hz'],
          noteHz(last),
          noteHz(m),
          advice,
        );
      }
      last = m;
    }
  }

  scan('auto guitar', {'mode': 'auto', 'preset': 'guitar.standard'}, 26, 72);
  scan('auto ukulele', {'mode': 'auto', 'preset': 'ukulele.standard'}, 54, 72);
  scan('auto bass', {'mode': 'auto', 'preset': 'bass.five'}, 18, 48);
  scan(
    'manual',
    {'mode': 'manual', 'preset': 'guitar.standard', 'selected': 1},
    30,
    60,
  );
  scan(
    'chromatic',
    {'mode': 'chromatic', 'preset': 'guitar.standard'},
    59.5,
    62,
  );
  scan(
    'a4 432',
    {'mode': 'auto', 'preset': 'guitar.dadgad', 'a4': 432, 'tolerance': 2},
    49,
    58,
  );
  for (final p in TuningPresets.all) {
    for (final (s, midi) in p.midis.indexed) {
      for (final off in const [-.4, -.03, 0.0, .03, .4, 1.4]) {
        if (off != 0 && s.isOdd) continue;
        add('guide', '${p.id} string $s ${off * 100}', {
          'mode': 'auto',
          'preset': p.id,
          'hz': noteHz(midi + off),
        });
      }
    }
  }
  const plain = {'mode': 'auto', 'preset': 'guitar.standard'};
  add('guide', 'nothing yet', plain);
  for (final r in TunerRefusal.values) {
    add('guide', 'refused ${r.name}', {...plain, 'refusal': r.name});
  }
  add('guide', 'not confident', {...plain, 'hz': 110, 'confident': false});
  add('guide', 'zero', {...plain, 'hz': 0});
  add('guide', 'below zero', {...plain, 'hz': -110});
  for (final s in [null, -1, 6, 5]) {
    add('guide', 'manual string $s', {
      ...plain,
      'mode': 'manual',
      'selected': s,
      'hz': 330,
    });
  }

  // Progress of the strings.
  Json at(num midi, [Json more = const {}]) => {
    'mode': 'auto',
    'hz': noteHz(midi),
    ...more,
  };
  add('session', 'all six', {
    'preset': 'guitar.standard',
    'steps': [
      for (final m in [40, 45, 50, 55, 59, 64]) ...[at(m), at(m)],
      at(40),
      at(40.3),
    ],
  });
  add('session', 'one lucky reading', {
    'preset': 'guitar.standard',
    'steps': [
      at(45),
      at(50),
      at(45),
      {'mode': 'auto'},
      at(45),
      at(45),
      at(45.2),
      at(44.8),
      at(46.6),
    ],
  });
  add('session', 'broken by a refusal', {
    'preset': 'guitar.standard',
    'steps': [
      at(45),
      {'mode': 'auto', 'refusal': 'tooQuiet'},
      at(45),
      at(45, {'confident': false}),
      at(45),
      at(45),
      {'select': 3},
      {'select': 9},
      {'select': -1},
      at(33, {'mode': 'manual', 'selected': 1}),
    ],
  });
  add('session', 'streak broken by other answers', {
    'preset': 'guitar.standard',
    'steps': [
      for (final broken in [
        at(33, {'mode': 'manual', 'selected': 1}),
        at(57, {'mode': 'manual', 'selected': 1}),
        at(52, {'mode': 'manual', 'selected': 1}),
        at(45, {'mode': 'manual'}),
      ]) ...[
        at(45, {'mode': 'manual', 'selected': 1}),
        broken,
      ],
      at(45, {'mode': 'manual', 'selected': 1}),
      at(45, {'mode': 'manual', 'selected': 1}),
    ],
  });
  add('session', 'wraps around', {
    'preset': 'ukulele.standard',
    'steps': [
      for (final m in [69, 67, 64, 60]) ...[at(m), at(m)],
    ],
  });
  add('session', 'one confirmation', {
    'preset': 'bass.four',
    'confirmations': 1,
    'steps': [at(33), at(33.5), at(33)],
  });

  // State of the session tuning with its 2 cent margin.
  for (final current in NoteTuning.values) {
    for (final edge in [18, 20, 22, 28, 30, 32]) {
      for (final step in [-1e-6, 0, 1e-6]) {
        add('state', '${current.name} $edge $step', {
          'current': current.name,
          'cents': edge + step,
        });
      }
    }
    for (final c in [0, 25, 50]) {
      add('state', '${current.name} $c', {'current': current.name, 'cents': c});
    }
  }

  // Measurement at the rates of real phones.
  Json pluck(
    num midi, {
    int rate = 44100,
    int ms = 1600,
    int from = 200,
    double amp = .35,
    int count = 6,
    double glide = 0,
  }) => {
    'rate': rate,
    'n': rate * ms ~/ 1000,
    'tones': partials(
      noteHz(midi),
      amp: amp,
      count: count,
      from: rate * from ~/ 1000,
      decay: 1.5,
      glide: glide,
    ),
    'noise': [.0004, 5],
  };
  String result(Json a) =>
      '${a['refusal']} ${a['late']} ${a['confident']} ${a['midi']} '
      '${a.isEmpty} ${a['error']}';
  for (final rate in [44100, 48000]) {
    for (final midi in [40, 45.12, 50, 55, 59, 64, 63.7]) {
      add('session_tuning', '$midi @$rate', {
        'signal': pluck(midi, rate: rate),
      });
    }
    for (final (profile, midi, ms) in const [
      ('guitar', 40.0, 1600),
      ('guitar', 64.06, 1600),
      ('bass', 28.0, 2600),
      ('bass', 43.1, 2600),
      ('ukulele', 60.0, 1600),
      ('ukulele', 69.0, 1600),
    ]) {
      final signal = pluck(midi, rate: rate, ms: ms);
      add('analyze', '$profile $midi @$rate', {
        'signal': signal,
        'profile': profile,
      });
      add('measure', '$profile $midi @$rate', {
        'signal': signal,
        'profile': profile,
        'target': noteHz(midi.round()),
      });
    }
  }
  final a2 = {'signal': pluck(45)};
  add('session_tuning', 'nothing', {
    'signal': {'rate': 44100, 'n': 0},
  });
  add('session_tuning', 'silence', {
    'signal': {'rate': 44100, 'n': 70560},
  });
  add('session_tuning', 'rate 0', {...a2, 'rate': 0});
  add('measure', 'not a number', {
    'signal': {
      ...pluck(45),
      'set': [
        [9, 1, 'nan'],
      ],
    },
  });
  add('analyze', 'noise', {
    'signal': {
      'rate': 44100,
      'n': 70560,
      'noise': [.3, 5],
    },
  });
  add('analyze', 'reference 432', {...a2, 'a4': 432});
  add('analyze', 'attack at the start', {'signal': pluck(45, from: 0)});
  Json glided(double g) => {
    'signal': {
      'rate': 44100,
      'n': 70560,
      'tones': partials(110, from: 8820, glide: g),
    },
  };
  for (final kind in ['measure', 'analyze']) {
    // Slowly rising pitch: first agreed, then only the later readings.
    var steady = .00001, moving = .02;
    String label(double g) => result(evaluateTuner(kind, jsonCopy(glided(g))));
    final first = label(steady);
    while (moving - steady > 1e-6) {
      final mid = (steady + moving) / 2;
      label(mid) == first ? steady = mid : moving = mid;
    }
    add(kind, 'later readings before', glided(steady));
    add(kind, 'later readings after', glided(moving));
  }
  add('analyze', 'one partial', {'signal': pluck(45, count: 1)});
  for (final kind in ['session_tuning', 'measure', 'analyze']) {
    limit(kind, 'room floor', a2, ['floor'], -70.0, 0.0, result);
    limit(kind, 'length', a2, ['signal', 'n'], 30000, 70560, result);
  }
  add('measure', 'first partial off', {
    'signal': {
      'rate': 44100,
      'n': 70560,
      'tones': [
        {'hz': 113.0, 'amp': .3, 'from': 8820},
        for (var k = 2; k < 6; k++)
          {'hz': 110.0 * k, 'amp': .3 / k, 'from': 8820},
      ],
    },
  });
  final noisy = withValue(a2, ['signal', 'noise', 0], .0004);
  limit(
    'measure',
    'noise level',
    noisy,
    ['signal', 'noise', 0],
    .0004,
    .6,
    result,
  );
  limit(
    'analyze',
    'noise level',
    noisy,
    ['signal', 'noise', 0],
    .0004,
    .6,
    result,
  );
  // The attack must be 20 ms inside the buffer to be trusted.
  limit(
    'analyze',
    'attack seen',
    {
      'signal': {
        'rate': 44100,
        'n': 70560,
        'tones': [
          {'hz': 110.0, 'amp': .3, 'from': 100, 'decay': 1.5},
          {'hz': 220.0, 'amp': .15, 'from': 100, 'decay': 1.5},
          {'hz': 330.0, 'amp': .1, 'from': 100, 'decay': 1.5},
          {'hz': 440.0, 'amp': .07, 'from': 100, 'decay': 1.5},
        ],
        'set': [
          [0, 100, 0],
        ],
      },
    },
    ['signal', 'set', 0, 1],
    100,
    9000,
    result,
  );
  return cases;
}
