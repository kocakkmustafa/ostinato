// O2-070: the correction card follows the final measure, and a run that was
// hardly heard gives no verdict anywhere: not on the result, not as a best
// accuracy, not to the fading guides.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/ostinato_release_policy.dart';
import 'package:ostinato/app/practice/loop/ghost_screen.dart';
import 'package:ostinato/app/practice/loop/listen_try_fix.dart';
import 'package:ostinato/app/practice/loop/practice_marks.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/practice_record_parts.dart';
import 'package:ostinato/app/practice/loop/practice_result_screen.dart';
import 'package:ostinato/app/practice/loop/shown_best.dart';

import '../tool/ost009/listening_evidence.dart';
import 'practice_result_test.dart' show lesson, score, summary;
import 'support/practice_host.dart';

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
    // Accuracy and "at least 7 correct".
    expect(find.byIcon(Icons.help_outline), findsNWidgets(2));
    // Only the heard share is not met.
    expect(find.byIcon(Icons.radio_button_unchecked), findsOneWidget);
    expect(find.byKey(const Key('result-heard')), findsOneWidget);
  });

  testWidgets('enough heard: the accuracy and its check as before', (t) async {
    await _show(
      t,
      summary(_enough, criteria: const PassCriteria(minAccuracy: .9)),
    );
    expect(_accuracy(t), '86%');
    expect(find.byIcon(Icons.help_outline), findsNothing);
    expect(find.byIcon(Icons.radio_button_unchecked), findsOneWidget);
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

  test('the fading guides conclude nothing between the two heard bars', () {
    final s = summary([_c, _c, _c, _c, _c, _c, _u, _u]);
    final read = ListenTryFix.of(s, lesson: lesson(), freeTempo: false);
    expect(read, isA<FixClear>(), reason: 'its own bar is 70 %');
    expect(GhostScreenPolicy.classifyRun(s, read), GhostAttempt.unmeasured);
  });
}
