// OST-067 R5 (O2-139): cases for the practice judge (capture buffer, note
// mark and reason, microphone state, hint, one correction) and the answer of
// the Dart code. The Rust half is `rust/parity/tests/r5_judge.rs`.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/practice/loop/hearing_hint.dart';
import 'package:ostinato/app/practice/loop/listen_try_fix.dart';
import 'package:ostinato/app/practice/loop/practice_judge.dart';
import 'package:ostinato/app/practice/loop/practice_marks.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';
import 'package:ostinato/app/practice/setup/latency_calibration.dart'
    show chunkLevelDb, medianLevelDb;
import 'package:ostinato/app/practice/setup/setup_audio_controller.dart'
    show kHeardAboveFloorDb, roomNoiseFor;
import 'package:ostinato/app/practice/setup/setup_warning.dart';
import 'package:ostinato_audio/ostinato_audio.dart';

import 'listening_vectors.dart';
import 'sound_vectors_eval.dart' show digest;

double? _d(Object? v) => (v as num?)?.toDouble();
PracticeMark _mark(Object? v) => PracticeMark.values.byName(v as String);
HearingReason? _reason(Object? v) =>
    v == null ? null : HearingReason.values.byName(v as String);

/// The Dart answer; `{error: true}` where Dart throws.
Json evaluateJudge(String kind, Json input) {
  try {
    return _evaluate(kind, input);
  } on TypeError {
    rethrow; // a wrong case, not an answer
  } on Error {
    return {'error': true};
  }
}

Json _evaluate(String kind, Json i) => switch (kind) {
  'judge' => _judge(i),
  'capture' => _capture(i),
  'window' => _window(i),
  'monitor' => _monitor(i),
  'hint' => _hint(i),
  'short' => _short(i),
  'room' => _room(i),
  'fix' => _fix(i),
  _ => throw ArgumentError(kind),
};

JudgeConfig _config(Json i) {
  const base = JudgeConfig();
  return JudgeConfig(
    maxShareOfGap: _d(i['share']) ?? base.maxShareOfGap,
    minAnalysisMs: i['minAnalysisMs'] as int? ?? base.minAnalysisMs,
    clipPeak: _d(i['clipPeak']) ?? base.clipPeak,
  );
}

/// The request of a `judge` case.
NoteJudgeRequest judgeRequest(Json i) {
  final signal = i['signal'] as Json;
  return NoteJudgeRequest(
    samples: Float64List.fromList(buildSignal(signal)),
    sampleRate: signal['rate'] as int,
    kind: PracticeEventKind.values.byName(i['kind'] as String? ?? 'pitch'),
    expectedMidi: i['midi'] as int?,
    expectedIndex: i['expected'] as int,
    searchFrom: i['from'] as int,
    searchTo: i['to'] as int,
    analysisMs: i['analysisMs'] as int? ?? 320,
    roomFloorDb: _d(i['floor']),
    playback: i['playback'] as bool? ?? false,
    incomplete: i['incomplete'] as bool? ?? false,
    config: _config(i),
  );
}

/// The note starts the Rust half judges at (pitch cases only): the trained
/// detector is in Dart, so the vector file carries what it heard.
Json? judgeNoteStarts(Json i) {
  try {
    final r = judgeRequest(i);
    if (r.kind != PracticeEventKind.pitch) return null;
    return {'noteStarts': noteAttacks(r.samples, r.sampleRate, r.kind)};
  } on TypeError {
    rethrow;
  } on Error {
    return null;
  }
}

/// Every field of a judgement, as the vector file keeps it.
Json judgementJson(NoteJudgement j) => {
  'mark': j.mark.name,
  'reason': j.reason?.name,
  'attack': j.attackIndex,
  'midi': j.observedMidi,
  'cents': j.centsFromExpected,
};

Json _judge(Json i) => judgementJson(judgeNote(judgeRequest(i)));

Json _capture(Json i) {
  final signal = i['signal'] as Json;
  final all = buildSignal(signal);
  final keep = _d(i['keep']);
  final buffer = keep == null
      ? CaptureBuffer()
      : CaptureBuffer(keepSeconds: keep);
  final levels = <double>[], ends = <int?>[];
  for (final c in (i['chunks'] as List).cast<List<dynamic>>()) {
    if (c.isEmpty) {
      buffer.clear();
      ends.add(buffer.endUs);
      continue;
    }
    final first = c[1] as int;
    levels.add(
      buffer.push(
        AudioChunk(
          samples: all.sublist(first, first + (c[2] as int)),
          sampleRate: c.length > 4 ? c[4] as int : signal['rate'] as int,
          tStartUs: c[0] as int,
          clockDomain: AudioClockDomain.monotonic,
          playbackActive: c[3] as bool,
        ),
      ),
    );
    ends.add(buffer.endUs);
  }
  return {
    'levels': levels,
    'ends': ends,
    'rate': buffer.sampleRate,
    'empty': buffer.isEmpty,
    'slices': [
      for (final s in (i['slices'] as List).cast<List<dynamic>>())
        _slice(
          s.length > 2
              ? buffer.slice(
                  s[0] as int,
                  s[1] as int,
                  flagFromUs: s[2] as int,
                  flagToUs: s[3] as int,
                )
              : buffer.slice(s[0] as int, s[1] as int),
        ),
    ],
  };
}

Json _slice(CaptureSlice s) => {
  ...digest(s.samples),
  'playback': s.playback,
  'incomplete': s.incomplete,
  'index': s.indexOf(s.startUs + 123457),
  'before': s.indexOf(s.startUs - 31),
  'time': s.timeOf(4321),
};

Json _window(Json i) {
  final w = NoteWindow.forNote(
    expectedUs: i['expected'] as int? ?? 1000000,
    durationUs: i['duration'] as int,
    prevGapUs: i['prev'] as int?,
    nextGapUs: i['next'] as int?,
    config: _config(i),
  );
  return {
    'from': w.searchFromUs,
    'to': w.searchToUs,
    'analysisMs': w.analysisMs,
    'readyAt': w.readyAtUs,
  };
}

/// Steps: `floor db`, `level db now`, `note mark reason short now`,
/// `dismiss now`; the whole state after every step.
Json _monitor(Json i) {
  final m = HearingMonitor();
  final seen = <Json>[];
  for (final s in (i['steps'] as List).cast<List<dynamic>>()) {
    final now = s.last as int;
    switch (s[0]) {
      case 'floor':
        m.roomFloorDb = _d(s[1]);
      case 'level':
        m.observeLevel(_d(s[1])!);
      case 'note':
        m.observe(
          NoteJudgement(_mark(s[1]), reason: _reason(s[2])),
          now,
          short: s[3] as bool,
        );
      case 'dismiss':
        m.dismissSetupCard(now);
      default:
        throw StateError('$s');
    }
    seen.add({
      'state': m.state(now).name,
      'meter': m.meter,
      'card': m.setupCardDue,
      'row': m.consecutiveUnheard,
      'peak': m.peakLevelDb,
      'recent': [
        for (final o in m.recentUnheard) '${o.reason.name} ${o.short}',
      ],
    });
  }
  return {'seen': seen};
}

Json _hint(Json i) {
  final h = selectHearingHint(
    HearingHintInput(
      permissionDenied: i['denied'] as bool? ?? false,
      recent: [
        for (final o in (i['recent'] as List).cast<List<dynamic>>())
          HearingObservation(_reason(o[0])!, short: o[1] as bool),
      ],
      room: HearingRoom.values.byName(i['room'] as String? ?? 'unknown'),
      floorDb: _d(i['floor']),
      peakLevelDb: _d(i['peak']),
      loudestInLineDb: _d(i['inLine']),
      headsetInput: i['headset'] as bool? ?? false,
      setupWarnings: [
        for (final w in i['warnings'] as List? ?? const [])
          SetupWarning.values.byName(w as String),
      ],
    ),
  );
  return {'hint': h.name, 'action': hearingHintAction(h).name};
}

Json _short(Json i) {
  final events = PracticeScore.parse(i['line'] as String).events;
  final bpm = i['bpm'] as num;
  return {
    'short': [
      for (final e in events)
        HearingObservation.of(HearingReason.unclear, e, events, bpm).short,
    ],
    'alone': [for (final e in events) isShortNote(e, [], bpm)],
  };
}

Json _room(Json i) {
  final levels = [
    for (final s in (i['signals'] as List).cast<Json>())
      chunkLevelDb(buildSignal(s)),
    for (final v in i['levels'] as List? ?? const []) _d(v)!,
  ];
  final floor = medianLevelDb(levels);
  return {
    'levels': levels,
    'floor': floor,
    'floorOf': HearingMonitor.floorOf(levels),
    'noise': roomNoiseFor(floor).name,
    'heardAbove': kHeardAboveFloorDb,
    'stages': [
      for (final us in const [-1, 0, 3999999, 4000000, 7999999, 8000000])
        waitStageOf(us).name,
    ],
  };
}

V1Lesson _lesson(String id, String course, String? line) {
  final file = course == 'gtr'
      ? 'content/v1/gtr/gtr-s1-m03-04.json'
      : 'content/v1/ear/ear-s1-m01-01.json';
  final json = jsonDecode(File(file).readAsStringSync()) as Json;
  final practice = json['practice'] as Json;
  json['id'] = id;
  line == null ? practice.remove('sequence') : practice['sequence'] = line;
  return V1Lesson.fromJson(json);
}

/// `notes`: `[event, bar, pass, mark, reason, timing]`; `pool`:
/// `[id, course, line]`.
Json _fix(Json i) {
  final onTimeMs = i['onTimeMs'] as int?;
  final summary = PracticeRunSummary.of(
    score: PracticeScore.parse(i['line'] as String),
    outcomes: [
      for (final o in (i['notes'] as List).cast<List<dynamic>>())
        NoteOutcome(
          eventIndex: o[0] as int,
          bar: o[1] as int,
          pass: o[2] as int,
          mark: _mark(o[3]),
          reason: _reason(o[4]),
          timingMs: _d(o[5]),
        ),
    ],
    bpm: i['bpm'] as int? ?? 60,
    openBpm: 60,
    targetBpm: i['target'] as int? ?? 80,
    completed: true,
    loopUsed: false,
    waitUsed: false,
    criteria: PassCriteria(
      minAccuracy: _d(i['minAccuracy']) ?? .8,
      onTimeMs: onTimeMs,
    ),
  );
  final r = ListenTryFix.of(
    summary,
    lesson: _lesson(i['lesson'] as String? ?? 'gtr-s1-m03-04', 'gtr', 'q q'),
    freeTempo: i['free'] as bool? ?? false,
    anchorBpm: i['anchor'] as int?,
    pool: [
      for (final l in (i['pool'] as List? ?? const []).cast<List<dynamic>>())
        _lesson(l[0] as String, l[1] as String, l[2] as String?),
    ],
  );
  return switch (r) {
    FixUnmeasured(:final reason) => {'result': reason.name},
    FixClear(:final nextBpm) => {'result': 'clear', 'next': nextBpm},
    FixNoClearDifference() => {'result': 'noClearDifference'},
    FixCorrection(:final kind, :final bar, :final count, :final plan) => {
      'result': kind.name,
      'bar': bar,
      'count': count,
      'steps': plan.steps,
      'next': plan.nextBpm,
      'loop': plan.loop == null ? null : [plan.loop!.first, plan.loop!.last],
      'exercise': plan.nextExercise?.id,
    },
  };
}
