// O2-070: the correction card follows the final measure, and a run that was
// hardly heard gives no verdict anywhere: not on the result, not as a best
// accuracy, not to the fading guides.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/ostinato_release_policy.dart';
import 'package:ostinato/app/practice/loop/ghost_screen.dart';
import 'package:ostinato/app/practice/loop/listen_try_fix.dart';
import 'package:ostinato/app/practice/loop/practice_loop_screen.dart';
import 'package:ostinato/app/practice/loop/practice_marks.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/practice_record_parts.dart';
import 'package:ostinato/app/practice/loop/practice_result_screen.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';
import 'package:ostinato/app/practice/loop/practice_session_controller.dart';
import 'package:ostinato/app/practice/loop/shown_best.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';

import '../tool/ost009/listening_evidence.dart';
import 'practice_result_test.dart' show lesson, score, summary;
import 'support/practice_host.dart';
import 'support/ux_05f_rig.dart';

const _c = PracticeMark.correct, _d = PracticeMark.differentNote;
const _u = PracticeMark.couldNotHear;
final _day = DateTime.utc(2026, 12, 23);

/// 6 of 8 heard: 75 %, under the bar of 80 %.
const _low = [_c, _c, _c, _d, _c, _c, _u, _u];

/// 7 of 8 heard.
const _enough = [_c, _c, _c, _d, _c, _c, _c, _u];

Future<void> _show(WidgetTester t, PracticeRunSummary s) async {
  t.view.physicalSize = const Size(420, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(
    practiceHost(
      PracticeResultScreen(lesson: lesson(), score: score, summary: s),
    ),
  );
  await t.pumpAndSettle();
}

String? _accuracy(WidgetTester t) =>
    t.widget<Text>(find.byKey(const Key('result-accuracy'))).data;

/// The value read next to [name] on the result.
String? _line(WidgetTester t, String name) => t
    .widgetList<Text>(
      find.descendant(
        of: find
            .ancestor(of: find.text(name), matching: find.byType(Row))
            .first,
        matching: find.byType(Text),
      ),
    )
    .last
    .data;

double? _shownAccuracy({required int unheard}) {
  final best = ShownBest.of(
    V1PracticeRecord(
      lessonId: 'x',
      runs: 1,
      bests: [
        BestAttempt(
          criteria: 1,
          passed: false,
          bpm: 60,
          correct: 8,
          different: 0,
          unheard: unheard,
          at: _day,
        ),
      ],
    ),
  );
  return (best as ShownAttempt).accuracy;
}

void main() {
  test('the card is open exactly when the measure of this release says so', () {
    expect(
      ostinatoListenTryFixRepeatOpen,
      correctionCardDecision(releaseListeningEvidence) ==
          CorrectionCardDecision.open,
    );
  });

  test('withheld under the heard bar, not at it', () {
    final line = PracticeScore.parse('E2 F2 G2 F2 E2 | E2 F2 G2 F2 E2');
    final at = PracticeRunSummary.of(
      score: line,
      outcomes: [
        for (var i = 0; i < 10; i++)
          NoteOutcome(
            eventIndex: i,
            bar: line.events[i].bar,
            pass: 0,
            mark: i < 8 ? _c : _u,
          ),
      ],
      bpm: 60,
      openBpm: 50,
      targetBpm: 60,
      completed: true,
      loopUsed: false,
      waitUsed: false,
    );
    expect(at.verdictWithheld, isFalse, reason: 'exactly 80 %');
    expect(summary(_low).verdictWithheld, isTrue);
    expect(summary(_enough).verdictWithheld, isFalse);
  });

  testWidgets('little heard: no accuracy, and nothing is "not met"', (t) async {
    await _show(
      t,
      summary(
        _low,
        criteria: const PassCriteria(minAccuracy: .9, minCorrect: 7),
      ),
    );
    expect(_accuracy(t), 'Not measured');
    // Accuracy, "at least 7 correct" and the target tempo.
    expect(find.byIcon(Icons.help_outline), findsNWidgets(3));
    // Only the heard share is not met.
    expect(find.byIcon(Icons.radio_button_unchecked), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^not met')), findsOneWidget);
    expect(_line(t, 'Timing'), 'Not measured');
    expect(find.textContaining('was expected'), findsNothing);
  });

  testWidgets('enough heard: the accuracy and its check as before', (t) async {
    await _show(
      t,
      summary(_enough, criteria: const PassCriteria(minAccuracy: .9)),
    );
    expect(_accuracy(t), '86%');
    expect(find.byIcon(Icons.help_outline), findsNothing);
    // The accuracy and the target tempo.
    expect(find.byIcon(Icons.radio_button_unchecked), findsNWidgets(2));
    expect(find.textContaining('was expected'), findsOneWidget);
  });

  testWidgets('the card names no difference after a run hardly heard', (
    t,
  ) async {
    // 6 of 8: over the card's own bar of 70 %, under the bar of the result.
    const between = [_c, _c, _c, _d, _d, _d, _u, _u];
    final rig = Rig05f();
    await t.pumpWidget(
      practiceHost(
        PracticeLoopScreen(
          lesson: lesson(),
          progress: Mem05f(),
          controllerFactory: rig.factory,
          setupStore: MemorySetupProfileStore(),
          listenTryFixRepeat: true,
        ),
      ),
    );
    await t.pump();
    final s = summary(between);
    expect(
      ListenTryFix.of(s, lesson: lesson(), freeTempo: false),
      isNot(isA<FixUnmeasured>()),
      reason: 'the card alone would name one',
    );
    final c = rig.controller!
      ..summary = s
      ..phase = PracticePhase.finished;
    c.metronomeSound = c.metronomeSound; // tells the screen
    await t.pumpAndSettle();
    final result = t.widget<PracticeResultScreen>(
      find.byType(PracticeResultScreen),
    );
    expect(result.fix, isA<FixUnmeasured>());
    await dispose05f(t, rig);
  });

  test('little heard sets no best accuracy; the heard share still counts', () {
    final r = const V1PracticeRecord(
      lessonId: 'x',
    ).withRun(summary([_c, _u, _u, _u, _u, _u, _u, _u]), _day);
    expect((r.runs, r.bestAccuracy, r.bestHeard), (1, null, 1 / 8));
    expect(
      r.withRun(summary(_enough), _day).bestAccuracy,
      closeTo(6 / 7, 1e-9),
    );
  });

  test('a stored attempt that was hardly heard shows no accuracy', () {
    expect(_shownAccuracy(unheard: 2), 1, reason: '80 % heard');
    expect(_shownAccuracy(unheard: 3), isNull);
  });

  test('a run that was hardly heard never hides a measured one', () {
    const empty = V1PracticeRecord(lessonId: 'x');
    final measured = summary([_c, _c, _c, _c, _d, _d, _d, _d]);
    final r = empty.withRun(summary(_low), _day).withRun(measured, _day);
    // 5 of 8 correct against 4 of 8, and still the heard run stands.
    expect(r.bests.single.correct, 4);
    expect(empty.withRun(summary(_low), _day).bests, isEmpty);
    expect(r.withRun(summary(_low), _day).bests.single.correct, 4);
  });

  test('a heard share under the bar never rounds up to the bar', () {
    expect(ShownBest.heardPercent(39 / 49), 79, reason: '79.6 %');
    expect(ShownBest.heardPercent(29 / 50), 58, reason: 'not 57.99');
    expect(ShownBest.heardPercent(.8), 80);
    expect(ShownBest.heardPercent(.996), 100);
  });

  test('an old accuracy without one well heard run is not shown', () {
    ShownHighs highs(double heard) =>
        ShownBest.of(
              V1PracticeRecord(
                lessonId: 'x',
                runs: 1,
                bestAccuracy: 1,
                bestHeard: heard,
              ),
            )
            as ShownHighs;
    expect(highs(.125).accuracy, isNull);
    expect(highs(.8).accuracy, 1);
  });

  test('the fading guides conclude nothing between the two heard bars', () {
    final s = summary([_c, _c, _c, _c, _c, _c, _u, _u]);
    final read = ListenTryFix.of(s, lesson: lesson(), freeTempo: false);
    expect(read, isA<FixClear>(), reason: 'its own bar is 70 %');
    expect(GhostScreenPolicy.classifyRun(s, read), GhostAttempt.unmeasured);
  });
}
