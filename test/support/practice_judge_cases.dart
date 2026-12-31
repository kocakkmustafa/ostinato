// OST-067 R5 (O2-139): the cases for the practice judge; the answers come from
// `practice_judge_eval.dart`.
import 'dart:math' as math;

import 'listening_vectors.dart';
import 'practice_judge_eval.dart';

typedef _Add = void Function(String kind, String id, Json input);
typedef _Limit =
    void Function(
      String kind,
      String id,
      Json input,
      List<Object> path,
      num lo,
      num hi,
    );

List<Json> buildJudgeCases() {
  final cases = <Json>[];
  void add(String kind, String id, Json input) => cases.add({
    'kind': kind,
    'id': '$kind: $id',
    'input': {
      ...jsonCopy(input),
      if (kind == 'judge') ...?judgeNoteStarts(jsonCopy(input)),
    },
    'expect': evaluateJudge(kind, jsonCopy(input)),
  });
  void limit(
    String kind,
    String id,
    Json input,
    List<Object> path,
    num lo,
    num hi,
  ) {
    String label(Json i) {
      final e = evaluateJudge(kind, i);
      return kind == 'judge' ? '${e['mark']} ${e['reason']}' : '$e';
    }

    final pair = besideLimit(input, path, lo, hi, label);
    add(kind, '$id before', pair[0]);
    add(kind, '$id after', pair[1]);
  }

  _captureCases(add);
  _windowCases(add);
  _monitorCases(add);
  _hintCases(add, limit);
  _fixCases(add, limit);
  _judgeCases(add, limit);
  return cases;
}

/// A slur: G3 struck at 0.5 s goes on as B3 at 1.5 s, without a new attack
/// (whole periods, so the wave has no step, and the decay runs on). B3 is
/// expected at 1.5 s. The rule of `AttackLocator` hears no start there.
Json slurredNote() {
  const rate = 48000, struck = rate ~/ 2, slur = rate * 3 ~/ 2;
  return {
    'signal': {
      'rate': rate,
      'n': rate * 11 ~/ 5,
      'tones': [
        for (final t in partials(196, amp: .25, from: struck, decay: 1))
          {...t, 'to': slur},
        ...partials(noteHz(59), amp: .25 * math.exp(-1), from: slur, decay: 1),
      ],
      'noise': [.001, 3],
    },
    'midi': 59,
    'expected': slur,
    'from': slur - rate * 16 ~/ 100,
    'to': slur + rate * 26 ~/ 100,
    'floor': -60,
  };
}

void _judgeCases(_Add add, _Limit limit) {
  // 0.9 s, quiet room, one string struck at 0.3 s and expected there.
  Json heard(
    num midi, {
    num? expected,
    int rate = 48000,
    double amp = .25,
    double noise = .001,
    Json more = const {},
  }) {
    final at = rate * 3 ~/ 10;
    return {
      'signal': {
        'rate': rate,
        'n': rate * 9 ~/ 10,
        'tones': partials(noteHz(midi), amp: amp, from: at, decay: 1.5),
        'noise': [noise, 3],
      },
      'midi': expected ?? midi,
      'expected': at,
      'from': at - rate * 16 ~/ 100,
      'to': at + rate * 26 ~/ 100,
      'floor': -60,
      ...more,
    };
  }

  for (final rate in [16000, 44100, 48000]) {
    for (final midi in [40, 45, 52, 64, 76]) {
      add('judge', 'right $midi @$rate', heard(midi, rate: rate));
    }
    add('judge', 'other note @$rate', heard(45, expected: 47, rate: rate));
    add('judge', 'octave @$rate', heard(52, expected: 40, rate: rate));
    add('judge', 'half step @$rate', heard(64.6, expected: 64, rate: rate));
    add(
      'judge',
      'short note @$rate',
      heard(52, rate: rate, more: {'analysisMs': 120}),
    );
  }
  final e3 = heard(52);
  const silence = {'rate': 48000, 'n': 43200};
  // The order of the checks is part of the answer.
  add('judge', 'app sound first', {
    ...e3,
    'playback': true,
    'incomplete': true,
  });
  add('judge', 'missing capture', {...e3, 'incomplete': true});
  add('judge', 'missing capture, silence', {
    ...e3,
    'incomplete': true,
    'signal': silence,
  });
  add('judge', 'silence', {...e3, 'signal': silence});
  add('judge', 'empty', {
    ...e3,
    'signal': {'rate': 48000, 'n': 0},
  });
  add('judge', 'no rate', {
    ...e3,
    'signal': {'rate': 0, 'n': 0},
  });
  add('judge', 'rhythm line', {...e3, 'kind': 'onset'});
  add('judge', 'rhythm line, silence', {
    ...e3,
    'kind': 'onset',
    'signal': silence,
  });
  add('judge', 'degree', {...e3, 'kind': 'degree'});
  add('judge', 'no expected note', {...e3, 'midi': null});
  add('judge', 'expected note outside MIDI', {...e3, 'midi': 128});
  add('judge', 'no room floor', {...e3, 'floor': null});
  add('judge', 'slurred note', slurredNote());

  // The window, the free length behind the attack and the shortest look.
  limit('judge', 'window start', e3, ['from'], 0, 30000);
  limit('judge', 'window end', e3, ['to'], 0, 30000);
  for (final (id, more) in [
    ('enough sound', const <String, dynamic>{}),
    ('enough sound, short note', {'analysisMs': 90}),
    ('enough sound, own minimum', {'minAnalysisMs': 200}),
    ('enough sound, rhythm', {'kind': 'onset'}),
  ]) {
    limit('judge', id, {...e3, ...more}, ['signal', 'n'], 15000, 43200);
  }
  // Two strings, 0.2 and 0.5 s: the attack nearer to the expected time.
  final two = {
    ...e3,
    'signal': {
      'rate': 48000,
      'n': 52800,
      'tones': [
        ...partials(noteHz(45), amp: .12, from: 9600, decay: 9),
        ...partials(noteHz(52), amp: .3, from: 24000, decay: 1.5),
      ],
      'noise': [.001, 3],
    },
    'from': 0,
    'to': 48000,
  };
  limit('judge', 'nearest attack', two, ['expected'], 9600, 24000);
  // The first of two attacks at the same distance.
  final beats = {...two, 'kind': 'onset'};
  int attack(int expected) =>
      evaluateJudge('judge', {...beats, 'expected': expected})['attack'] as int;
  final middle = (attack(0) + attack(48000)) ~/ 2;
  for (final expected in [middle - 1, middle, middle + 1]) {
    add('judge', 'nearest attack, $expected', {...beats, 'expected': expected});
  }

  // Why it could not be heard.
  final weak = heard(52, amp: .05);
  limit('judge', 'room floor', weak, ['floor'], -90, 0);
  final loud = {
    ...e3,
    'signal': {
      ...silence,
      'noise': [.9, 3],
      'set': [
        [0, 14400, 0],
      ],
    },
  };
  add('judge', 'noise', loud);
  limit('judge', 'clipping', loud, ['clipPeak'], .5, 1.0);
  // The peak is read from the attack to skip + analysis behind it; 1.0 there
  // is too loud, the rest of the sound is not.
  Json peak(num at, num value) => withValue(
    loud,
    ['signal', 'set'],
    [
      [0, 14400, 0],
      [at, 1, value],
    ],
  );
  const where = ['signal', 'set', 1, 0];
  limit('judge', 'end of the peak', peak(0, 1), where, 20000, 40000);
  limit(
    'judge',
    'end of the peak, short note',
    {...peak(0, 1), 'analysisMs': 120},
    where,
    15000,
    40000,
  );
  add('judge', 'peak before the attack', peak(5000, 1));
  limit(
    'judge',
    'clipping, usual limit',
    peak(20000, 1),
    ['signal', 'set', 1, 2],
    .95,
    1.0,
  );
  limit(
    'judge',
    'clipping before too quiet',
    {...loud, 'floor': 0},
    ['clipPeak'],
    .5,
    1.0,
  );
  for (final (id, base, set) in [
    (
      'over full scale',
      e3,
      [
        [20000, 3, 1.2],
      ],
    ),
    (
      'not a number',
      e3,
      [
        [20000, 1, 'nan'],
      ],
    ),
  ]) {
    add('judge', id, withValue(base, ['signal', 'set'], set));
  }
}

void _captureCases(_Add add) {
  Json signal(int rate) => {
    'rate': rate,
    'n': rate,
    'tones': [
      ...partials(196, amp: .2),
      {'hz': 6000, 'amp': .3},
    ],
    'noise': [.01, 7],
  };
  // Ten chunks of 0.1 s; [shift] moves the chunk of that number.
  List<List<Object>> chunks(
    int rate, {
    Map<int, int> shift = const {},
    Set<int> playback = const {},
    Set<int> without = const {},
  }) => [
    for (var k = 0; k < 10; k++)
      if (!without.contains(k))
        [
          5000000 + k * 100000 + (shift[k] ?? 0),
          k * rate ~/ 10,
          rate ~/ 10,
          playback.contains(k),
        ],
  ];
  const slices = [
    [5000000, 6000000],
    [5123456, 5678901],
    [4980000, 5100000],
    [4979999, 5100000],
    [5900000, 6020000],
    [5900000, 6020001],
    [7000000, 7100000],
    [5500000, 5500000],
    [5500000, 5400000],
    [5200000, 5400000, 5500000, 5600000],
    [5200000, 5400000, 5600000, 5700000],
  ];
  for (final rate in [16000, 44100, 48000]) {
    add('capture', 'steady @$rate', {
      'signal': signal(rate),
      'chunks': chunks(rate, playback: {5}),
      'slices': slices,
    });
  }
  void at48(String id, List<List<Object>> chunks, [Json more = const {}]) =>
      add('capture', id, {
        'signal': signal(48000),
        'slices': slices.take(3).toList(),
        'chunks': chunks,
        ...more,
      });
  for (final late in [19999, 20000, 20001, -30000]) {
    at48('one chunk $late us off', chunks(48000, shift: {3: late}));
  }
  at48('hole', chunks(48000, without: {4, 5}));
  for (final keep in [.2, .299999, .3, 0]) {
    at48('keep $keep s', chunks(48000), {'keep': keep});
  }
  // Eight seconds are kept when nothing else is said.
  for (final last in [13000000, 13000001]) {
    at48('usual length, $last', [
      ...chunks(48000).take(2),
      [last, 0, 4800, false],
    ]);
  }
  at48('a chunk inside another', [
    [5000000, 0, 24000, false],
    [5100000, 4800, 4800, false],
    [5500000, 24000, 24000, false],
  ]);
  at48('digital silence', chunks(48000), {
    'signal': {'rate': 48000, 'n': 48000},
  });
  at48('nothing', []);
  final first = chunks(48000).take(4), rest = chunks(48000).skip(4);
  at48('cleared', [...first, [], ...rest]);
  at48('cleared at the end', [...first, ...rest, []]);
  at48('another rate', [
    ...first,
    for (final c in rest) [...c, 44100],
  ]);
  at48('empty chunk', [
    [5000000, 0, 0, false],
    ...first,
  ]);
  at48('no rate', [
    [5000000, 0, 10, false, 0],
  ]);
}

void _windowCases(_Add add) {
  for (final duration in [
    0, 100000, 199999, 200999, 201000, 399999, 400000, 2000000, //
  ]) {
    add('window', 'note of $duration us', {'duration': duration});
  }
  for (final gap in [0, 100001, 319999, 320001, 519999, 520001, 2000000]) {
    add('window', 'gap of $gap us', {
      'duration': 250000,
      'prev': gap,
      'next': gap,
    });
  }
  add('window', 'one neighbour', {'duration': 250000, 'next': 200000});
  add('window', 'other share', {
    'duration': 250000,
    'prev': 200001,
    'next': 200001,
    'share': .25,
    'minAnalysisMs': 200,
  });
}

void _monitorCases(_Add add) {
  List<Object?> note(
    String mark, [
    String? reason,
    int now = 0,
    bool short = false,
  ]) => ['note', mark, reason, short, now];
  void steps(String id, List<List<Object?>> s) =>
      add('monitor', id, {'steps': s});

  steps('levels', [
    ['level', -54.0001, 0],
    ['level', -54, 0],
    ['floor', -50, 0],
    ['level', -44.0001, 0],
    ['level', -44, 0],
    ['level', -47, 0],
    ['level', -20, 0],
    ['level', 3, 0],
    ['level', -95, 0],
  ]);
  steps('how long unclear', [
    ['floor', -70, 0],
    ['level', -30, 0],
    note('couldNotHear', 'unclear', 1000),
    ['level', -30, 1501000],
    ['level', -30, 1501001],
    note('couldNotHear', 'tooLoud', 2000000),
    note('correct', null, 2000001),
    note('couldNotHear', 'tooQuiet', 9000000),
    note('couldNotHear', 'noAttack', 9000000),
    note('couldNotHear', 'appPlayback', 9000000),
  ]);
  steps('three in a row', [
    note('couldNotHear', 'noAttack'),
    note('pending'),
    note('couldNotHear', 'skipped'),
    note('couldNotHear', null, 0, true),
    note('correct'),
    note('couldNotHear', 'tooQuiet'),
    note('couldNotHear', 'tooQuiet'),
    note('couldNotHear', 'tooQuiet'),
  ]);
  // Two of eight are exactly a quarter, three of eleven are more.
  steps('more than a quarter', [
    for (final k in [1, 0, 0, 1, 0, 0, 0, 0, 0, 0, 1, 0])
      k == 1 ? note('couldNotHear', 'unclear') : note('differentNote'),
  ]);
  // No verdict before eight notes; pending and skipped ones do not count.
  steps('three of eight', [
    for (final k in [1, 0, 1, 2, 3, 0, 0, 1, 0, 0])
      switch (k) {
        0 => note('correct'),
        1 => note('couldNotHear', 'noAttack'),
        2 => note('pending'),
        _ => note('couldNotHear', 'skipped'),
      },
    ['dismiss', 1000],
    note('correct', null, 2000),
    // The counts of the run stay, so the card comes back after the pause.
    note('correct', null, 300001000),
  ]);
  steps('no reason is not unclear', [
    ['floor', -70, 0],
    ['level', -30, 0],
    note('couldNotHear', null, 1000),
  ]);
  // O2-116 S14: two unclear results, silence between them or not; a clear one
  // starts the count anew.
  steps('two unclear', [
    note('couldNotHear', 'noAttack'),
    note('couldNotHear', 'unclear'),
    note('correct'),
    note('couldNotHear', 'tooLoud'),
    note('couldNotHear', 'noAttack'),
    note('couldNotHear', 'tooQuiet'),
    ['dismiss', 0],
    note('couldNotHear', 'appPlayback', 300000001),
    note('differentNote', null, 300000002),
    note('couldNotHear', 'unclear', 300000003),
  ]);
  steps('dismissed and back', [
    for (var k = 0; k < 10; k++)
      note('couldNotHear', k.isEven ? 'noAttack' : 'unclear', k, k > 7),
    ['dismiss', 1000],
    for (final now in [2000, 2001, 300000999, 300001000])
      note('couldNotHear', 'noAttack', now),
  ]);
}

void _hintCases(_Add add, _Limit limit) {
  List<List<Object>> notes(Map<String, int> count, {int short = 0}) {
    final all = [
      for (final e in count.entries)
        for (var k = 0; k < e.value; k++) e.key,
    ];
    return [
      for (var k = 0; k < all.length; k++) [all[k], k < short],
    ];
  }

  for (final reason in [
    'noAttack', 'tooQuiet', 'tooLoud', 'unclear', 'appPlayback', //
  ]) {
    for (final room in ['unknown', 'quiet', 'noisy']) {
      add('hint', '$reason, $room room', {
        'recent': notes({reason: 4}),
        'room': room,
      });
      add('hint', '$reason, $room room, voice isolation', {
        'recent': notes({reason: 4}),
        'room': room,
        'warnings': ['voiceIsolation'],
      });
    }
    // Half of them is enough, less is not; two notes are enough.
    for (final (some, others) in [
      (4, 4),
      (3, 4),
      (49, 50),
      (3, 0),
      (2, 0),
      (1, 0),
    ]) {
      add('hint', '$reason $some of ${some + others}', {
        'recent': notes({reason: some, 'skipped': others}),
        'room': reason == 'unclear' ? 'noisy' : 'quiet',
      });
    }
  }
  // Two reasons, each with half of the notes, and what else may speak first:
  // the order of the hints decides.
  for (final (a, b) in [
    ('tooLoud', 'appPlayback'),
    ('tooLoud', 'unclear'),
    ('tooLoud', 'noAttack'),
    ('appPlayback', 'unclear'),
    ('appPlayback', 'tooQuiet'),
    ('unclear', 'noAttack'),
  ]) {
    for (final (id, more) in [
      ('quiet', {'room': 'quiet'}),
      ('noisy', {'room': 'noisy'}),
      ('denied', {'denied': true}),
      (
        'isolation',
        {
          'warnings': ['voiceIsolation'],
        },
      ),
      ('headset', {'headset': true}),
      ('silent', {'floor': -160, 'peak': -160, 'inLine': -160}),
      ('only the room', {'floor': -60, 'peak': -58, 'inLine': -58}),
    ]) {
      for (final short in [0, 8]) {
        add('hint', '$a and $b, $id, $short short', {
          'recent': notes({a: 4, b: 4}, short: short),
          'room': 'noisy',
          ...more,
        });
      }
    }
  }
  final input = <String, dynamic>{
    'denied': true,
    'recent': notes({'noAttack': 4}, short: 4),
    'room': 'quiet',
    'floor': -60,
    'peak': -58,
    'inLine': -100.5,
    'headset': true,
    'warnings': ['wideSpectrum', 'voiceIsolation'],
  };
  final noDevice = {
    ...input,
    'denied': false,
    'headset': false,
    'warnings': <String>[],
  };
  add('hint', 'everything', input);
  // Taking the winner away shows the next one.
  for (final (key, value) in [
    ('denied', false),
    ('warnings', ['wideSpectrum', 'bluetoothMic', 'headsetMic']),
    ('headset', false),
    ('inLine', -58),
    ('peak', null),
    ('recent', notes({'noAttack': 4}, short: 1)),
    ('room', 'unknown'),
  ]) {
    input[key] = value;
    add('hint', 'without $key', input);
  }
  add('hint', 'too few notes', {
    ...noDevice,
    'inLine': null,
    'peak': null,
    'recent': notes({'noAttack': 2}, short: 2),
  });
  add('hint', 'no notes', {'recent': <Object>[], 'room': 'noisy'});
  final heard = {...noDevice, 'inLine': -58};
  add('hint', 'peak without a floor', {...heard, 'floor': null});
  limit('hint', 'only the room', heard, ['peak'], -60, -20);
  limit('hint', 'a silent count-in', heard, ['floor'], -160, -80);
  limit('hint', 'silent microphone', noDevice, ['inLine'], -160, -20);

  for (final bpm in [60, 99, 100, 101, 200, 0, -10]) {
    add('short', 'at $bpm', {
      'line': '4/4: q ee s s s s q | h. ee',
      'bpm': bpm,
    });
  }
  limit(
    'short',
    'length of a note',
    {'line': '4/4: ee ee ee ee', 'bpm': 100},
    ['bpm'],
    100,
    300,
  );

  Json tone(double amp, [int n = 4800]) => {
    'rate': 48000,
    'n': n,
    'tones': partials(196, amp: amp),
  };
  void levels(String id, List<num> levels) =>
      add('room', id, {'signals': <Object>[], 'levels': levels});
  add('room', 'chunks', {
    'signals': [tone(.1), tone(.001), tone(0), tone(.02), tone(.3, 0)],
  });
  levels('nothing', []);
  levels('even count', [-50, -70, -40, -60]);
  for (final level in [-55, -54.9999, -45, -44.9999]) {
    levels('floor $level', [level]);
  }
}

void _fixCases(_Add add, _Limit limit) {
  const rhythm = '4/4: q q q q | q q q q | q q q q | q q q q | q q q q';
  const pitch = 'E2 F2 G2 F2 | E2 F2 G2 F2 | E2 F2 G2 F2 | E2 F2 G2 F2';
  // One letter per note: c right, e early, l late, z different with no
  // offset, n different and not measured, m no attack, u unclear, p pending.
  List<List<Object?>> notes(String marks, {int pass = 0}) => [
    for (var k = 0; k < marks.length; k++)
      [
        k,
        k ~/ 4,
        pass,
        ...switch (marks[k]) {
          'c' => ['correct', null, 5.0],
          'e' => ['differentNote', null, -120.0],
          'l' => ['differentNote', null, 130.5],
          'z' => ['differentNote', null, 0.0],
          'n' => ['differentNote', null, null],
          'm' => ['couldNotHear', 'noAttack', null],
          'u' => ['couldNotHear', 'unclear', null],
          _ => ['pending', null, null],
        },
      ],
  ];
  const pool = [
    ['gtr-s1-m02-01', 'gtr', '4/4: q q q q'],
    ['gtr-s1-m03-01', 'gtr', 'E2 F2 G2'],
    ['gtr-s1-m02-09', 'gtr', '4/4: q q h'],
    ['gtr-s1-m03-02', 'gtr', null],
    ['gtr-s1-m03-03', 'gtr', 'no line at all'],
    ['gtr-s1-m03-04', 'gtr', '4/4: q q q q'],
    ['gtr-s1-m04-01', 'gtr', '4/4: q q q q'],
    ['ear-s1-m01-01', 'ear', '4/4: q q q q'],
  ];
  Json run(String marks, {bool beats = true}) => {
    'line': beats ? rhythm : pitch,
    if (beats) 'onTimeMs': 90,
    if (beats) 'minAccuracy': .75,
    'notes': notes(marks),
    'pool': pool,
  };
  for (final marks in [
    'cccccccccccccccc', // clear
    'cccceecccccccccc', // two early are too small a share
    'cccceeccecccecccc', // early, just under a quarter
    'cccceeccecccec', // early
    'cccclllcclcccccc', // late
    'eecccccclllccccl', // late is more
    'eeccccccllccccee', // early is more
    'eelleellcccccccc', // as many: early first
    'mmmmeeeecccccccc', // as many: early before missed
    'mmmmllllcccccccc', // as many: late before missed
    'mmccmmcccccccccc', // missed
    'mmmmmccccccccccc', // below the heard share
    'uuuucccccccccccc', // unclear is not a finding
    'zzzznnnncccccccc', // different, no direction
    'ccm', 'cce', 'cc', 'ccc', 'ee', 'eec', 'ecc', 'pppp', 'ppppcccc', '', //
  ]) {
    add('fix', 'beats "$marks"', run(marks));
    add('fix', 'notes "$marks"', run(marks, beats: false));
  }
  for (final (heard, unheard) in [(7, 3), (6, 3), (9, 4), (14, 6), (13, 6)]) {
    add('fix', 'heard $heard, not $unheard', run('c' * heard + 'u' * unheard));
  }
  limit('fix', 'accuracy', run('cccceecccccccccc'), ['minAccuracy'], .5, .99);
  // 14 of 16 is exactly the minimum; a rounding error below it still passes.
  for (final min in [.875, .8750000005]) {
    add('fix', 'accuracy of .875, minimum $min', {
      ...run('cccceecccccccccc'),
      'minAccuracy': min,
    });
  }
  add('fix', 'only the last pass counts', {
    ...run(''),
    'notes': [...notes('eeeeeeee'), ...notes('cccccccc', pass: 1)],
  });
  add('fix', 'an older pass comes later', {
    ...run(''),
    'notes': [...notes('eeeeeeee', pass: 1), ...notes('cccccccc')],
  });
  add('fix', 'one bar', run('cccceeeecccccccc'));

  // The repeat plan and the climb back.
  final early = run('cccceeccecccec'), clear = run('cccccccccccccccc');
  for (final (id, base) in [('early', early), ('clear', clear)]) {
    for (final bpm in [32, 45, 59, 60, 80, 96]) {
      for (final anchor in [null, 60]) {
        add('fix', '$id at $bpm, from $anchor', {
          ...base,
          'bpm': bpm,
          'anchor': anchor,
        });
      }
    }
    add('fix', '$id, free tempo', {...base, 'free': true, 'anchor': 90});
    add('fix', '$id, low target', {...base, 'target': 16, 'anchor': 90});
    add('fix', '$id, high target', {
      ...base,
      'target': 280,
      'bpm': 290,
      'anchor': 330,
    });
  }
  add('fix', 'no earlier lesson', {...early, 'lesson': 'gtr-s1-m01-01'});
  add('fix', 'pitch, earlier lesson', run('nnnncccccccc', beats: false));
}
