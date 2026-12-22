// Note label vectors (OST-066 R4, O2-137): the Dart answer for one case, and
// the list of cases. Rust half: `rust/parity/tests/r4_notes.rs`.
import 'package:ostinato_audio/ostinato_audio.dart';

import 'listening_vectors.dart';

GuitarSingleNoteConfig _config(Json c) => GuitarSingleNoteConfig(
  windowSize: c['windowSize'] as int,
  hopSize: c['hopSize'] as int,
  minReliableWindows: c['minReliableWindows'] as int,
  minHz: (c['minHz'] as num).toDouble(),
  maxHz: (c['maxHz'] as num).toDouble(),
  yinThreshold: (c['yinThreshold'] as num).toDouble(),
  minPeriodicity: (c['minPeriodicity'] as num).toDouble(),
  minLevelAboveFloorDb: (c['minLevelAboveFloorDb'] as num).toDouble(),
  attackWindowUs: c['attackWindowUs'] as int,
  maxSpreadCents: (c['maxSpreadCents'] as num).toDouble(),
  maxCenterErrorCents: (c['maxCenterErrorCents'] as num).toDouble(),
);

GuitarObservationGuardConfig _guard(Json g) => GuitarObservationGuardConfig(
  maxResidualPowerRatio: (g['maxResidualPowerRatio'] as num).toDouble(),
  minFundamentalPowerRatio: (g['minFundamentalPowerRatio'] as num).toDouble(),
  clippingPeak: (g['clippingPeak'] as num).toDouble(),
  maxClippedFraction: (g['maxClippedFraction'] as num).toDouble(),
  harmonicToleranceCents: (g['harmonicToleranceCents'] as num).toDouble(),
  minAnalysisHz: (g['minAnalysisHz'] as num).toDouble(),
  maxAnalysisHz: (g['maxAnalysisHz'] as num).toDouble(),
  minFftSamples: g['minFftSamples'] as int,
  lowStringMaxMidi: g['lowStringMaxMidi'] as int?,
  lowStringMinOddHarmonicPowerRatio:
      (g['lowStringMinOddHarmonicPowerRatio'] as num?)?.toDouble(),
);

Json _verifierFields(NoteVerifierConfig c) => {
  'skipAfterOnsetMs': c.skipAfterOnsetMs,
  'analysisMs': c.analysisMs,
  'minAnalysisMs': c.minAnalysisMs,
  'yinWindowMs': c.yinWindowMs,
  'yinThreshold': c.yinThreshold,
  'minPeriodicity': c.minPeriodicity,
  'minFrames': c.minFrames,
  'minInlierShare': c.minInlierShare,
  'minHz': c.minHz,
  'maxHz': c.maxHz,
  'matchToleranceCents': c.matchToleranceCents,
  'octaveOddPowerRatio': c.octaveOddPowerRatio,
  'minExplainedShare': c.minExplainedShare,
  'maxExpectedToObservedShare': c.maxExpectedToObservedShare,
  'partialToleranceCents': c.partialToleranceCents,
  'maxPartials': c.maxPartials,
  'maxAnalysisHz': c.maxAnalysisHz,
  'minLevelAboveFloorDb': c.minLevelAboveFloorDb,
  'fifthRival': c.fifthRival,
  'fifthUniqueRatio': c.fifthUniqueRatio,
};

NoteVerifierConfig _verifier(Json? overrides) {
  final c = {..._verifierFields(const NoteVerifierConfig()), ...?overrides};
  double d(String key) => (c[key] as num).toDouble();
  return NoteVerifierConfig(
    skipAfterOnsetMs: c['skipAfterOnsetMs'] as int,
    analysisMs: c['analysisMs'] as int,
    minAnalysisMs: c['minAnalysisMs'] as int,
    yinWindowMs: c['yinWindowMs'] as int,
    yinThreshold: d('yinThreshold'),
    minPeriodicity: d('minPeriodicity'),
    minFrames: c['minFrames'] as int,
    minInlierShare: d('minInlierShare'),
    minHz: d('minHz'),
    maxHz: d('maxHz'),
    matchToleranceCents: d('matchToleranceCents'),
    octaveOddPowerRatio: d('octaveOddPowerRatio'),
    minExplainedShare: d('minExplainedShare'),
    maxExpectedToObservedShare: d('maxExpectedToObservedShare'),
    partialToleranceCents: d('partialToleranceCents'),
    maxPartials: c['maxPartials'] as int,
    maxAnalysisHz: d('maxAnalysisHz'),
    minLevelAboveFloorDb: d('minLevelAboveFloorDb'),
    fifthRival: c['fifthRival'] as bool,
    fifthUniqueRatio: d('fifthUniqueRatio'),
  );
}

/// The Dart answer; `{error: true}` where Dart throws.
Json evaluateNoteLabel(String kind, Json input, Json defaults) {
  try {
    return _evaluate(kind, input, defaults);
  } on TypeError {
    rethrow; // a wrong case, not an answer
  } on Error {
    return {'error': true};
  }
}

Json _evaluate(String kind, Json i, Json defaults) {
  if (kind == 'defaults') {
    return _verifierFields(const NoteVerifierConfig());
  }
  final samples = buildSignal(i['signal'] as Json);
  final rate = i['rate'] as int? ?? (i['signal'] as Json)['rate'] as int;
  final floor = (i['floor'] as num?)?.toDouble();
  if (kind == 'verify') {
    final verifier = GuitarNoteVerifier(
      config: _verifier(i['config'] as Json?),
      referenceA4Hz: (i['a4'] as num? ?? 440).toDouble(),
    );
    final r = verifier.verify(
      samples,
      sampleRate: rate,
      expectedMidi: i['expected'] as int,
      onsetIndex: i['onset'] as int?,
      roomFloorDb: floor,
      tuningOffsetCents: (i['offset'] as num? ?? 0).toDouble(),
    );
    final c = verifier.config;
    return {
      'verdict': r.verdict.name,
      'reason': r.reason.name,
      'hz': r.observedHz,
      'midi': r.observedMidi,
      'cents': r.centsFromExpected,
      if (i['onset'] == null && r.reason != NoteVerdictReason.invalidSamples)
        'attack': verifier.attackLocator.lastUsableAttack(
          samples,
          rate,
          requiredSamples:
              (c.skipAfterOnsetMs * rate / 1000).round() +
              (c.minAnalysisMs * rate / 1000).round(),
        ),
    };
  }
  final config = _config({
    ...defaults['pitchGate'] as Json,
    ...?i['config'] as Json?,
  });
  final start = i['start'] as int? ?? 200000;
  final lastOnset = i['lastOnset'] as int?;
  final coach = i['coach'] as bool? ?? false;
  final expected = i['expected'] as int?;
  if (kind == 'single' && expected != null) {
    final r = GuitarSingleNoteEvaluator(config: config).evaluate(
      samples,
      sampleRate: rate,
      tStartUs: start,
      expectedMidi: expected,
      roomFloorDb: floor ?? -60,
      lastOnsetTUs: lastOnset,
      coachSpeaking: coach,
    );
    return {
      'verdict': r.verdict.name,
      'reason': r.reason.name,
      'total': r.totalWindows,
      'reliable': r.reliableWindows,
      'hz': r.observedHz,
      'midi': r.observedMidi,
      'cents': r.signedCentsFromTarget,
    };
  }
  final GuitarNoteObservationResult r;
  if (kind == 'single') {
    r = GuitarSingleNoteEvaluator(config: config).observe(
      samples,
      sampleRate: rate,
      tStartUs: start,
      roomFloorDb: floor ?? -60,
      lastOnsetTUs: lastOnset,
      coachSpeaking: coach,
    );
  } else {
    r =
        GuitarPitchObserver(
          config: config,
          guard: _guard({
            ...defaults['guard'] as Json,
            ...?i['guard'] as Json?,
          }),
        ).observe(
          samples,
          sampleRate: rate,
          tStartUs: start,
          roomFloorDb: floor ?? -60,
          lastOnsetTUs: lastOnset,
        );
  }
  return {
    'reason': r.reason.name,
    'total': r.totalWindows,
    'reliable': r.reliableWindows,
    'hz': r.observation?.hz,
    'midi': r.observation?.midi,
    'cents': r.observation?.centsFromCenter,
  };
}

String _labelOf(Json answer) =>
    '${answer['verdict']}/${answer['reason']}/${answer['error']}';

/// All cases; only used to write the file again.
List<Json> buildNoteLabelCases(Json defaults) {
  final cases = <Json>[];
  void add(String kind, String id, Json input) => cases.add({
    'kind': kind,
    'id': id,
    'input': jsonCopy(input),
    'expect': evaluateNoteLabel(kind, jsonCopy(input), defaults),
  });
  void limit(
    String kind,
    String id,
    Json input,
    List<Object> path,
    num lo,
    num hi,
  ) {
    final pair = besideLimit(
      input,
      path,
      lo,
      hi,
      (i) => _labelOf(evaluateNoteLabel(kind, i, defaults)),
    );
    add(kind, '$id before', pair[0]);
    add(kind, '$id after', pair[1]);
  }

  Json tone(num midi, {int rate = 44100, int n = 8192, double amp = .3}) => {
    'rate': rate,
    'n': n,
    'tones': partials(noteHz(midi), amp: amp),
  };
  Json noise(double amp, {int n = 8192, int rate = 44100}) => {
    'rate': rate,
    'n': n,
    'noise': [amp, 7],
  };

  add('defaults', 'verifier', const {});

  // Single note against a target, and without one.
  for (final rate in [16000, 44100, 48000]) {
    for (final midi in [40, 45, 50, 55, 59, 64, 76]) {
      final signal = tone(midi, rate: rate);
      add('single', 'match $midi @$rate', {'signal': signal, 'expected': midi});
      for (final off in [-12, 1]) {
        add('single', '$midi for ${midi + off} @$rate', {
          'signal': signal,
          'expected': midi + off,
        });
      }
      add('observe', 'string $midi @$rate', {'signal': signal});
    }
  }
  final a3 = tone(57);
  final single = {'signal': a3, 'expected': 57};
  add('single', 'no target', {'signal': a3});
  add('single', 'coach', {...single, 'coach': true});
  add('single', 'noise', {'signal': noise(.2), 'expected': 57});
  add('single', 'silence', {
    'signal': {'rate': 44100, 'n': 8192},
    'expected': 57,
  });
  add('single', 'expected 128', {...single, 'expected': 128});
  add('single', 'expected -1', {...single, 'expected': -1});
  add('single', 'rate 0', {...single, 'rate': 0});
  for (final bad in <String, num>{
    'windowSize': 0,
    'hopSize': 0,
    'minReliableWindows': 1,
    'minHz': 0,
    'maxHz': 70,
    'yinThreshold': 1,
    'minPeriodicity': 1.1,
    'maxSpreadCents': 0,
    'maxCenterErrorCents': 0,
  }.entries) {
    add('single', 'config ${bad.key} ${bad.value}', {
      ...single,
      'config': {bad.key: bad.value},
    });
  }
  // One reliable window, then a break: the first refusal is the reason.
  add('single', 'half a note', {
    'signal': {
      'rate': 44100,
      'n': 8192,
      'tones': [
        {'hz': 220, 'amp': .3, 'to': 4096},
      ],
    },
    'expected': 57,
  });
  add('single', 'note change', {
    'signal': {
      'rate': 44100,
      'n': 12288,
      'tones': [
        {'hz': 220, 'amp': .3, 'to': 6144},
        {'hz': 247, 'amp': .3, 'from': 6144},
      ],
    },
    'expected': 57,
  });
  limit('single', 'length', single, ['signal', 'n'], 6000, 8192);
  limit('single', 'room floor', single, ['floor'], -60.0, 0.0);
  limit('single', 'attack window', single, ['lastOnset'], 90000, 210000);
  limit(
    'single',
    'center',
    {
      'signal': {
        'rate': 44100,
        'n': 8192,
        'tones': [
          {'hz': 220.0, 'amp': .3},
        ],
      },
      'expected': 57,
    },
    ['signal', 'tones', 0, 'hz'],
    220.0,
    226.0,
  );
  limit(
    'single',
    'center share',
    {
      ...single,
      'signal': {
        'rate': 48000,
        'n': 8192,
        'tones': [
          {'hz': 223.0, 'amp': .3},
        ],
      },
    },
    ['config', 'maxCenterErrorCents'],
    5.0,
    45.0,
  );
  final glide = {
    'signal': {
      'rate': 44100,
      'n': 12288,
      'tones': [
        {'hz': 218.0, 'amp': .3, 'glide': 0.0},
      ],
    },
    'expected': 57,
  };
  limit('single', 'spread', glide, ['signal', 'tones', 0, 'glide'], 0.0, .2);
  final hiss = {
    'signal': {
      ...a3,
      'noise': [.12, 7],
    },
    'expected': 57,
  };
  limit('single', 'periodicity', hiss, ['config', 'minPeriodicity'], .3, 1.0);
  limit('single', 'noise level', hiss, ['signal', 'noise', 0], .0, .9);

  // Observation guard.
  final obs = {'signal': a3};
  for (final (n, midis) in const [
    [40, 47, 52, 56, 59, 64],
    [45, 52, 57, 60, 64],
    [48, 52, 55],
    [40, 47],
    [45, 57],
  ].indexed) {
    add('observe', 'chord $n', {
      'signal': {
        'rate': 44100,
        'n': 8192,
        'tones': [
          for (final m in midis) ...partials(noteHz(m), amp: .12, count: 3),
        ],
      },
    });
  }
  add('observe', 'noise', {'signal': noise(.2)});
  add('observe', 'not a number', {
    'signal': {
      ...a3,
      'set': [
        [5, 1, 'nan'],
      ],
    },
  });
  add('observe', 'over one', {
    'signal': {
      ...a3,
      'set': [
        [8191, 1, -1.001],
      ],
    },
  });
  add('observe', 'all ones', {
    'signal': {
      ...a3,
      'set': [
        [0, 8192, 1],
      ],
    },
  });
  add('observe', 'too short', {'signal': tone(57, n: 6143)});
  add('observe', 'quiet', {'signal': tone(57, amp: .0002)});
  add('observe', 'coach is not asked', {...obs, 'coach': true});
  add('observe', 'attack', {...obs, 'lastOnset': 190000});
  add('observe', 'rate 0', {...obs, 'rate': 0});
  limit(
    'observe',
    'clipped share',
    {
      'signal': {
        ...a3,
        'set': [
          [0, 1, 1],
        ],
      },
    },
    ['signal', 'set', 0, 1],
    1,
    40,
  );
  limit('observe', 'clipping peak', obs, ['guard', 'clippingPeak'], .1, 1.0);
  final second = {
    'signal': {
      'rate': 44100,
      'n': 8192,
      'tones': [
        ...partials(220),
        {'hz': 311.13, 'amp': .01},
      ],
    },
  };
  limit(
    'observe',
    'second source',
    second,
    ['signal', 'tones', 6, 'amp'],
    .01,
    .3,
  );
  limit(
    'observe',
    'residual share',
    withValue(second, ['signal', 'tones', 6, 'amp'], .05),
    ['guard', 'maxResidualPowerRatio'],
    .0001,
    .5,
  );
  limit(
    'observe',
    'harmonic tolerance',
    {
      'signal': {
        'rate': 48000,
        'n': 32768,
        'tones': [
          ...partials(220, count: 3),
          {'hz': 3350.0, 'amp': .2},
        ],
      },
    },
    ['guard', 'harmonicToleranceCents'],
    5.0,
    60.0,
  );
  // A low string with a weak fundamental, near the odd-harmonic rule.
  Json weak(num midi, double first) => {
    'signal': {
      'rate': 44100,
      'n': 8192,
      'tones': [
        for (final (k, amp) in [first, .3, .12, .12, .08, .06].indexed)
          {'hz': noteHz(midi) * (k + 1), 'amp': amp},
      ],
    },
  };
  add('observe', 'weak low string', weak(45, .02));
  add('observe', 'weak high string', weak(57, .02));
  add('observe', 'weak low string without the rule', {
    ...weak(45, .02),
    'guard': {
      'lowStringMaxMidi': null,
      'lowStringMinOddHarmonicPowerRatio': null,
    },
  });
  limit(
    'observe',
    'odd harmonics',
    weak(45, .02),
    ['guard', 'lowStringMinOddHarmonicPowerRatio'],
    .001,
    .9,
  );
  limit(
    'observe',
    'low string note',
    weak(50, .02),
    ['guard', 'lowStringMaxMidi'],
    45,
    55,
  );
  limit(
    'observe',
    'fundamental share',
    weak(57, .1),
    ['signal', 'tones', 0, 'amp'],
    .02,
    .3,
  );
  limit(
    'observe',
    'smallest transform',
    obs,
    ['guard', 'minFftSamples'],
    4096,
    20000,
  );
  for (final bad in <String, Object?>{
    'maxResidualPowerRatio': 1,
    'minFundamentalPowerRatio': 0,
    'clippingPeak': 1.1,
    'maxClippedFraction': 1,
    'harmonicToleranceCents': 0,
    'minAnalysisHz': 0,
    'maxAnalysisHz': 50,
    'minFftSamples': 4095,
    'lowStringMaxMidi': null,
    'lowStringMinOddHarmonicPowerRatio': 1,
  }.entries) {
    add('observe', 'guard ${bad.key} ${bad.value}', {
      ...obs,
      'guard': {bad.key: bad.value},
    });
  }
  for (final midi in [27, 28, 64, 65]) {
    add('observe', 'guard low note $midi', {
      ...obs,
      'guard': {'lowStringMaxMidi': midi},
    });
  }
  // Odd partials count up to the seventh.
  limit(
    'observe',
    'odd harmonics up to seven',
    {
      'signal': {
        'rate': 44100,
        'n': 8192,
        'tones': [
          for (final (k, amp) in const [
            (1, .02), (2, .3), (3, .12), (4, .12), (7, .1), (9, .2), //
          ])
            {'hz': noteHz(45) * k, 'amp': amp},
        ],
      },
    },
    ['guard', 'lowStringMinOddHarmonicPowerRatio'],
    .001,
    .9,
  );

  // Verifier: a pluck 100 ms into the buffer.
  Json pluck(
    num midi, {
    int rate = 44100,
    double amp = .4,
    int count = 6,
    double slope = 1,
    int ms = 700,
  }) => {
    'rate': rate,
    'n': rate * ms ~/ 1000,
    'tones': partials(
      noteHz(midi),
      amp: amp,
      count: count,
      slope: slope,
      from: rate ~/ 10,
      decay: 3,
    ),
    'noise': [.0005, 11],
  };
  Json verify(Json signal, int expected, [Json more = const {}]) => {
    'signal': signal,
    'expected': expected,
    ...more,
  };
  for (final rate in [16000, 44100, 48000]) {
    for (final midi in [40, 50, 59, 64, 76]) {
      final s = pluck(midi, rate: rate);
      add('verify', 'same $midi @$rate', verify(s, midi));
      for (final off in [-24, -12, -7, -1, 1, 5, 7, 12, 19]) {
        // One rate carries the whole table, the others its hard lines.
        if (rate != 44100 && off.abs() != 12 && off != 7 && off != 1) continue;
        add('verify', '$midi for ${midi + off} @$rate', verify(s, midi + off));
      }
    }
  }
  final e4 = pluck(64);
  add('verify', 'given attack', verify(e4, 64, {'onset': 4410}));
  add('verify', 'given attack too late', verify(e4, 64, {'onset': 25000}));
  add('verify', 'given attack before zero', verify(e4, 64, {'onset': -9000}));
  add('verify', 'expected 128', verify(e4, 128));
  add('verify', 'rate 0', verify(e4, 64, {'rate': 0}));
  add('verify', 'empty', verify({'rate': 44100, 'n': 0}, 64));
  add('verify', 'silence', verify({'rate': 44100, 'n': 30870}, 64));
  add('verify', 'noise', verify(noise(.3, n: 30870), 64));
  add(
    'verify',
    'not a number',
    verify({
      ...e4,
      'set': [
        [100, 1, 'nan'],
      ],
    }, 64),
  );
  for (final top in [1.0, 1.001, -1.001]) {
    add(
      'verify',
      'one sample at $top',
      verify({
        ...e4,
        'set': [
          [100, 1, top],
        ],
      }, 64),
    );
  }
  add('verify', 'reference 432', verify(e4, 64, {'a4': 432}));
  add('verify', 'reference 415', verify(e4, 64, {'a4': 415}));
  add(
    'verify',
    'without the fifth rule',
    verify(e4, 57, {
      'config': {'fifthRival': false},
    }),
  );
  add(
    'verify',
    'bad pitch range',
    verify(e4, 64, {
      'config': {'maxHz': 60},
    }),
  );
  add(
    'verify',
    'two attacks',
    verify({
      'rate': 44100,
      'n': 52920,
      'tones': [
        ...partials(noteHz(64), amp: .3, from: 4410, decay: 6),
        ...partials(noteHz(67), amp: .3, from: 26460, decay: 3),
      ],
      'noise': [.0005, 11],
    }, 67),
  );
  add(
    'verify',
    'pitch jumps',
    verify(
      {
        'rate': 44100,
        'n': 30870,
        'tones': [
          {'hz': 330, 'amp': .3, 'from': 4410, 'to': 14000},
          {'hz': 415, 'amp': .3, 'from': 14000},
        ],
      },
      64,
      {'onset': 4410},
    ),
  );
  final given = {'onset': 4410};
  limit('verify', 'length', verify(e4, 64), ['signal', 'n'], 12000, 30870);
  limit('verify', 'room floor', verify(e4, 64, given), ['floor'], -60.0, 0.0);
  for (final (id, lo, hi) in const [
    ('sharp', 0.0, 80.0),
    ('flat', 0.0, -80.0),
  ]) {
    limit(
      'verify',
      '50 cents $id',
      verify(e4, 64, {...given, 'offset': 0.0}),
      ['offset'],
      lo,
      hi,
    );
  }
  for (final (id, expected) in const [('octave up', 52), ('octave down', 76)]) {
    limit(
      'verify',
      '$id, 50 cents',
      verify(e4, expected, {...given, 'offset': 0.0}),
      ['offset'],
      0.0,
      80.0,
    );
  }
  // The windows of the practice screen: at least 120 ms, attack given.
  for (final rate in [16000, 44100, 48000]) {
    for (final window in [120, 200, 320]) {
      final own = {
        'onset': rate ~/ 10,
        'config': {'analysisMs': window, 'minAnalysisMs': 120},
      };
      final id = '$window/120 ms @$rate';
      for (final (midi, expected) in const [
        (40, 40), (64, 64), (64, 65), (64, 52), (52, 64), (64, 57), //
      ]) {
        final s = pluck(midi, rate: rate);
        add('verify', '$midi for $expected, $id', verify(s, expected, own));
      }
      limit(
        'verify',
        'length, $id',
        verify(pluck(64, rate: rate), 64, own),
        ['signal', 'n'],
        rate * 200 ~/ 1000,
        rate * 700 ~/ 1000,
      );
    }
  }
  // An octave-high reading of the expected note: weak odd partials decide.
  final hidden = {
    'rate': 44100,
    'n': 30870,
    'tones': [
      for (final (k, amp) in [.02, .3, .02, .2, .02, .1].indexed)
        {'hz': noteHz(52) * (k + 1), 'amp': amp, 'from': 4410},
    ],
  };
  limit(
    'verify',
    'octave share',
    verify(hidden, 52, given),
    ['config', 'octaveOddPowerRatio'],
    .0001,
    .9,
  );
  // An octave-low reading of the expected note: weak odd partials of the
  // reading speak for the expected note.
  limit(
    'verify',
    'octave share of a low reading',
    verify(
      {
        ...hidden,
        'tones': [
          for (final (k, amp) in [.12, .3, .1, .2, .08, .1].indexed)
            {'hz': noteHz(52) * (k + 1), 'amp': amp, 'from': 4410},
        ],
      },
      64,
      given,
    ),
    ['config', 'octaveOddPowerRatio'],
    .0001,
    .9,
  );
  limit(
    'verify',
    'fifth share',
    verify(
      {
        ...e4,
        'tones': [
          ...partials(noteHz(64), amp: .3, from: 4410),
          ...partials(noteHz(57), amp: .04, from: 4410),
        ],
      },
      57,
      given,
    ),
    ['config', 'fifthUniqueRatio'],
    .00001,
    .9,
  );
  final plain = verify(
    {
      ...e4,
      'tones': [
        ...partials(noteHz(64), amp: .3, from: 4410),
        ...partials(noteHz(66), amp: .05, from: 4410),
      ],
    },
    66,
    given,
  );
  limit(
    'verify',
    'explained share',
    plain,
    ['config', 'minExplainedShare'],
    .1,
    1.0,
  );
  limit(
    'verify',
    'expected share',
    plain,
    ['config', 'maxExpectedToObservedShare'],
    .0001,
    .5,
  );
  // Wide partial bands are cut at 0.45 of the fundamental; the total starts
  // at 0.9 of the lowest pitch.
  limit(
    'verify',
    'explained share, wide bands',
    withValue(
      plain,
      ['config'],
      {'partialToleranceCents': 200, 'maxExpectedToObservedShare': 1.5},
    ),
    ['config', 'minExplainedShare'],
    .1,
    1.5,
  );
  final rumble = withValue(
    plain,
    ['signal', 'tones'],
    [
      ...(plain['signal'] as Json)['tones'] as List,
      {'hz': 57.0, 'amp': .08, 'from': 4410},
    ],
  );
  limit(
    'verify',
    'explained share, rumble',
    rumble,
    ['config', 'minExplainedShare'],
    .1,
    1.0,
  );
  final dirty = withValue(verify(e4, 64, given), ['signal', 'noise', 0], .15);
  limit('verify', 'periodicity', dirty, ['config', 'minPeriodicity'], .2, 1.0);
  limit('verify', 'noise level', dirty, ['signal', 'noise', 0], .0, .55);
  limit(
    'verify',
    'frames',
    verify(e4, 64, given),
    ['config', 'minFrames'],
    1,
    60,
  );
  limit(
    'verify',
    'frames that agree',
    verify(
      {
        'rate': 44100,
        'n': 30870,
        'tones': [
          {'hz': 330, 'amp': .3, 'from': 4410, 'to': 17500},
          {'hz': 370, 'amp': .3, 'from': 17500},
        ],
      },
      64,
      {
        ...given,
        'config': {'minInlierShare': .1},
      },
    ),
    ['config', 'minFrames'],
    1,
    60,
  );
  limit(
    'verify',
    'inlier share',
    verify(
      {
        'rate': 44100,
        'n': 30870,
        'tones': [
          {'hz': 330, 'amp': .3, 'from': 4410, 'to': 17500},
          {'hz': 370, 'amp': .3, 'from': 17500},
        ],
      },
      64,
      given,
    ),
    ['config', 'minInlierShare'],
    .1,
    1.0,
  );
  return cases;
}
