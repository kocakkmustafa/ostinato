import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/practice_record_parts.dart';
import 'package:ostinato/app/test_flow/test_flow_store.dart';
import 'package:ostinato/src/rust/api.dart';

/// The app's stored rows of one lesson as the record that the Rust merge takes,
/// and back. In test/ because nothing in the app calls the merge yet; O2-088
/// moves it to lib/ together with its caller.
ProgressRecord progressRecordOf({
  required String courseId,
  required String lessonId,
  required int generation,
  required DateTime updatedAt,
  required String deviceId,
  int format = progressFileFormat,
  V1PracticeRecord? practice,
  V1LessonCheck? check,
  Map<int, TestSectionResult> parts = const {},
}) {
  // A row of another generation may be deleted work; the caller decides about
  // it (and about rows without one) before it builds a record.
  for (final (id, rowGeneration) in [
    if (practice != null) (practice.lessonId, practice.generation),
    if (check != null) (check.lessonId, check.generation),
    for (final p in parts.values) (lessonId, p.generation),
  ]) {
    if (id != lessonId ||
        (rowGeneration != null && rowGeneration != generation)) {
      throw ArgumentError('row $id/$rowGeneration in $lessonId/$generation');
    }
  }
  return ProgressRecord(
    format: format,
    courseId: courseId,
    lessonId: lessonId,
    generation: generation,
    deleted: false,
    updatedAt: updatedAt.millisecondsSinceEpoch,
    deviceId: deviceId,
    runsBase: practice?.runsBase ?? 0,
    runsByDevice: [
      for (final e in (practice?.runsByDevice ?? const <String, int>{}).entries)
        ProgressDeviceRuns(deviceId: e.key, runs: e.value),
    ],
    bestAccuracy: practice?.bestAccuracy,
    bestHeard: practice?.bestHeard,
    bestBpm: practice?.bestBpm,
    bests: [
      for (final b in practice?.bests ?? const <BestAttempt>[])
        ProgressAttempt(
          criteria: b.criteria,
          passed: b.passed,
          bpm: b.bpm,
          correct: b.correct,
          different: b.different,
          unheard: b.unheard,
          at: b.at.millisecondsSinceEpoch,
        ),
    ],
    lastRunAt: practice?.lastRunAt?.millisecondsSinceEpoch,
    passed: _pass(
      practice?.passedAt,
      practice?.passedBpm,
      practice?.passedCriteria,
    ),
    completed: _pass(
      practice?.completedAt,
      practice?.completedBpm,
      practice?.completedCriteria,
    ),
    check: check == null
        ? null
        : ProgressCheck(
            // The stored name, never the enum index.
            evidence: check.evidence.json,
            at: check.at.millisecondsSinceEpoch,
            criteria: check.criteria,
          ),
    parts: [
      for (final p in parts.values)
        ProgressTestSection(
          index: p.index,
          passed: p.passed,
          at: p.at.millisecondsSinceEpoch,
          criteria: p.criteria,
        ),
    ],
  );
}

ProgressPass? _pass(DateTime? at, int? bpm, int? criteria) => at == null
    ? null
    : ProgressPass(at: at.millisecondsSinceEpoch, bpm: bpm, criteria: criteria);

DateTime _time(int at) => DateTime.fromMillisecondsSinceEpoch(at, isUtc: true);

extension ProgressRecordRows on ProgressRecord {
  V1PracticeRecord get practice => V1PracticeRecord(
    lessonId: lessonId,
    runs: runsBase,
    runsByDevice: {for (final d in runsByDevice) d.deviceId: d.runs},
    bestAccuracy: bestAccuracy,
    bestHeard: bestHeard,
    bestBpm: bestBpm,
    bests: [
      for (final b in bests)
        BestAttempt(
          criteria: b.criteria,
          passed: b.passed,
          bpm: b.bpm,
          correct: b.correct,
          different: b.different,
          unheard: b.unheard,
          at: _time(b.at),
        ),
    ],
    lastRunAt: lastRunAt == null ? null : _time(lastRunAt!),
    passedAt: passed == null ? null : _time(passed!.at),
    passedBpm: passed?.bpm,
    passedCriteria: passed?.criteria,
    completedAt: completed == null ? null : _time(completed!.at),
    completedBpm: completed?.bpm,
    completedCriteria: completed?.criteria,
    generation: generation,
  );

  V1LessonCheck? get lessonCheck => check == null
      ? null
      : V1LessonCheck(
          lessonId: lessonId,
          evidence: V1CheckEvidence.parse(check!.evidence),
          at: _time(check!.at),
          criteria: check!.criteria,
          generation: generation,
        );

  Map<int, TestSectionResult> get sections => {
    for (final p in parts)
      p.index: TestSectionResult(
        index: p.index,
        passed: p.passed,
        at: _time(p.at),
        criteria: p.criteria,
        generation: generation,
      ),
  };
}
