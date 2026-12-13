// OST-068 R6 dilim 3a: `practice_outcome` değerlendiricisi (Dart yarısı).
// `rust/parity/fixtures/practice_outcome.v1.json` vakalarını Dart
// uygulamasında koşturur; Rust portu (`rust/src/practice/outcome.rs`) aynı
// vakaları aynı çıktıyla vermelidir. Çıktı JSON'a yazılabilir düz veridir.
import 'dart:convert';
import 'dart:io';

import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/practice/loop/practice_marks.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';

typedef Json = Map<String, dynamic>;

Object? evaluate(String kind, Json input) => switch (kind) {
  'criteria_for_lesson' => _criteriaForLesson(input),
  'run_summary' => _runSummary(input),
  _ => throw ArgumentError('unknown kind $kind'),
};

// --- PassCriteria.forLesson ---------------------------------------------

/// Gerçek bir ders dosyasının gövdesi, vakanın düz alanlarıyla ezilerek
/// `V1Lesson`'a çevrilir (ayrıştırma Dart'ta kalır; Rust düz alan alır).
V1Lesson _lesson(Json i) {
  final base =
      jsonDecode(File('content/v1/gtr/gtr-s1-m02-02.json').readAsStringSync())
          as Json;
  final level = i['level'] as int;
  final measurement = (i['measurement'] as List).cast<String>();
  final practice = base['practice'] as Json;
  practice['measurement'] = measurement;
  practice['pass'] = <String, dynamic>{
    'levelDefault': i['level_default'] as bool,
    if (i['text'] != null) 'text': i['text'],
    if (i['min_correct'] != null) 'minCorrect': i['min_correct'],
  };
  if (i['sequence'] == null) {
    practice.remove('sequence');
  } else {
    practice['sequence'] = i['sequence'];
  }
  base['id'] = 'gtr-s$level-m02-02';
  base['fallback'] = V1Fallback.forMeasurement(measurement).name;
  base['expertPending'] = i['expert_pending'] as bool;
  return V1Lesson.fromJson(base);
}

Json _criteriaForLesson(Json i) {
  final lesson = _lesson(i);
  final seq = i['sequence'] as String?;
  final c = PassCriteria.forLesson(
    lesson,
    score: seq == null ? null : PracticeScore.parse(seq),
  );
  return _criteria(c);
}

Json _criteria(PassCriteria c) => {
  'min_accuracy': c.minAccuracy,
  'min_heard': c.minHeard,
  'tempo_gate': c.tempoGate.name,
  'min_correct': c.minCorrect,
  'custom_text': c.customText == null
      ? null
      : {'en': c.customText!.en, 'tr': c.customText!.tr},
  'expert_pending': c.expertPending,
  'on_time_ms': c.onTimeMs,
  'rhythm': c.rhythm,
};

// --- PracticeRunSummary.of ----------------------------------------------

PracticeMark _mark(String n) => PracticeMark.values.byName(n);

PassCriteria _criteriaIn(Json? c) {
  if (c == null) return const PassCriteria(minAccuracy: .8);
  return PassCriteria(
    minAccuracy: (c['min_accuracy'] as num).toDouble(),
    minHeard: (c['min_heard'] as num?)?.toDouble() ?? .8,
    tempoGate: c['target_only'] == true
        ? TempoGate.targetOnly
        : TempoGate.openingOpensNext,
    minCorrect: c['min_correct'] as int?,
    onTimeMs: c['on_time_ms'] as int?,
  );
}

Json _runSummary(Json i) {
  final score = PracticeScore.parse(i['sequence'] as String);
  final outcomes = [
    for (final o in (i['outcomes'] as List).cast<Json>())
      NoteOutcome(
        eventIndex: o['event_index'] as int,
        bar: o['bar'] as int,
        pass: o['pass'] as int,
        mark: _mark(o['mark'] as String),
        timingMs: (o['timing_ms'] as num?)?.toDouble(),
      ),
  ];
  final s = PracticeRunSummary.of(
    score: score,
    outcomes: outcomes,
    bpm: i['bpm'] as int,
    openBpm: i['open'] as int,
    targetBpm: i['target'] as int,
    completed: i['completed'] as bool,
    loopUsed: i['loop'] as bool,
    waitUsed: i['wait'] as bool,
    criteria: _criteriaIn(i['criteria'] as Json?),
    timingCalibrated: i['timing_calibrated'] as bool,
  );
  final g = s.gate;
  final loop = s.loopSuggestion;
  return {
    'correct': s.correct,
    'different': s.different,
    'unheard': s.unheard,
    'total': s.total,
    'accuracy': s.accuracy,
    'heard': s.heard,
    'bpm': s.bpm,
    'open_bpm': s.openBpm,
    'target_bpm': s.targetBpm,
    'gate': {
      'eligible': g.eligible,
      'passed': g.passed,
      'completed': g.completed,
      'heard_too_low': g.heardTooLow,
      'ineligible': [for (final x in g.ineligible) x.name],
      'checks': [
        for (final c in g.checks)
          {
            'kind': c.kind.name,
            'ok': c.ok,
            'value': c.value,
            'threshold': c.threshold,
          },
      ],
    },
    'error_bars': s.errorBars,
    'last_marks': {
      for (final e in s.lastMarks.entries)
        '${e.key}': {
          'bar': e.value.bar,
          'pass': e.value.pass,
          'mark': e.value.mark.name,
        },
    },
    'median_timing_ms': s.medianTimingMs,
    'timing_calibrated': s.timingCalibrated,
    'next_step': s.nextStep.name,
    'shown_step': s.shownStep.name,
    'loop_suggestion': loop == null
        ? null
        : {'first': loop.first, 'last': loop.last},
  };
}
