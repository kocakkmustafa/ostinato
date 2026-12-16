// OST-068 R6 dilim 2: pratik döngüsü saf kümesinin Dart değerlendiricisi.
// `rust/parity/fixtures/practice_pure.v1.json` vakalarını Dart uygulamasında
// koşturur; Rust portu (`rust/src/practice/`) aynı vakaları aynı çıktıyla
// vermelidir. Çıktı JSON'a yazılabilir düz veridir (Map/List/num/String/bool).
import 'package:ostinato/app/practice/loop/practice_marks.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_rhythm.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';
import 'package:ostinato/app/practice/loop/practice_tempo_ladder.dart';
import 'package:ostinato/app/practice/loop/practice_transport.dart';

typedef Json = Map<String, dynamic>;

/// Bir vakanın beklenen çıktısını Dart uygulamasından üretir.
Object? evaluate(String kind, Json input) => switch (kind) {
  'score_parse' => _scoreParse(input),
  'score_starting_in' => _startingIn(input),
  'guitar_tab_position' => _tab(input),
  'midi_name' => midiName(input['midi'] as int),
  'bar_range' => _barRange(input),
  'tempo' => _tempo(input),
  'ladder' => _ladder(input),
  'rhythm_tables' => _rhythmTables(),
  'rhythm_session' => _rhythmSession(input),
  'rhythm_remark' => _rhythmRemark(input),
  'median_of' => OnsetTimingReference.medianOf(_doubles(input['values'])),
  'marks' => _marks(),
  _ => throw ArgumentError('unknown kind $kind'),
};

List<double> _doubles(Object? v) => [
  for (final x in v! as List) (x as num).toDouble(),
];

// --- score ---------------------------------------------------------------

Json _scoreParse(Json i) {
  try {
    final s = PracticeScore.parse(
      i['sequence'] as String,
      powerChordLabels: (i['power_chord_labels'] as bool?) ?? false,
    );
    return {
      'ok': true,
      'beats_per_bar': s.beatsPerBar,
      'total_beats': s.totalBeats,
      'bar_count': s.barCount,
      'has_pitches': s.hasPitches,
      'is_rhythm_only': s.isRhythmOnly,
      'events': [
        for (final e in s.events)
          {
            'index': e.index,
            'kind': e.kind.name,
            'start_beat': e.startBeat,
            'duration_beats': e.durationBeats,
            'bar': e.bar,
            'midi': e.midi,
            'pitch_name': e.pitchName,
            'degree': e.degree,
            'degree_shift': e.degreeShift,
            'degree_octave': e.degreeOctave,
          },
      ],
    };
  } on FormatException {
    return {'ok': false};
  }
}

List<int> _startingIn(Json i) {
  final s = PracticeScore.parse(i['sequence'] as String);
  return [
    for (final e in s.startingIn(
      (i['from'] as num).toDouble(),
      (i['to'] as num).toDouble(),
    ))
      e.index,
  ];
}

Json? _tab(Json i) {
  final tuning = i['tuning'] as List?;
  final maxFret = i['max_fret'] as int?;
  final p = guitarTabPosition(
    i['midi'] as int,
    tuning: tuning == null ? kStandardTuningMidi : tuning.cast<int>(),
    maxFret: maxFret ?? 19,
  );
  return p == null ? null : {'string': p.string, 'fret': p.fret};
}

Json _barRange(Json i) {
  final r = barRange(
    PracticeScore.parse(i['sequence'] as String),
    i['first_bar'] as int,
    i['last_bar'] as int,
  );
  return {'start': r.start, 'end': r.end};
}

// --- tempo ---------------------------------------------------------------

Json _tempo(Json i) {
  final open = i['open'] as int;
  final target = i['target'] as int;
  final PracticeTempo t;
  try {
    t = PracticeTempo(openBpm: open, targetBpm: target, bpm: i['bpm'] as int?);
  } on ArgumentError {
    return {'ok': false};
  }
  final delta = i['delta'] as int?;
  return {
    'ok': true,
    'bpm': t.bpm,
    'min_bpm': PracticeTempo.minBpm(target),
    'max_bpm': PracticeTempo.maxBpm(target),
    'percent': t.percent,
    'at_target': t.atTarget,
    'at_opening': t.atOpening,
    'stepped_bpm': delta == null ? null : t.stepped(delta).bpm,
  };
}

// --- ladder ---------------------------------------------------------------

/// Vakanın `run` tarifinden Dart'ın gerçek `PracticeRunSummary`'si.
PracticeRunSummary _summary(Json run) {
  final score = PracticeScore.parse('E2 F2 G2 F2 | E2 F2 G2 F2');
  final marks = run['marks'] as String;
  PracticeMark mark(String c) => switch (c) {
    'c' => PracticeMark.correct,
    'd' => PracticeMark.differentNote,
    _ => PracticeMark.couldNotHear,
  };
  return PracticeRunSummary.of(
    score: score,
    outcomes: [
      for (var n = 0; n < marks.length; n++)
        NoteOutcome(
          eventIndex: n,
          bar: score.events[n].bar,
          pass: 0,
          mark: mark(marks[n]),
        ),
    ],
    bpm: run['bpm'] as int,
    openBpm: run['open'] as int,
    targetBpm: run['target'] as int,
    completed: run['completed'] as bool,
    loopUsed: run['loop'] as bool,
    waitUsed: run['wait'] as bool,
    criteria: PassCriteria(
      minAccuracy: (run['min_accuracy'] as num?)?.toDouble() ?? .8,
      minCorrect: run['min_correct'] as int?,
      tempoGate: run['target_only'] == true
          ? TempoGate.targetOnly
          : TempoGate.openingOpensNext,
    ),
  );
}

/// Merdivenin tükettiği kapı özeti (Rust'a girdi olarak verilir).
Json ladderGate(Json input) {
  final g = _summary(input['run'] as Json).gate;
  return {
    'eligible': g.eligible,
    'checks': [
      for (final c in g.checks) {'kind': c.kind.name, 'ok': c.ok},
    ],
  };
}

Json _ladder(Json i) {
  final open = i['open'] as int;
  final target = i['target'] as int;
  final summary = _summary(i['run'] as Json);
  final ladder = i['direct'] == true
      ? TempoLadder(
          available: i['available'] as bool,
          enabled: i['enabled'] as bool?,
          step: (i['step'] as int?) ?? 5,
        )
      : TempoLadder.forLesson(
          freeTempo: i['free_tempo'] as bool,
          tempo: PracticeTempo(openBpm: open, targetBpm: target),
        );
  final outcome = ladder.afterRun(summary);
  final current = PracticeTempo(
    openBpm: open,
    targetBpm: target,
    bpm: summary.bpm,
  );
  return {
    'available': ladder.available,
    'enabled': ladder.enabled,
    'step': ladder.step,
    'cleared': TempoLadder.cleared(summary),
    'outcome': switch (outcome) {
      null => null,
      TempoLadderStepped(:final fromBpm, :final nextBpm) => {
        'type': 'stepped',
        'from_bpm': fromBpm,
        'next_bpm': nextBpm,
      },
      TempoLadderHeld(:final bpm) => {'type': 'held', 'bpm': bpm},
      TempoLadderAtTarget(:final targetBpm) => {
        'type': 'at_target',
        'target_bpm': targetBpm,
      },
    },
    'applied_bpm': TempoLadder.apply(outcome, current).bpm,
  };
}

// --- rhythm ---------------------------------------------------------------

Json _rhythmTables() => {
  'on_time_window_ms': {
    for (final e in RhythmTiming.onTimeWindowMs.entries) '${e.key}': e.value,
  },
  'on_time_ratio': {
    for (final e in RhythmTiming.onTimeRatio.entries) '${e.key}': e.value,
  },
};

OnsetTimingReference _ref(Json i) => OnsetTimingReference(
  calibrated: i['calibrated'] as bool,
  windowMs: i['window_ms'] as int,
);

Json _rhythmSession(Json i) {
  final ref = _ref(i);
  final steps = <Json>[];
  for (final o in _doubles(i['offsets'])) {
    final r = ref.add(o);
    steps.add({
      'mark': r.mark.name,
      'timing_ms': r.timingMs,
      'reference_ms': ref.referenceMs,
    });
  }
  final probes = [
    for (final p in _doubles(i['probes'] ?? <double>[]))
      () {
        final r = ref.judge(p);
        return {'mark': r.mark.name, 'timing_ms': r.timingMs};
      }(),
  ];
  return {
    'steps': steps,
    'probes': probes,
    'final_reference_ms': ref.referenceMs,
  };
}

List<Json> _rhythmRemark(Json i) {
  final ref = _ref(i);
  for (final o in _doubles(i['offsets_pre'])) {
    ref.add(o);
  }
  final outcomes = [
    for (final o in i['outcomes'] as List)
      NoteOutcome(
        eventIndex: (o as Json)['event_index'] as int,
        bar: o['bar'] as int,
        pass: o['pass'] as int,
        mark: PracticeMark.values.byName(o['mark'] as String),
        reason: o['reason'] == null
            ? null
            : HearingReason.values.byName(o['reason'] as String),
        timingMs: (o['timing_ms'] as num?)?.toDouble(),
        offsetMs: (o['offset_ms'] as num?)?.toDouble(),
      ),
  ];
  return [
    for (final o in ref.remark(outcomes))
      {
        'event_index': o.eventIndex,
        'bar': o.bar,
        'pass': o.pass,
        'mark': o.mark.name,
        'reason': o.reason?.name,
        'timing_ms': o.timingMs,
        'offset_ms': o.offsetMs,
      },
  ];
}

// --- marks ---------------------------------------------------------------

Json _marks() => {
  'practice_mark': [for (final m in PracticeMark.values) m.name],
  'hearing_reason': [for (final r in HearingReason.values) r.name],
};
