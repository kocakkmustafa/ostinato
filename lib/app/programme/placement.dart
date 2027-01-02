/// A short placement: the level tests in order until one is not passed.
/// Pure: it suggests where to start and opens no lesson.
library;

import 'level_view.dart';

enum PlacementOutcome {
  passed,
  notPassed,

  /// The take could not be judged. Never counted as a miss.
  notJudged,
}

sealed class PlacementStep {
  const PlacementStep(this.level);
  final int level;
}

/// Take the test of [level] next.
final class PlacementTest extends PlacementStep {
  const PlacementTest(super.level);
}

/// Start at [level].
final class PlacementStart extends PlacementStep {
  const PlacementStart(
    super.level, {
    this.unsure = false,
    this.allPassed = false,
  });

  /// The last test could not be judged: it may be taken again.
  final bool unsure;

  /// Every test was passed; [level] is the highest one.
  final bool allPassed;
}

/// [levels] are the levels that have a test; [outcomes] what is known so far.
PlacementStep placementStep(
  Iterable<int> levels,
  Map<int, PlacementOutcome> outcomes,
) {
  final sorted = levels.toSet().toList()..sort();
  if (sorted.isEmpty) {
    throw ArgumentError.value(levels, 'levels', 'no level test');
  }
  for (final level in sorted) {
    switch (outcomes[level]) {
      case null:
        return PlacementTest(level);
      case PlacementOutcome.notPassed:
        return PlacementStart(level);
      case PlacementOutcome.notJudged:
        return PlacementStart(level, unsure: true);
      case PlacementOutcome.passed:
        break;
    }
  }
  return PlacementStart(sorted.last, allPassed: true);
}

/// The tests already proven, so that placement does not ask for them again.
Map<int, PlacementOutcome> provenOutcomes(LevelView view) => {
  for (final l in view.levels)
    if (l.evidence.proves) l.level: PlacementOutcome.passed,
};
