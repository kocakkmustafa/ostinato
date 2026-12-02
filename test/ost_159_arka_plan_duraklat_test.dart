// OST-159 (karar H-15): a run in progress that goes to the background PAUSES.
// The microphone does not listen in the background, the time spent away never
// reaches a mark ("couldn't hear" is never written) or the listening time, the
// learner then continues from the start of the interrupted bar (the judgements
// of that bar are dropped, so every note counts exactly once) or starts over
// (all counters reset).
//
// Controller + transport level (no screen): real AudioInputController over a
// fake capture channel, a stub analyzer that calls every heard note "correct",
// silent grid (no metronome anchor), manual clock.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/audio/audio_capture_channel.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/practice/loop/practice_judge.dart';
import 'package:ostinato/app/practice/loop/practice_marks.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';
import 'package:ostinato/app/practice/loop/practice_session_controller.dart';
import 'package:ostinato/app/practice/loop/practice_transport.dart';
import 'package:ostinato/app/practice/own_recording/own_recording.dart';
import 'package:permission_handler/permission_handler.dart';

const _rate = 48000;
const _chunk = 4800; // 100 ms
const _twoBars = 'E2 F2 G2 F2 | E2 F2 G2 F2';

/// One practice run on a fake capture channel, advanced by hand.
final class _Run {
  _Run({
    OwnRecorder? recorder,
    bool wait = false,
    ({int first, int last})? loop,
    NoteAnalyzer? analyzer,
  }) {
    channel = FakeAudioCaptureChannel();
    audio = AudioInputController(
      channel: channel,
      requestMicrophonePermission: () async => PermissionStatus.granted,
      pcmDeliveryTimeout: const Duration(minutes: 5),
    );
    controller = PracticeSessionController(
      score: PracticeScore.parse(_twoBars),
      tempo: PracticeTempo(openBpm: 60, targetBpm: 60),
      audio: audio,
      analyzer:
          analyzer ?? (r) async => const NoteJudgement(PracticeMark.correct),
      localClockUs: () => localUs,
      ownRecorder: recorder,
    )..metronomeSound = false;
    if (wait) controller.waitMode = true;
    if (loop != null) controller.loopBars = loop;
  }

  late final FakeAudioCaptureChannel channel;
  late final AudioInputController audio;
  late final PracticeSessionController controller;
  final Float64List _silence = Float64List(_chunk);
  int captureUs = 0;
  int localUs = 0;

  PracticeSessionController get c => controller;

  Future<void> step() async {
    channel.pushChunk(_silence, sampleRate: _rate, tNativeUs: captureUs);
    captureUs += 100000;
    localUs += 100000;
    await pumpEventQueue();
    controller.tick();
    await pumpEventQueue();
  }

  Future<void> until(bool Function() done, {int limit = 800}) async {
    for (var i = 0; i < limit && !done(); i++) {
      await step();
    }
    expect(
      done(),
      isTrue,
      reason: 'phase ${controller.phase}, failure ${controller.failure}',
    );
  }

  /// The learner is away for [away]: nothing reaches the app, the local clock
  /// moves on, and the next capture starts from its own zero.
  void away(Duration away) {
    captureUs = 0;
    localUs += away.inMicroseconds;
  }

  Future<void> close() async {
    controller.dispose();
    await audio.dispose();
  }
}

/// Every (pass, note) pair must appear once.
void expectEachNoteOnce(PracticeSessionController c) {
  final pairs = c.outcomes.map((o) => (o.pass, o.eventIndex)).toList();
  expect(pairs.toSet().length, pairs.length, reason: 'double count: $pairs');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(resetAudioCaptureCoordinatorForTest);

  group('transport resumes inside the score', () {
    test('resumeAtBeat starts the line at that bar, not at beat 0', () {
      final s = PracticeScore.parse(_twoBars);
      final t = PracticeTransport(score: s, countInBeats: 4, resumeAtBeat: 4);
      expect(t.advance(4.0).reached.map((r) => r.event.index), [4]);
      expect(t.advance(7.5).reached.map((r) => r.event.index), [5, 6, 7]);
      expect(t.advance(8.0).finished, isTrue);
    });

    test('a loop keeps its pass count and wraps back to the loop start', () {
      final s = PracticeScore.parse(_twoBars);
      final t = PracticeTransport(
        score: s,
        countInBeats: 4,
        loop: (start: 4.0, end: 8.0),
        resumeAtBeat: 6.0,
        startPass: 2,
      );
      expect(t.advance(4.0).reached.map((r) => (r.pass, r.event.index)), [
        (2, 6),
      ]);
      expect(t.advance(6.0).reached.map((r) => (r.pass, r.event.index)), [
        (2, 7),
        (3, 4),
      ]);
    });
  });

  group('controller', () {
    late Directory tmp;
    setUp(() => tmp = Directory.systemTemp.createTempSync('ost159'));
    tearDown(() {
      if (tmp.existsSync()) tmp.deleteSync(recursive: true);
    });

    test('pause: capture closed, take dropped, no mark while away', () async {
      final recorder = OwnRecorder(temporaryRoot: () async => tmp)
        ..enabled = true;
      final run = _Run(recorder: recorder);
      final c = run.c;
      await c.start();
      await run.until(() => c.outcomes.length >= 2);
      expect(recorder.hasPendingAudio, isTrue);
      final before = c.outcomes.length;

      await c.pauseForBackground();

      expect(c.phase, PracticePhase.paused);
      expect(c.running, isFalse, reason: 'a paused run does not listen');
      expect(run.channel.isRunning, isFalse, reason: 'microphone is closed');
      expect(run.channel.metronome, isNull);
      expect(recorder.hasPendingAudio, isFalse, reason: 'take is dropped');
      // Time passes while the app is away; a tick or a late analysis never
      // writes a mark ("couldn't hear" is not written for the time away).
      run.away(const Duration(minutes: 10));
      c.tick();
      c.tick();
      await pumpEventQueue();
      expect(c.phase, PracticePhase.paused);
      expect(c.outcomes.length, before);
      expect(
        c.outcomes.where((o) => o.mark == PracticeMark.couldNotHear),
        isEmpty,
      );
      recorder.dispose();
      await run.close();
    });

    test('resume replays the interrupted bar once: no double count', () async {
      final run = _Run();
      final c = run.c;
      await c.start();
      // Bar 1's first note is judged; the next ones are still pending.
      await run.until(() => c.outcomes.any((o) => o.eventIndex == 4));
      expect(c.outcomes.where((o) => o.bar == 0), hasLength(4));

      await c.pauseForBackground();
      run.away(const Duration(minutes: 10));
      await c.resumeAfterBackground();

      expect(c.phase, PracticePhase.starting);
      expect(
        c.outcomes.every((o) => o.bar == 0),
        isTrue,
        reason: 'the judgements of the interrupted bar are dropped',
      );
      expect(c.outcomes, hasLength(4));
      expect(c.marks.keys.toSet(), {0, 1, 2, 3});

      await run.until(() => c.phase == PracticePhase.finished);
      final notes = c.outcomes.map((o) => o.eventIndex).toList()..sort();
      expect(notes, [0, 1, 2, 3, 4, 5, 6, 7]);
      expectEachNoteOnce(c);
      final s = c.summary!;
      expect((s.correct, s.unheard), (8, 0));
      await run.close();
    });

    test(
      'the bar restarts from its first note after a short count-in',
      () async {
        final run = _Run();
        final c = run.c;
        await c.start();
        await run.until(() => c.outcomes.any((o) => o.eventIndex == 5));
        await c.pauseForBackground();
        expect(c.phase, PracticePhase.paused);
        run.away(const Duration(seconds: 30));
        await c.resumeAfterBackground();
        // Bar 0 is kept; bar 1 (two notes already judged or pending) is gone.
        expect(c.outcomes, hasLength(4));

        // A short count-in first, then the first note judged after the
        // return is the bar's first note.
        expect(c.phase, PracticePhase.starting);
        await run.until(() => c.outcomes.length > 4);
        expect(c.outcomes[4].eventIndex, 4);
        expect(c.outcomes[4].bar, 1);
        await c.stop();
        await run.close();
      },
    );

    test('time spent in the background is 0 in the result', () async {
      final run = _Run();
      final c = run.c;
      await c.start();
      await run.until(() => c.outcomes.any((o) => o.eventIndex == 4));
      await c.pauseForBackground();
      run.away(const Duration(minutes: 30));
      await c.resumeAfterBackground();
      await run.until(() => c.phase == PracticePhase.finished);

      // Real listening is about 9 s before and 8–9 s after the return.
      expect(c.activeDuration, lessThan(const Duration(minutes: 1)));
      // About 9 s listened before the pause plus about 9 s after the return:
      // the time before the pause must be in the sum (the after part alone
      // is under 15 s).
      expect(c.activeDuration, greaterThan(const Duration(seconds: 15)));
      expect(c.summary!.unheard, 0);
      await run.close();
    });

    test(
      'start over: every counter is reset, time away is not counted',
      () async {
        final fresh = _Run();
        await fresh.c.start();
        await fresh.until(() => fresh.c.phase == PracticePhase.finished);
        final freshActive = fresh.c.activeDuration;
        await fresh.close();

        final run = _Run();
        final c = run.c;
        await c.start();
        await run.until(() => c.outcomes.any((o) => o.eventIndex == 5));
        await c.pauseForBackground();
        run.away(const Duration(minutes: 20));
        await c.restartAfterBackground();

        expect(c.outcomes, isEmpty);
        expect(c.marks, isEmpty);
        expect(c.summary, isNull);
        expect(c.failure, isNull);
        expect(c.hearing.consecutiveUnheard, 0);
        await run.until(() => c.phase == PracticePhase.finished);
        expectEachNoteOnce(c);
        expect(c.outcomes, hasLength(8));
        expect(
          (c.activeDuration - freshActive).inMilliseconds.abs(),
          lessThan(1000),
          reason: 'only the new run is counted, like a fresh run',
        );
        await run.close();
      },
    );

    test('a pause before the grid exists resumes from the first bar', () async {
      final run = _Run();
      final c = run.c;
      await c.start();
      expect(c.phase, PracticePhase.starting);
      await c.pauseForBackground();
      expect(c.phase, PracticePhase.paused);
      expect(run.channel.isRunning, isFalse);
      run.away(const Duration(minutes: 5));
      await c.resumeAfterBackground();
      await run.until(() => c.phase == PracticePhase.finished);
      expectEachNoteOnce(c);
      expect(c.outcomes, hasLength(8));
      await run.close();
    });

    test('pause and resume are no-ops outside their phase', () async {
      final run = _Run();
      final c = run.c;
      await c.pauseForBackground();
      expect(c.phase, PracticePhase.idle);
      await c.resumeAfterBackground();
      expect(c.phase, PracticePhase.idle);
      await c.restartAfterBackground();
      expect(c.phase, PracticePhase.idle);

      await c.start();
      await run.until(() => c.phase == PracticePhase.finished);
      await c.pauseForBackground();
      expect(c.phase, PracticePhase.finished);
      expect(c.summary, isNotNull);
      await run.close();
    });

    test('"Wait for me": the held note comes back after the return', () async {
      final run = _Run(wait: true);
      final c = run.c;
      await c.start();
      await run.until(() => c.heldEvent == 0);
      c.skipHeld();
      await run.until(() => c.heldEvent == 1);
      expect(c.outcomes, hasLength(1));

      await c.pauseForBackground();
      expect(c.heldEvent, isNull);
      run.away(const Duration(minutes: 3));
      await c.resumeAfterBackground();

      expect(c.outcomes, isEmpty, reason: 'bar 0 is replayed in full');
      await run.until(() => c.heldEvent == 0);
      expect(c.phase, PracticePhase.running);
      await c.stop();
      await run.close();
    });

    test('loop run keeps its pass: no (pass, note) pair twice', () async {
      final run = _Run(loop: (first: 1, last: 1));
      final c = run.c;
      await c.start();
      await run.until(() => c.outcomes.any((o) => o.pass == 1));
      await c.pauseForBackground();
      run.away(const Duration(minutes: 2));
      await c.resumeAfterBackground();
      await run.until(() => c.outcomes.any((o) => o.pass == 2));

      expectEachNoteOnce(c);
      expect(c.outcomes.where((o) => o.pass == 0), hasLength(4));
      await c.stop();
      await run.close();
    });

    test(
      'a second pause in a multi-bar loop replays the bar it was in',
      () async {
        // Bars 0-1 loop. First pause in pass 0 / bar 1, second pause after the
        // wrap in pass 1 / bar 0: no note of pass 1 may be lost.
        final run = _Run(loop: (first: 0, last: 1));
        final c = run.c;
        await c.start();
        await run.until(() => c.outcomes.any((o) => o.eventIndex == 5));
        await c.pauseForBackground();
        run.away(const Duration(minutes: 1));
        await c.resumeAfterBackground();

        await run.until(() => c.outcomes.any((o) => o.pass == 1));
        await c.pauseForBackground();
        run.away(const Duration(minutes: 1));
        await c.resumeAfterBackground();
        await run.until(() => c.outcomes.any((o) => o.pass == 2));

        expectEachNoteOnce(c);
        final second =
            c.outcomes
                .where((o) => o.pass == 1)
                .map((o) => o.eventIndex)
                .toList()
              ..sort();
        expect(second, [0, 1, 2, 3, 4, 5, 6, 7]);
        await c.stop();
        await run.close();
      },
    );

    test('a note still being analysed at the pause is replayed; its late '
        'result is dropped', () async {
      final gate = Completer<NoteJudgement>();
      var calls = 0;
      final run = _Run(
        analyzer: (r) {
          calls++;
          return calls == 4
              ? gate.future
              : Future.value(const NoteJudgement(PracticeMark.correct));
        },
      );
      final c = run.c;
      await c.start();
      // The fourth note (the last of bar 0) is stuck in analysis.
      await run.until(() => calls == 4);
      expect(c.outcomes.map((o) => o.eventIndex), [0, 1, 2]);

      await c.pauseForBackground();
      gate.complete(const NoteJudgement(PracticeMark.correct));
      await pumpEventQueue();
      expect(c.outcomes, hasLength(3), reason: 'late result is not recorded');

      run.away(const Duration(minutes: 1));
      await c.resumeAfterBackground();
      expect(c.outcomes, isEmpty, reason: 'bar 0 comes back in full');
      await run.until(() => c.phase == PracticePhase.finished);
      expectEachNoteOnce(c);
      expect(c.outcomes, hasLength(8));
      await run.close();
    });

    test(
      'the audio layer closing capture on inactive pauses, never fails',
      () async {
        // The audio layer stops capture itself when the app is not in the
        // foreground (inactive/hidden/paused) and reports `AudioStopped`; that
        // used to end the run with the "stopped" failure.
        final binding = TestWidgetsFlutterBinding.ensureInitialized();
        addTearDown(
          () =>
              binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed),
        );
        final run = _Run();
        final c = run.c;
        await c.start();
        await run.until(() => c.outcomes.isNotEmpty);

        binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        await pumpEventQueue();

        expect(c.phase, PracticePhase.paused);
        expect(c.failure, isNull);
        expect(run.channel.isRunning, isFalse);

        binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        run.away(const Duration(minutes: 1));
        await c.resumeAfterBackground();
        await run.until(() => c.phase == PracticePhase.finished);
        expectEachNoteOnce(c);
        expect(c.outcomes, hasLength(8));
        await run.close();
      },
    );

    test(
      'a quick inactive and back (the audio layer reports its stop after the '
      'app is already foreground again) still pauses, never fails',
      () async {
        // The audio layer says `AudioStopped` only after the native close, so a
        // fast notification-shade pull can find the app `resumed` again by
        // then: the stop still has to read as a pause (OST-159).
        final binding = TestWidgetsFlutterBinding.ensureInitialized();
        addTearDown(
          () =>
              binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed),
        );
        final run = _Run();
        final c = run.c;
        await c.start();
        await run.until(() => c.outcomes.isNotEmpty);

        binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await pumpEventQueue();

        expect(c.failure, isNull);
        expect(c.phase, PracticePhase.paused);
        expect(run.channel.isRunning, isFalse);
        await c.stop();
        await run.close();
      },
    );

    test(
      'notes waiting behind a stuck analysis come back with their bar',
      () async {
        final gate = Completer<NoteJudgement>();
        var calls = 0;
        final run = _Run(
          analyzer: (r) {
            calls++;
            return calls == 3
                ? gate.future
                : Future.value(const NoteJudgement(PracticeMark.correct));
          },
        );
        final c = run.c;
        await c.start();
        // The third note is stuck in analysis; the fourth waits behind it and the
        // line is already in bar 1 when the app leaves.
        await run.until(() => c.displayBeat >= 4.5);
        expect(c.outcomes.map((o) => o.eventIndex), [0, 1]);

        await c.pauseForBackground();
        gate.complete(const NoteJudgement(PracticeMark.correct));
        await pumpEventQueue();
        expect(c.outcomes, hasLength(2), reason: 'late result is not recorded');

        run.away(const Duration(minutes: 1));
        await c.resumeAfterBackground();
        expect(c.outcomes, isEmpty, reason: 'bar 0 comes back in full');
        await run.until(() => c.phase == PracticePhase.finished);
        expectEachNoteOnce(c);
        expect(c.outcomes, hasLength(8));
        await run.close();
      },
    );

    test('leaving the screen while paused releases everything', () async {
      final run = _Run();
      final c = run.c;
      await c.start();
      await run.until(() => c.outcomes.isNotEmpty);
      await c.pauseForBackground();
      c.dispose();
      expect(run.channel.isRunning, isFalse);
      await run.audio.dispose();
    });
  });
}
