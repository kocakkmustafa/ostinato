// O2-096: a run without a result says what is known, and no more: nothing
// arrived, the sound was cut, sound without a note, or too little heard.
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/practice/loop/heard_cause.dart';
import 'package:ostinato/app/practice/loop/listen_try_fix.dart';
import 'package:ostinato/app/practice/loop/practice_marks.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_result_screen.dart';
import 'package:ostinato/app/practice/loop/practice_session_controller.dart';
import 'package:ostinato/app/practice/loop/result_layer_copy.dart';

import 'practice_result_test.dart' show lesson, score;
import 'practice_session_test.dart' show Rig, chunk, performance, rate;
import 'support/practice_host.dart';

const _heard = PracticeMark.correct, _not = PracticeMark.couldNotHear;

PracticeRunSummary _run({
  int heard = 0,
  int notJudged = 0,
  HearingReason? reason = HearingReason.noAttack,
  double? loudestDb = -40,
  bool completed = true,
}) => PracticeRunSummary.of(
  score: score,
  outcomes: [
    for (var i = 0; i < 8 - notJudged; i++)
      NoteOutcome(
        eventIndex: i,
        bar: score.events[i].bar,
        pass: 0,
        mark: i < heard ? _heard : _not,
        reason: i < heard ? null : reason,
      ),
  ],
  notJudged: [for (var i = 8 - notJudged; i < 8; i++) i],
  bpm: 60,
  openBpm: 50,
  targetBpm: 60,
  completed: completed,
  loopUsed: false,
  waitUsed: false,
  loudestDb: loudestDb,
);

/// Opens the result, checks its sentence and taps its one next step.
Future<ResultAction?> _show(
  WidgetTester t,
  PracticeRunSummary s, {
  ListenTryFixResult? fix,
  bool stage = false,
}) async {
  t.view.physicalSize = const Size(420, 2600);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  ResultAction? action;
  await t.pumpWidget(
    practiceHost(
      Builder(
        builder: (context) => TextButton(
          onPressed: () async => action = await Navigator.of(context).push(
            MaterialPageRoute<ResultAction>(
              builder: (_) => PracticeResultScreen(
                lesson: lesson(),
                score: score,
                summary: s,
                fix: fix,
                stage: stage,
              ),
            ),
          ),
          child: const Text('open'),
        ),
      ),
    ),
  );
  await t.tap(find.text('open'));
  await t.pumpAndSettle();
  expect(find.textContaining('got stuck'), findsNothing);
  final cause = HeardCause.of(s);
  final shown = find.byKey(const Key('result-heard-cause'));
  if (cause == null) {
    expect(shown, findsNothing);
    return null;
  }
  expect(t.widget<Text>(shown).data, ResultLayerCopy.forCause(cause).$1);
  expect(find.byKey(const Key('listen-try-fix-card')), findsNothing);
  // "Try again" is offered once.
  expect(find.text('Try again'), findsOneWidget);
  final step = cause.step == NextStep.checkSetup
      ? 'Check the setup'
      : 'Try again';
  await t.tap(find.text(step));
  await t.pumpAndSettle();
  return action;
}

/// A dull knock of [length] samples, well inside what the app listens to.
Float64List _crack(int length) => Float64List.fromList([
  for (var i = 0; i < length; i++) .02 * math.sin(2 * math.pi * 200 * i / rate),
]);

Future<HeardCause?> _played(Float64List audio) async {
  final rig = Rig('E2 F2 G2 F2');
  await rig.play(audio);
  expect(rig.controller.phase, PracticePhase.finished);
  final s = rig.controller.summary!;
  await rig.close();
  return HeardCause.of(s);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(resetAudioCaptureCoordinatorForTest);

  group('what the summary knows', () {
    test('a run with a result has no cause', () {
      expect(HeardCause.of(_run(heard: 7)), isNull);
      expect(HeardCause.of(_run(heard: 7, loudestDb: null)), isNull);
    });

    test('digital silence, and only that, is "nothing arrived"', () {
      for (final (db, cause) in [
        (-160.0, HeardCause.silent),
        (-100.1, HeardCause.silent),
        // One 16-bit step in every sample, and a very quiet room.
        (-90.3, HeardCause.noNote),
        (-70.0, HeardCause.noNote),
      ]) {
        expect(HeardCause.of(_run(loudestDb: db)), cause, reason: '$db');
      }
    });

    test('missing sound is named when it is the main part', () {
      expect(HeardCause.of(_run(notJudged: 5)), HeardCause.cut);
      expect(HeardCause.of(_run(heard: 6, notJudged: 1)), HeardCause.cut);
      expect(
        HeardCause.of(_run(heard: 2, notJudged: 1)),
        HeardCause.tooFew,
        reason: 'five notes were not heard, one was missing',
      );
      expect(
        HeardCause.of(_run(notJudged: 2)),
        HeardCause.noNote,
        reason: 'six of eight simply had no note',
      );
    });

    test('"no note" only when no note was heard and none began', () {
      expect(HeardCause.of(_run()), HeardCause.noNote);
      expect(HeardCause.of(_run(heard: 1)), HeardCause.tooFew);
      for (final r in [
        HearingReason.tooQuiet,
        HearingReason.tooLoud,
        HearingReason.unclear,
        HearingReason.appPlayback,
        HearingReason.skipped,
        null,
      ]) {
        final cause = HeardCause.of(_run(reason: r));
        expect(cause, HeardCause.tooFew, reason: '$r');
      }
      expect(
        HeardCause.of(_run(loudestDb: null)),
        HeardCause.tooFew,
        reason: 'nobody measured whether sound arrived',
      );
    });
  });

  group('what the listening really delivers', () {
    test('zeros: nothing arrived', () async {
      expect(await _played(Float64List(11 * rate)), HeardCause.silent);
    });

    test('a crack before the line is no sound of the line', () async {
      // The microphone cracks when it opens, then nothing arrives while the
      // learner plays: not "sound reached the microphone", and not "no sound
      // at all" either.
      final audio = Float64List(11 * rate)..setAll(0, _crack(rate));
      expect(await _played(audio), HeardCause.tooFew);
    });

    test('a sound inside the line, after a silent count-in', () async {
      final audio = Float64List(11 * rate)
        ..setAll(7 * rate, performance(1, {}));
      expect(await _played(audio), HeardCause.noNote);
    });

    test('a crack as the microphone opens again after a pause', () async {
      final rig = Rig('E2 F2 G2 F2', sound: false);
      final c = rig.controller;
      final crack = _crack(chunk), nothing = Float64List(chunk);
      var at = 0;
      Future<void> listen(bool Function() done) async {
        for (var i = 0; i < 200 && !done(); i++) {
          rig.channel.pushChunk(
            i == 1 ? crack : nothing,
            sampleRate: rate,
            tNativeUs: at,
          );
          at += 100000;
          rig.localUs += 100000;
          await pumpEventQueue();
          c.tick();
          await pumpEventQueue();
        }
        expect(done(), isTrue, reason: '${c.phase} ${c.failure}');
      }

      await c.start();
      await listen(() => c.outcomes.isNotEmpty);
      await c.pauseForBackground();
      at = 0;
      await c.resumeAfterBackground();
      await listen(() => c.phase == PracticePhase.finished);
      expect(HeardCause.of(c.summary!), HeardCause.tooFew);
      await rig.close();
    });

    test('a room without playing: sound, no note', () async {
      expect(await _played(performance(11, {})), HeardCause.noNote);
    });

    test('one note of four: too little', () async {
      expect(await _played(performance(11, {5000000: 40})), HeardCause.tooFew);
    });

    test('all four played: a result, no cause', () async {
      final all = {5000000: 40, 6000000: 41, 7000000: 43, 8000000: 41};
      expect(await _played(performance(11, all)), isNull);
    });

    test('the clock jumps over the line: cut', () async {
      final rig = Rig('E2 F2 G2 F2', sound: false);
      final c = rig.controller;
      final room = performance(1, {}).sublist(0, chunk);
      await c.start();
      var at = 0;
      for (var i = 0; i < 200 && c.phase != PracticePhase.finished; i++) {
        rig.channel.pushChunk(room, sampleRate: rate, tNativeUs: at);
        rig.localUs = at + 100000;
        await pumpEventQueue();
        c.tick();
        await pumpEventQueue();
        at += at == 4000000 ? 3000000 : 100000;
      }
      expect(c.phase, PracticePhase.finished, reason: '${c.failure}');
      expect(c.summary!.notJudged, greaterThan(0));
      expect(HeardCause.of(c.summary!), HeardCause.cut);
      await rig.close();
    });
  });

  group('the result shows one sentence and its one next step', () {
    const unmeasured = FixUnmeasured(CouldNotMeasure.weakSignal);
    for (final (name, s, action) in [
      ('nothing arrived', _run(loudestDb: -160), isA<ResultActionCheckSetup>()),
      ('cut', _run(notJudged: 5), isA<ResultActionRetry>()),
      ('no note', _run(), isA<ResultActionRetry>()),
      ('too little', _run(heard: 3), isA<ResultActionCheckSetup>()),
      ('stopped early', _run(completed: false), isA<ResultActionRetry>()),
    ]) {
      for (final stage in [false, true]) {
        testWidgets('$name, stage: $stage', (t) async {
          expect(await _show(t, s, fix: unmeasured, stage: stage), action);
        });
      }
    }

    testWidgets('a judged run keeps its card', (t) async {
      await _show(t, _run(heard: 7), fix: unmeasured);
      expect(find.byKey(const Key('listen-try-fix-card')), findsOneWidget);
    });
  });
}
