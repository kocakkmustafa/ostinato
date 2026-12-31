// O2-145: the practice judge in Rust (`judge_practice_note`), asked with the
// same request as the Dart judge. Conversion only. Asked by the measuring
// mode (`judge_compare.dart`) and, closed, by `rust_first_judge.dart`.
import 'dart:isolate';

import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart'
    show Int64List;
import 'package:ostinato/src/rust/api.dart';

import 'practice_judge.dart';
import 'practice_marks.dart';
import 'practice_score.dart';
import 'rust_bridge_loader.dart';

/// Needs a loaded bridge. Throws what the boundary throws (error, panic).
NoteJudgement judgeNoteInRust(NoteJudgeRequest r) {
  final a = judgePracticeNote(
    input: NoteJudgeInput(
      samples: r.samples,
      sampleRate: r.sampleRate,
      kind: switch (r.kind) {
        PracticeEventKind.pitch => NoteJudgeKind.pitch,
        PracticeEventKind.onset => NoteJudgeKind.onset,
        PracticeEventKind.degree => NoteJudgeKind.degree,
      },
      expectedMidi: r.expectedMidi,
      expectedIndex: r.expectedIndex,
      searchFrom: r.searchFrom,
      searchTo: r.searchTo,
      analysisMs: r.analysisMs,
      roomFloorDb: r.roomFloorDb,
      playback: r.playback,
      incomplete: r.incomplete,
      skipAfterOnsetMs: r.config.skipAfterOnsetMs,
      minAnalysisMs: r.config.minAnalysisMs,
      clipPeak: r.config.clipPeak,
      // The trained detector lives in Dart only; Rust judges at its places.
      // A rate without a time grid is left for the boundary to refuse.
      noteStarts: r.kind == PracticeEventKind.pitch && r.sampleRate > 0
          ? Int64List.fromList(noteAttacks(r.samples, r.sampleRate, r.kind))
          : null,
    ),
  );
  return NoteJudgement(
    switch (a.mark) {
      NoteJudgeMark.correct => PracticeMark.correct,
      NoteJudgeMark.differentNote => PracticeMark.differentNote,
      NoteJudgeMark.couldNotHear => PracticeMark.couldNotHear,
    },
    reason: switch (a.reason) {
      null => null,
      NoteJudgeReason.noAttack => HearingReason.noAttack,
      NoteJudgeReason.tooQuiet => HearingReason.tooQuiet,
      NoteJudgeReason.tooLoud => HearingReason.tooLoud,
      NoteJudgeReason.unclear => HearingReason.unclear,
      NoteJudgeReason.appPlayback => HearingReason.appPlayback,
    },
    attackIndex: a.attackIndex,
    observedMidi: a.observedMidi,
    centsFromExpected: a.centsFromExpected,
  );
}

/// The Rust answer with the time to load the bridge and the time of the call.
typedef TimedRustJudgement = ({NoteJudgement answer, int loadUs, int callUs});

/// The Rust judge the way [judgeNote] runs today: one new isolate per note.
/// A new isolate has to load the bridge again.
Future<TimedRustJudgement> judgeNoteInRustOffMain(
  NoteJudgeRequest r, {
  RustBridgeLoader loader = loadRustBridge,
}) => Isolate.run(() async {
  final watch = Stopwatch()..start();
  await loader();
  final loadUs = watch.elapsedMicroseconds;
  final answer = judgeNoteInRust(r);
  return (
    answer: answer,
    loadUs: loadUs,
    callUs: watch.elapsedMicroseconds - loadUs,
  );
});

/// Cents may differ in the last digits (another maths library); anything the
/// learner can see must be equal.
const double kSameCents = 1e-6;

/// Names of the fields in which two judgements of one request differ.
List<String> judgementDifference(NoteJudgement a, NoteJudgement b) {
  final x = a.centsFromExpected, y = b.centsFromExpected;
  return [
    if (a.mark != b.mark) 'mark',
    if (a.reason != b.reason) 'reason',
    if (a.attackIndex != b.attackIndex) 'attack',
    if (a.observedMidi != b.observedMidi) 'midi',
    if (x == null || y == null ? x != y : !((x - y).abs() <= kSameCents))
      'cents',
  ];
}
