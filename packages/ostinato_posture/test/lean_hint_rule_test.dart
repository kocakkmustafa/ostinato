// O2-077: one hint, and silence whenever the picture is in doubt.
//
// Every number here is synthetic. The tests prove what the rule does with
// given measurements; they say nothing about how often it is right on real
// people (that needs labelled cuts and an expert's reference).
import 'package:ostinato_posture/ostinato_posture.dart';
import 'package:test/test.dart';

/// Drives the rule at 10 frames a second.
final class _Run {
  final rule = LeanHintRule();
  int tUs = 0;

  LeanPhase frame(
    double? tilt, {
    double visibility = 0.95,
    double hipX = 0.9,
    double hipY = 0.7,
    double length = 0.4,
    int stepUs = 100000,
  }) {
    tUs += stepUs;
    return rule.add(
      PoseFrame(
        tUs: tUs,
        trunkTiltDeg: tilt,
        torso: TorsoView(
          minVisibility: visibility,
          hipX: hipX,
          hipY: hipY,
          length: length,
        ),
      ),
    );
  }

  List<LeanPhase> hold(
    double? tilt,
    double seconds, {
    double visibility = 0.95,
    double hipX = 0.9,
    double hipY = 0.7,
    double length = 0.4,
  }) => [
    for (var i = 0; i < (seconds * 10).round(); i++)
      frame(
        tilt,
        visibility: visibility,
        hipX: hipX,
        hipY: hipY,
        length: length,
      ),
  ];

  /// Takes [tilt] as the reference.
  void sit([double tilt = 2]) {
    hold(tilt, 3.1);
    expect(rule.referenceDeg, tilt);
  }
}

int _hintStarts(List<LeanPhase> phases) {
  var starts = 0;
  for (var i = 0; i < phases.length; i++) {
    if (phases[i] == LeanPhase.hint &&
        (i == 0 || phases[i - 1] != LeanPhase.hint)) {
      starts++;
    }
  }
  return starts;
}

void main() {
  test('the trial values are the roadmap\'s', () {
    expect(LeanHintLimits.minVisibility, 0.8);
    expect(LeanHintLimits.hintDeg, 10);
    expect(LeanHintLimits.hintAfterUs, 2000000);
    expect(LeanHintLimits.rearmDeg, 6);
  });

  group('the reference', () {
    test('is the first steady position; silent while it is taken', () {
      final run = _Run();
      final phases = run.hold(4, 3);
      expect(phases.toSet(), {LeanPhase.takingReference});
      expect(run.rule.referenceDeg, isNull);
      expect(run.frame(4), LeanPhase.watching);
      expect(run.rule.referenceDeg, 4);
    });

    test('waits until the learner has settled', () {
      final run = _Run();
      final moving = [
        for (var i = 0; i < 60; i++) run.frame(i.isEven ? 0 : 12),
      ];
      expect(moving.toSet(), {LeanPhase.takingReference});
      run.hold(3, 3.1);
      expect(run.rule.referenceDeg, 3);
    });

    test('a hidden frame starts it over', () {
      final run = _Run()..hold(4, 2.5);
      expect(run.frame(null), LeanPhase.hidden);
      expect(run.hold(4, 2.5).toSet(), {LeanPhase.takingReference});
    });

    test('a move while it is taken starts it over', () {
      final run = _Run()..hold(4, 2.5);
      expect(run.hold(4, 2.5, hipX: 1.2).toSet(), {LeanPhase.takingReference});
    });

    test('a few frames over a long time are not enough', () {
      final run = _Run();
      for (var i = 0; i < 5; i++) {
        expect(run.frame(4, stepUs: 900000), LeanPhase.takingReference);
      }
      expect(run.rule.referenceDeg, isNull);
    });
  });

  group('the hint', () {
    for (final side in [1.0, -1.0]) {
      test('10° from the reference for 2 s, to side $side', () {
        final run = _Run()..sit(2 * side);
        expect(run.hold(12 * side, 2).toSet(), {LeanPhase.watching});
        expect(run.frame(12 * side), LeanPhase.hint);
      });
    }

    test('9.9° never gives it', () {
      final run = _Run()..sit(2);
      expect(run.hold(11.9, 20).toSet(), {LeanPhase.watching});
    });

    test('one frame back inside starts the 2 s over', () {
      final run = _Run()..sit(2);
      run.hold(20, 1.9);
      expect(run.frame(11), LeanPhase.watching);
      expect(run.hold(20, 2).toSet(), {LeanPhase.watching});
      expect(run.frame(20), LeanPhase.hint);
    });

    test('compares with the own position, not with upright', () {
      // 15° is past the teachers' cue threshold, but it is how they sit.
      final run = _Run()..sit(15);
      expect(run.hold(17, 10).toSet(), {LeanPhase.watching});
    });

    test('sitting up straighter than at the start is never corrected', () {
      final run = _Run()..sit(14);
      expect(run.hold(0, 10).toSet(), {LeanPhase.watching});
      expect(run.hold(-3, 10).toSet(), {LeanPhase.watching});
    });

    test('is given once while the lean lasts', () {
      final run = _Run()..sit(2);
      final phases = run.hold(20, 40);
      expect(_hintStarts(phases), 1);
      expect(phases.last, LeanPhase.hint);
    });

    test('is not repeated before the learner was back under 6°', () {
      final run = _Run()..sit(2);
      run.hold(20, 3);
      // 7° away: the hint stays; then upright beyond the reference clears it.
      expect(run.frame(9), LeanPhase.hint);
      expect(run.frame(-1.9), LeanPhase.quietAfterHint);
      expect(_hintStarts(run.hold(20, 5)), 1, reason: 'was under 6°');
    });

    test('upright but still 6° or more away does not allow a second one', () {
      final run = _Run()..sit(12);
      run.hold(24, 3);
      expect(run.frame(2), LeanPhase.quietAfterHint);
      expect(run.hold(24, 10).toSet(), {LeanPhase.quietAfterHint});
      run.frame(13);
      expect(_hintStarts(run.hold(24, 3)), 1);
    });
  });

  group('silence in doubt', () {
    test('no measurement: hidden, and the hint goes at once', () {
      final run = _Run()..sit(2);
      run.hold(20, 3);
      expect(run.frame(null), LeanPhase.hidden);
      expect(run.hold(20, 10).toSet(), {
        LeanPhase.quietAfterHint,
      }, reason: 'coming back leaning is not a second hint');
    });

    test('one torso point under 0.8 is hidden, whatever the angle', () {
      final run = _Run()..sit(2);
      expect(run.hold(30, 10, visibility: 0.79).toSet(), {LeanPhase.hidden});
      expect(run.frame(2, visibility: 0.8), LeanPhase.watching);
    });

    test('a hidden frame breaks the 2 s', () {
      final run = _Run()..sit(2);
      for (var i = 0; i < 8; i++) {
        expect(run.hold(20, 1.8).toSet(), {LeanPhase.watching});
        expect(run.frame(null), LeanPhase.hidden);
      }
    });

    test('a gap in the frames, or a clock that goes back, breaks it too', () {
      final run = _Run()..sit(2);
      run.hold(20, 1.9);
      expect(run.frame(20, stepUs: 600000), LeanPhase.watching);
      run.hold(20, 1.5);
      expect(run.frame(20, stepUs: -200000), LeanPhase.watching);
      expect(run.hold(20, 1.9).toSet(), {LeanPhase.watching});
    });

    test('values that are not numbers, or no torso, are hidden', () {
      final run = _Run()..sit(2);
      expect(run.frame(double.nan), LeanPhase.hidden);
      expect(run.frame(20, visibility: double.nan), LeanPhase.hidden);
      expect(run.frame(20, length: 0), LeanPhase.hidden);
      expect(
        run.rule.add(PoseFrame(tUs: run.tUs + 1, trunkTiltDeg: 20)),
        LeanPhase.hidden,
      );
    });

    test('the phone moved: no hint, then a new reference', () {
      final run = _Run()..sit(2);
      // The whole picture turned and shifted; the learner did not lean.
      final phases = run.hold(20, 10, hipX: 1.0);
      expect(phases, isNot(contains(LeanPhase.hint)));
      expect(phases, contains(LeanPhase.takingReference));
      expect(run.rule.referenceDeg, 20);
    });

    test('someone much bigger or smaller: no hint, a new reference', () {
      for (final length in [0.55, 0.3]) {
        final run = _Run()..sit(2);
        final phases = run.hold(20, 10, length: length);
        expect(phases, isNot(contains(LeanPhase.hint)), reason: '$length');
        expect(run.rule.referenceDeg, 20);
      }
    });

    test('a short shake is silent and keeps the reference', () {
      final run = _Run()..sit(2);
      run.hold(20, 3);
      expect(run.hold(20, 0.4, hipY: 0.9).toSet(), {LeanPhase.quietAfterHint});
      expect(run.frame(2), LeanPhase.quietAfterHint);
      expect(run.rule.referenceDeg, 2);
    });

    test('restart: silent, a new reference, and the hint was still given', () {
      final run = _Run()..sit(2);
      run.hold(20, 3);
      run.rule.restart();
      expect(run.rule.referenceDeg, isNull);
      expect(run.frame(3), LeanPhase.takingReference);
      expect(run.hold(3, 3).last, LeanPhase.quietAfterHint);
    });
  });
}
