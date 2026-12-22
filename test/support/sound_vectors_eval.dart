// OST-067 R5 (O2-138): cases for the latency measurement and for the sounds
// the app makes itself, and the answer of the Dart code. The Rust half is
// `rust/parity/tests/r5_sound.rs`.
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ostinato/app/audio/practice_cue.dart';
import 'package:ostinato/app/drill/drill_sound.dart';
import 'package:ostinato/app/practice/loop/metronome.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';
import 'package:ostinato/app/practice/loop/practice_session_controller.dart'
    show referenceNote;
import 'package:ostinato/app/practice/loop/reference_passage.dart';
import 'package:ostinato/app/practice/setup/latency_calibration.dart';
import 'package:ostinato_audio/ostinato_audio.dart';

import 'listening_vectors.dart';

/// A sound in a few numbers: its length, 40 single samples and, for 16 equal
/// parts, the level and a weighted mean that changes with the sign and with a
/// shift by one sample. No sample is left out.
Json digest(List<double> x) {
  final n = x.length;
  return {
    'n': n,
    'at': [
      if (n > 0)
        for (var i = 0; i < 40; i++) x[i * (n - 1) ~/ 39],
    ],
    'rms': [
      for (var p = 0; p < 16; p++) _rms(x, p * n ~/ 16, (p + 1) * n ~/ 16),
    ],
    'mix': [
      for (var p = 0; p < 16; p++) _mix(x, p * n ~/ 16, (p + 1) * n ~/ 16),
    ],
  };
}

double _mix(List<double> x, int from, int to) {
  var sum = 0.0;
  for (var i = from; i < to; i++) {
    sum += x[i] * (i * 37 % 101 - 50);
  }
  return to > from ? sum / (50 * (to - from)) : 0;
}

double _rms(List<double> x, int from, int to) {
  var e = 0.0;
  for (var i = from; i < to; i++) {
    e += x[i] * x[i];
  }
  return to > from ? math.sqrt(e / (to - from)) : 0;
}

double _d(Object? v, [double or = 0]) => (v as num?)?.toDouble() ?? or;

/// [buildSignal] with calibration clicks `[at, gain]` on top.
Float64List buildRecording(Json s) {
  final x = Float64List.fromList(buildSignal(s));
  final click = LoopbackLatencyEstimator.click(sampleRate: s['rate'] as int);
  for (final c in (s['clicks'] as List).cast<List<dynamic>>()) {
    final at = c[0] as int;
    for (var i = 0; i < click.length && at + i < x.length; i++) {
      x[at + i] += _d(c[1]) * click[i];
    }
  }
  for (var i = 0; i < x.length; i++) {
    if (x[i].isFinite) x[i] = (x[i] * 32768).round() / 32768;
  }
  return x;
}

/// The Dart answer; `{error: true}` where Dart throws.
Json evaluateSound(String kind, Json input) {
  try {
    return _evaluate(kind, input);
  } on TypeError {
    rethrow; // a wrong case, not an answer
  } on Error {
    return {'error': true};
  }
}

Json _evaluate(String kind, Json i) {
  final rate = i['rate'] as int? ?? 48000;
  switch (kind) {
    case 'estimate':
      final recording = i['recording'] as Json;
      final e =
          LoopbackLatencyEstimator(
            minCorrelation: _d(i['min'], .3),
            firstArrivalRatio: (i['ratio'] as num?)?.toDouble(),
          ).estimate(
            buildRecording(recording),
            template: i['template'] == null
                ? LoopbackLatencyEstimator.click(
                    sampleRate: recording['rate'] as int,
                  )
                : [for (final v in i['template'] as List) _d(v)],
            clickTimes: (i['times'] as List).cast<int>(),
            maxLagSamples: i['maxLag'] as int,
          );
      return {
        'lag': e?.latencySamples,
        'heard': e?.heardClicks,
        'total': e?.totalClicks,
        'spread': e?.spreadSamples,
      };
    case 'route':
      final recording = i['recording'] as Json;
      final r = CalibrationRecording(
        samples: buildRecording(recording),
        sampleRate: recording['rate'] as int,
        startUs: i['start'] as int,
        anchorUs: i['anchor'] as int,
        framesPerBeat: i['framesPerBeat'] as int,
        clicks: i['count'] as int? ?? kCalibrationClicks,
      );
      return {
        'indices': r.clickIndices,
        'end': r.endUs,
        ...switch (estimateRouteLatency(r)) {
          LatencyNotHeard(:final heardClicks) => {
            'result': 'notHeard',
            'heard': heardClicks,
          },
          LatencyUnsteady(:final spreadUs) => {
            'result': 'unsteady',
            'spread': spreadUs,
          },
          LatencyMeasured(:final latency) => {
            'result': 'measured',
            'roundTrip': latency.roundTripUs,
            'spread': latency.spreadUs,
            'heard': latency.heardClicks,
            'total': latency.totalClicks,
            'correction': latency.latencyCorrectionUs(outputLatencyUs: 21000),
          },
        },
      };
    case 'calibrationClick':
      return {
        'framesPerBeat': calibrationFramesPerBeat(rate),
        ...digest(
          LoopbackLatencyEstimator.click(
            sampleRate: rate,
            hz: _d(i['hz'], 6000),
            ms: _d(i['ms'], 4),
            peak: _d(i['peak'], .5),
          ),
        ),
      };
    case 'random':
      final r = math.Random(i['seed'] as int);
      return {
        'values': [for (var k = 0; k < 12; k++) r.nextDouble()],
      };
    case 'pluck':
      return digest(
        SyntheticString.pluck(
          f0Hz: _d(i['f0']),
          sampleRate: rate,
          seconds: _d(i['seconds'], .3),
          inharmonicityB: _d(i['b'], 1e-4),
          pluckPosition: _d(i['position'], .2),
          fundamentalDecaySeconds: _d(i['decay'], 2),
          decayGrowthPerPartial: _d(i['growth'], .15),
          spectralTilt: _d(i['tilt'], 1),
          glideCents: _d(i['glide']),
          polarizationDetuneCents: _d(i['detune']),
          polarizationLevel: _d(i['polarization']),
          pickNoiseLevel: _d(i['pick'], .05),
          preRollSeconds: _d(i['pre']),
          maxPartialHz: _d(i['maxHz'], 8000),
          peak: _d(i['peak'], .5),
          seed: i['seed'] as int? ?? 1,
        ),
      );
    case 'note':
      return digest(referenceNote(i['midi'] as int, sampleRate: rate));
    case 'click':
      return digest(
        metronomeClick(
          sampleRate: rate,
          frequencyHz: _d(i['hz'], kMetronomeClickHz),
          amplitude: _d(i['amp'], .6),
          milliseconds: i['ms'] as int? ?? 15,
        ),
      );
    case 'cue':
      return digest(
        practiceTestClick(
          sampleRate: rate,
          frequencyHz: _d(i['hz'], 1000),
          duration: Duration(microseconds: i['us'] as int? ?? 30000),
          amplitude: _d(i['amp'], .5),
        ),
      );
    case 'stream':
      final plan = MetronomePlan(
        bpm: i['bpm'] as num,
        sampleRate: rate,
        beatsPerBar: i['perBar'] as int? ?? 4,
        countInBars: i['countIn'] as int? ?? 1,
      );
      final stream = ClickTrackRenderer(
        plan,
        MetronomeClicks.forSampleRate(rate),
      );
      return {
        'framesPerBeat': plan.framesPerBeat,
        'countInBeats': plan.countInBeats,
        'frameOfNine': plan.clickFrame(9),
        ...digest(stream.render(i['from'] as int, i['count'] as int)),
      };
    case 'timeline':
      final t = MetronomeTimeline(
        anchorUs: i['anchor'] as int,
        sampleRate: rate,
        framesPerBeat: i['framesPerBeat'] as int,
        source: MetronomeAnchorSource.native,
        outputLatencyUs: i['output'] as int,
        latencyCorrectionUs: i['correction'] as int,
      );
      final now = i['now'] as int;
      final s = MetronomeBeatState.at(
        t,
        now,
        beatsPerBar: i['perBar'] as int,
        countInBeats: i['countInBeats'] as int,
      );
      return {
        'beatUs': t.beatUs,
        'time': t.beatTimeUs(i['beat'] as num),
        'beatAt': t.beatAt(now),
        'beat': s.beat,
        'inBar': s.beatInBar,
        'phase': s.phase,
        'countIn': s.countInRemaining,
      };
    case 'clock':
      final clock = CaptureClockEstimator();
      final out = <int?>[];
      for (final step in (i['steps'] as List).cast<List<dynamic>>()) {
        if (step.isEmpty) {
          clock.reset();
        } else if (step.length == 1) {
          out.add(clock.nowUs(step[0] as int));
        } else {
          clock.observeChunk(
            tStartUs: step[0] as int,
            sampleCount: step[1] as int,
            sampleRate: step[2] as int,
            localNowUs: step[3] as int,
          );
        }
      }
      return {'now': out, 'ready': clock.ready};
    case 'passage':
      final p = renderReferencePassage(
        PracticeScore.parse(i['line'] as String),
        bpm: i['bpm'] as int,
        sampleRate: rate,
        click: i['click'] as bool? ?? true,
        maxSeconds: i['max'] as int? ?? kMaxReferenceSeconds,
      );
      return {
        'played': p.barsPlayed,
        'bars': p.barCount,
        'truncated': p.truncated,
        ...digest(p.samples),
      };
    case 'drill':
      return digest(
        renderDrillSound(
          DrillSound([
            for (final n in (i['notes'] as List).cast<List<dynamic>>())
              DrillNote(
                timbre: DrillTimbre.values.byName(n[0] as String),
                at: _d(n[1]),
                midi: _d(n[2]),
                seconds: _d(n[3]),
                gain: _d(n[4]),
              ),
          ]),
          sampleRate: rate,
        ),
      );
  }
  throw StateError(kind);
}

// ---------------------------------------------------------------------------
// The cases.

typedef _Cases = List<Json>;

void _add(_Cases to, String kind, String id, Json input) => to.add({
  'kind': kind,
  'id': '$kind: $id',
  'input': jsonCopy(input),
  'expect': evaluateSound(kind, jsonCopy(input)),
});

List<Json> buildLatencyCases() {
  final cases = <Json>[];
  void add(String kind, String id, Json input) => _add(cases, kind, id, input);
  void limit(
    String kind,
    String id,
    Json input,
    List<Object> path,
    num lo,
    num hi,
  ) {
    String label(Json i) {
      final e = evaluateSound(kind, i);
      // What the learner sees; for the plain estimate all of it.
      return kind == 'route' ? '${e['result']} ${e['heard']}' : '$e';
    }

    final pair = besideLimit(input, path, lo, hi, label);
    add(kind, '$id before', pair[0]);
    add(kind, '$id after', pair[1]);
  }

  for (final rate in [16000, 44100, 48000]) {
    add('calibrationClick', 'default @$rate', {'rate': rate});
  }
  add('calibrationClick', '1 kHz, 10 ms', {'hz': 1000, 'ms': 10, 'peak': .8});
  add('calibrationClick', 'nothing', {'ms': 0});
  add('calibrationClick', 'negative', {'ms': -4});

  // One recording: eight clicks, each [lag] later, and an echo.
  Json heard(
    int rate,
    int lag, {
    double gain = .3,
    double noise = .002,
    double echo = 0,
    int echoLag = 0,
    int count = 8,
    List<int> shift = const [],
  }) {
    final beat = rate * 60 ~/ 100, first = rate ~/ 4;
    return {
      'rate': rate,
      'n': first + beat * 7 + rate,
      'noise': [noise, 5],
      'clicks': [
        for (var k = 0; k < count; k++) ...[
          [first + k * beat + lag + (k < shift.length ? shift[k] : 0), gain],
          if (echo > 0) [first + k * beat + lag + echoLag, echo],
        ],
      ],
    };
  }

  Json estimate(Json recording, {double? ratio, double? min}) {
    final rate = recording['rate'] as int;
    return {
      'recording': recording,
      'times': [for (var k = 0; k < 8; k++) rate ~/ 4 + k * (rate * 60 ~/ 100)],
      'maxLag': rate ~/ 2,
      'ratio': ?ratio,
      'min': ?min,
    };
  }

  Json route(Json recording) {
    final rate = recording['rate'] as int;
    return {
      'recording': recording,
      'start': 5000000,
      'anchor': 5250000,
      'framesPerBeat': calibrationFramesPerBeat(rate),
    };
  }

  for (final rate in [16000, 44100, 48000]) {
    for (final ms in [0, 40, 120, 320]) {
      final recording = heard(rate, ms * rate ~/ 1000);
      add('estimate', '$ms ms @$rate', estimate(recording));
      add('estimate', '$ms ms, first @$rate', estimate(recording, ratio: .5));
      add('route', '$ms ms @$rate', route(recording));
    }
  }
  final echo = heard(48000, 2880, noise: .02, echo: .28, echoLag: 1200);
  add('estimate', 'echo, strongest', estimate(echo));
  add('estimate', 'echo, first', estimate(echo, ratio: .5));
  add('route', 'echo', route(echo));
  limit(
    'estimate',
    'weak direct sound',
    estimate(
      heard(48000, 2880, gain: .05, noise: 0, echo: .3, echoLag: 1200),
      ratio: .5,
    ),
    ['ratio'],
    .05,
    .9,
  );
  limit(
    'estimate',
    'correlation',
    estimate(heard(48000, 2880, noise: .1)),
    ['min'],
    .1,
    1.0,
  );
  limit(
    'estimate',
    'correlation, first',
    estimate(heard(48000, 2880, noise: .1), ratio: .5),
    ['min'],
    .1,
    1.0,
  );
  limit(
    'estimate',
    'longest lag',
    estimate(heard(48000, 2880, noise: 0)),
    ['maxLag'],
    100,
    24000,
  );
  for (final ratio in [null, .5]) {
    limit(
      'estimate',
      'end of the recording, ${ratio ?? 'strongest'}',
      estimate(heard(48000, 2880, noise: 0), ratio: ratio),
      ['recording', 'n'],
      200000,
      261600,
    );
  }
  for (final count in [3, 4, 5, 6]) {
    final some = heard(48000, 2880, noise: 0, count: count);
    add('estimate', '$count of 8', estimate(some));
    add('route', '$count of 8', route(some));
  }
  // Every click has its own lag: which one is the middle one, and no order.
  for (final count in [7, 8]) {
    const shift = [70, 10, 40, 0, 60, 20, 50, 30];
    final uneven = heard(48000, 2880, count: count, shift: shift);
    add('estimate', 'uneven lags, $count heard', estimate(uneven));
    add('route', 'uneven lags, $count heard', route(uneven));
  }
  final early = estimate(heard(48000, 480));
  add('estimate', 'click before the recording', {
    ...early,
    'times': [-300, ...(early['times'] as List).skip(1)],
  });
  add('estimate', 'far outside', {
    ...early,
    'times': [-90000, 90000000],
  });
  add('estimate', 'no clicks', {...early, 'times': <int>[]});
  add('estimate', 'no template', {...early, 'template': <double>[]});
  add('estimate', 'silent template', {
    ...early,
    'template': [0, 0, 0],
  });
  add('estimate', 'ratio above one', {...early, 'ratio': 1.1});
  final silent = {'rate': 48000, 'n': 261600, 'clicks': <Object>[]};
  add('estimate', 'silence', estimate(silent));
  add('estimate', 'silence, first', estimate(silent, ratio: .5));
  add('route', 'silence', route(silent));
  for (final ratio in [null, .5]) {
    add(
      'estimate',
      'not a number, ${ratio ?? 'strongest'}',
      estimate({
        ...heard(48000, 480),
        'set': [
          [80000, 1, 'nan'],
        ],
      }, ratio: ratio),
    );
  }

  // Unsteady: one click moves away.
  limit(
    'route',
    'spread',
    route(heard(48000, 2880, noise: 0, shift: [0])),
    ['recording', 'clicks', 0, 0],
    12000 + 2880,
    12000 + 2880 + 900,
  );
  limit(
    'route',
    'clicks before the recording',
    route(heard(48000, 2880)),
    ['anchor'],
    4999000,
    5000000,
  );
  add('route', 'one click', {...route(heard(48000, 2880)), 'count': 1});
  add('route', 'no click', {...route(heard(48000, 2880)), 'count': 0});
  return cases;
}

List<Json> buildSoundCases() {
  final cases = <Json>[];
  void add(String kind, String id, Json input) => _add(cases, kind, id, input);

  for (final seed in [
    0, 1, 2, 7, 42, -1, 1 << 40, 0x7fffffffffffffff, -0x8000000000000000, //
  ]) {
    add('random', 'seed $seed', {'seed': seed});
  }

  const e2 = {'f0': 82.4069};
  for (final rate in [16000, 44100, 48000]) {
    for (final hz in [41.2, 82.4069, 196, 440, 1318.5]) {
      add('pluck', '$hz Hz @$rate', {'f0': hz, 'rate': rate});
    }
  }
  for (final change in <String, Object>{
    'b': 1e-3,
    'position': .5,
    'decay': .05,
    'growth': .6,
    'tilt': 1.7,
    'glide': 12,
    'pick': 0,
    'pre': .05,
    'maxHz': 500,
    'peak': 1.5,
    'seed': 9,
    'polarization': .4,
    'seconds': .004,
  }.entries) {
    add('pluck', '${change.key} ${change.value}', {
      ...e2,
      change.key: change.value,
    });
  }
  add('pluck', 'everything', {
    'f0': 110,
    'rate': 44100,
    'b': 2e-4,
    'glide': 8,
    'detune': 3,
    'polarization': .3,
    'pick': .2,
    'pre': .01,
    'seed': 5,
  });
  add('pluck', 'no partial below the limit', {'f0': 9000, 'pick': 0});
  add('pluck', 'only the pick', {'f0': 9000});
  for (final bad in <String, Object>{
    'f0': 0,
    'rate': 0,
    'seconds': 0,
    'pre': -.1,
  }.entries) {
    add('pluck', 'bad ${bad.key}', {...e2, bad.key: bad.value});
  }

  for (final rate in [44100, 48000]) {
    for (final midi in [28, 40, 64, 88]) {
      add('note', '$midi @$rate', {'midi': midi, 'rate': rate});
    }
    add('click', 'default @$rate', {'rate': rate});
    add('cue', 'default @$rate', {'rate': rate});
  }
  add('click', '880 Hz, loud', {'hz': 880, 'amp': 1, 'ms': 100});
  add('cue', '440 Hz, long', {'hz': 440, 'us': 2000000, 'amp': 1});
  add('cue', 'amplitude .3', {'amp': .3});
  for (final (key, values) in const [
    ('rate', [16000]),
    ('amp', [0, 1.01]),
    ('ms', [1, 2, 100, 101]),
  ]) {
    for (final v in values) {
      add('click', '$key $v', {key: v});
    }
  }
  for (final (key, values) in const [
    ('rate', [16000]),
    ('amp', [0, 1.01]),
    ('hz', [0, 23999, 24000]),
    ('us', [-1, 0, 10, 11, 2000010, 2000011]),
  ]) {
    for (final v in values) {
      add('cue', '$key $v', {key: v});
    }
  }

  const stream = {'bpm': 97, 'from': 0, 'count': 90000};
  for (final (id, change) in <(String, Json)>[
    ('start', {}),
    ('44.1 kHz', {'rate': 44100}),
    ('inside a click', {'from': 29700, 'count': 400}),
    ('far away', {'from': 987654321, 'count': 60000}),
    ('three in a bar', {'perBar': 3, 'countIn': 2}),
    ('no count-in', {'countIn': 0}),
    ('fraction of a tempo', {'bpm': 72.5}),
    ('nothing', {'count': 0}),
    ('slowest', {'bpm': 20}),
    ('fastest', {'bpm': 300}),
    ('too slow', {'bpm': 19.9}),
    ('too fast', {'bpm': 300.1}),
    ('no beats', {'perBar': 0}),
    ('12 beats', {'perBar': 12}),
    ('13 beats', {'perBar': 13}),
    ('3 bars before', {'countIn': 3}),
    ('negative count-in', {'countIn': -1}),
    ('16 kHz', {'rate': 16000}),
    ('negative start', {'from': -1}),
    ('negative length', {'count': -1}),
  ]) {
    add('stream', id, {...stream, ...change});
  }

  const timeline = {
    'anchor': 1234567,
    'framesPerBeat': 29691,
    'output': 21000,
    'correction': 38123,
    'perBar': 4,
    'countInBeats': 4,
    'beat': 6,
    'now': 5000000,
  };
  for (final (id, change) in <(String, Json)>[
    ('in the lesson', {}),
    ('44.1 kHz', {'rate': 44100}),
    ('before the first click', {'now': 1293689}),
    ('on the first click', {'now': 1293690}),
    ('in the count-in', {'now': 2000000}),
    ('last beat of the count-in', {'now': 3500000}),
    ('three in a bar', {'perBar': 3}),
    ('between beats', {'beat': 6.375}),
    ('beat before the start', {'beat': -2.5}),
    ('negative correction', {'correction': -15000}),
  ]) {
    add('timeline', id, {...timeline, ...change});
  }
  add('clock', 'steps', {
    'steps': [
      [100],
      [5000000, 4800, 48000, 1000],
      [1000],
      [21000],
      [5100000, 4801, 44100, 22000],
      [22000], // the new chunk ends earlier: the clock waits
      [900000],
      [800000],
      <int>[],
      [900001],
      [10, 441, 44100, 0],
      [5],
    ],
  });
  add('clock', 'nothing seen', {
    'steps': [
      [5],
    ],
  });

  const line = 'E2:q G2:q A2:e B2:e qr | E4:h. D4:q';
  for (final (id, change) in <(String, Json)>[
    ('notes', {}),
    ('44.1 kHz', {'rate': 44100}),
    ('without clicks', {'click': false}),
    ('rhythm only', {'line': 'q q ee q'}),
    ('three four', {'line': '3/4: E4:q G4:q B4:q | A4:h.', 'bpm': 120}),
    ('repeats, loud', {'line': 'E2:w E2:w E2:w', 'bpm': 240}),
    ('part frames per beat', {'bpm': 97}),
    ('part frames per beat, 44.1 kHz', {'bpm': 97, 'rate': 44100}),
    ('ends inside a beat', {'line': 'E4:q | E4:q E4:e', 'bpm': 97}),
    for (final max in [6, 7, 8, 9])
      (
        'three bars in $max s',
        {'line': 'E4:w | G4:w | B4:w', 'bpm': 130, 'max': max},
      ),
    ('cut to one bar', {'max': 6}),
    ('one bar at least', {'max': 1}),
    ('slowest', {'line': 'E4:q', 'bpm': 20}),
    ('fastest', {'bpm': 300}),
    ('too slow', {'bpm': 19}),
    ('too fast', {'bpm': 301}),
    ('16 kHz', {'rate': 16000}),
    ('degrees only', {'line': '1 2 3'}),
  ]) {
    add('passage', id, {'line': line, 'bpm': 90, ...change});
  }

  Json one(String timbre, [double gain = 1, double midi = 60]) => {
    'notes': [
      [timbre, 0, midi, .4, gain],
    ],
  };
  for (final rate in [44100, 48000]) {
    for (final timbre in ['piano', 'string', 'click']) {
      add('drill', '$timbre @$rate', {...one(timbre), 'rate': rate});
    }
  }
  add('drill', 'quarter tone', one('piano', .7, 60.5));
  add('drill', 'high piano', one('piano', 1, 108));
  add('drill', 'soft click', one('click', .749));
  add('drill', 'accent', one('click', .75));
  add('drill', 'loud chord, moved', {
    'notes': [
      ['piano', 0, 48, .6, 1],
      ['piano', 0, 52, .6, 1],
      ['piano', .1, 55, .5, 1],
      ['string', .2, 40, .8, .9],
      ['click', .5, 0, .02, 1],
    ],
  });
  add('drill', 'start and end between two frames', {
    'notes': [
      ['piano', .12345, 60, .33333, 1],
      ['click', .23457, 0, .02, .5],
    ],
  });
  add('drill', 'nothing long', {
    'notes': [
      ['piano', .1, 60, 0, 1],
    ],
  });
  add('drill', 'no notes', {'notes': <Object>[]});
  add('drill', 'before the start', {
    'notes': [
      ['piano', -.1, 60, .4, 1],
    ],
  });
  add('drill', 'string without length', {
    'notes': [
      ['string', 0, 60, 0, 1],
    ],
  });
  add('drill', '16 kHz', {...one('piano'), 'rate': 16000});
  return cases;
}
