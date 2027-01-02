/// The learner's level after the stage tests. Pure: read from the course
/// state only; nothing is stored and no gate changes.
library;

import '../practice/loop/practice_progress_store.dart';
import '../practice/loop/v1_course_catalog.dart';

/// On what a level test rests, weakest first (the order is used).
enum LevelEvidence {
  none,

  /// The learner's own report: never counted as a level reached.
  selfReported,

  /// Every required part was answered on screen.
  answered,

  /// At least one required part was measured.
  measured;

  bool get proves => this == answered || this == measured;
}

final class StageTestResult {
  const StageTestResult({
    required this.testId,
    required this.level,
    required this.track,
    required this.evidence,
  });

  final String testId;
  final int level;

  /// `a` / `b` where a level has two tracks, else null.
  final String? track;
  final LevelEvidence evidence;
}

final class LevelStanding {
  const LevelStanding(this.level, this.tests, this.evidence);

  final int level;
  final List<StageTestResult> tests;

  /// The strongest of the level's tests: tracks are alternatives.
  final LevelEvidence evidence;
}

final class LevelView {
  const LevelView(this.levels);

  /// Levels that have a test, lowest first.
  final List<LevelStanding> levels;

  /// The highest level whose test, and every lower one, is proven; 0 if none.
  int get reached {
    var result = 0;
    for (final l in levels) {
      if (!l.evidence.proves) break;
      result = l.level;
    }
    return result;
  }
}

LevelView levelView(V1CourseState state) {
  final byLevel = <int, List<StageTestResult>>{};
  for (final unit in state.catalog.units) {
    if (!unit.isTest) continue;
    final test = unit.gate;
    byLevel
        .putIfAbsent(unit.level, () => [])
        .add(
          StageTestResult(
            testId: test.id,
            level: unit.level,
            track: unit.track,
            evidence: _evidence(state, test),
          ),
        );
  }
  return LevelView([
    for (final level in byLevel.keys.toList()..sort())
      LevelStanding(
        level,
        List.unmodifiable(byLevel[level]!),
        byLevel[level]!
            .map((t) => t.evidence)
            .reduce((a, b) => a.index >= b.index ? a : b),
      ),
  ]);
}

LevelEvidence _evidence(V1CourseState state, V1CourseLesson test) {
  if (state.gateClear(test) == V1GateClear.measured) {
    return LevelEvidence.measured;
  }
  return switch (state.checks[test.id]?.evidence) {
    V1CheckEvidence.testPass => LevelEvidence.answered,
    // A drill alone never was the whole test: an older app stored it for one,
    // and the gates take it as the learner's own word.
    V1CheckEvidence.drillPass ||
    V1CheckEvidence.selfReport => LevelEvidence.selfReported,
    _ => LevelEvidence.none,
  };
}
