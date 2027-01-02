import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/programme/level_view.dart';
import 'package:ostinato/app/programme/placement.dart';

void main() {
  const levels = [4, 1, 3, 2];
  const p = PlacementOutcome.passed;

  test('asks for the tests in level order', () {
    expect(placementStep(levels, {}).level, 1);
    final next = placementStep(levels, {1: p});
    expect(next, isA<PlacementTest>());
    expect(next.level, 2);
  });

  test('starts at the first level not passed', () {
    final step =
        placementStep(levels, {1: p, 2: PlacementOutcome.notPassed, 3: p})
            as PlacementStart;
    expect((step.level, step.unsure, step.allPassed), (2, false, false));
  });

  test('a take that could not be judged is not a miss', () {
    final step =
        placementStep(levels, {1: PlacementOutcome.notJudged})
            as PlacementStart;
    expect((step.level, step.unsure), (1, true));
  });

  test('all passed, and no test at all', () {
    final step =
        placementStep(levels, {1: p, 2: p, 3: p, 4: p}) as PlacementStart;
    expect((step.level, step.allPassed), (4, true));
    expect(() => placementStep(const [], {}), throwsArgumentError);
  });

  test('only proven tests are carried into placement', () {
    const view = LevelView([
      LevelStanding(1, [], LevelEvidence.measured),
      LevelStanding(2, [], LevelEvidence.selfReported),
      LevelStanding(3, [], LevelEvidence.answered),
    ]);
    expect(provenOutcomes(view), {1: p, 3: p});
  });
}
