// O2-065: what a jump of the capture clock does to practice. It goes on; the
// notes where sound may be missing are "not judged"; it ends by itself only
// when the microphone is really lost.
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/audio/audio_capture_channel.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/practice/loop/practice_judge.dart';
import 'package:ostinato/app/practice/loop/practice_marks.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/practice_record_parts.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';
import 'package:ostinato/app/practice/loop/practice_session_controller.dart';
import 'package:ostinato/app/practice/loop/practice_transport.dart';
import 'package:ostinato/app/practice/setup/setup_audio_controller.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';
import 'package:permission_handler/permission_handler.dart';

const _rate = 48000;
const _chunkUs = 100000;
const _line = 'E2 F2 G2 F2 | E2 F2 G2 F2 | E2 F2 G2 F2';

AudioInputController _input(FakeAudioCaptureChannel channel) =>
    AudioInputController(
      channel: channel,
      requestMicrophonePermission: () async => PermissionStatus.granted,
      pcmDeliveryTimeout: const Duration(minutes: 5),
    );

/// A run on the fake channel with a silent grid: at 60 BPM note k is due at
/// (4.5 + k) s of capture time. Every note that is analysed is "correct".
final class _Run {
  _Run({this.analyzer, bool wait = false}) {
    audio = _input(channel);
    c = PracticeSessionController(
      score: PracticeScore.parse(_line),
      tempo: PracticeTempo(openBpm: 60, targetBpm: 60),
      audio: audio,
      analyzer: (r) =>
          analyzer?.call(r) ??
          Future.value(const NoteJudgement(PracticeMark.correct)),
      localClockUs: () => localUs,
    )..metronomeSound = false;
    if (wait) c.waitMode = true;
  }

  final Future<NoteJudgement>? Function(NoteJudgeRequest r)? analyzer;
  final channel = FakeAudioCaptureChannel();
  late final AudioInputController audio;
  late final PracticeSessionController c;
  int captureUs = 0, localUs = 0;

  Future<void> step() async {
    channel.pushChunk(
      Float64List(_chunkUs * _rate ~/ 1000000),
      sampleRate: _rate,
      tNativeUs: captureUs,
      playbackActive: false,
    );
    captureUs += _chunkUs;
    localUs += _chunkUs;
    await pumpEventQueue();
    c.tick();
    await pumpEventQueue();
  }

  Future<void> to(int ms) async {
    while (captureUs < ms * 1000) {
      await step();
    }
  }

  /// The clock moves on by [ms] between two chunks.
  void jump(int ms) {
    captureUs += ms * 1000;
    localUs += ms * 1000;
  }

  Future<void> finish() async {
    for (var i = 0; i < 400 && c.phase != PracticePhase.finished; i++) {
      await step();
    }
    expect(c.phase, PracticePhase.finished, reason: '${c.failure}');
  }

  Future<void> close() async {
    c.dispose();
    await audio.dispose();
    await channel.dispose();
  }
}

List<int> _events(PracticeSessionController c) => [
  for (final n in c.notJudged) n.eventIndex,
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(resetAudioCaptureCoordinatorForTest);

  // The sizes the device desk saw on the emulator (ms).
  for (final ms in [32, 49, 174, 530]) {
    test('a jump of $ms ms does not end practice', () async {
      final run = _Run();
      final c = run.c;
      await c.start();
      await run.to(8000);
      expect(c.outcomes, isNotEmpty);
      run.jump(ms);
      await run.step();
      expect(c.phase, PracticePhase.running);
      expect(c.failure, isNull);
      await run.finish();

      // Every note is judged once or "not judged", never both.
      final judged = {for (final o in c.outcomes) o.eventIndex};
      final left = _events(c).toSet();
      expect(left, isNotEmpty);
      expect(judged.intersection(left), isEmpty);
      expect(judged.union(left), hasLength(12));
      // Only those around the jump at 8.0 s (notes are due at 4.5 s + k).
      expect(left.every((k) => k >= 2 && k <= 4), isTrue, reason: '$left');
      expect(left.any(c.marks.containsKey), isFalse);

      final s = c.summary!;
      expect(s.notJudged, left.length);
      expect(s.total, 12 - left.length);
      expect(s.unheard, 0);
      expect(s.accuracy, 1);
      expect(s.heard, (12 - left.length) / 12);
      await run.close();
    });
  }

  test('a note judged before the jump was seen loses its mark', () async {
    final run = _Run();
    final c = run.c;
    await c.start();
    while (!c.outcomes.any((o) => o.eventIndex == 2)) {
      await run.step();
    }
    expect(c.marks[2]?.mark, PracticeMark.correct);
    run.jump(60);
    await run.step();
    expect(c.outcomes.any((o) => o.eventIndex == 2), isFalse);
    expect(c.marks.containsKey(2), isFalse);
    expect(_events(c), contains(2));
    expect(c.outcomes.any((o) => o.eventIndex == 0), isTrue);
    await run.close();
  });

  test('an analysis that was running over the jump leaves no mark', () async {
    final stuck = Completer<NoteJudgement>();
    var calls = 0;
    final run = _Run(analyzer: (_) => ++calls == 2 ? stuck.future : null);
    final c = run.c;
    await c.start();
    while (calls < 2) {
      await run.step();
    }
    run.jump(100);
    await run.step();
    stuck.complete(
      const NoteJudgement(PracticeMark.differentNote, observedMidi: 45),
    );
    await run.step();
    expect(c.outcomes.any((o) => o.eventIndex == 1), isFalse);
    expect(_events(c), contains(1));
    await run.close();
  });

  test('"Wait for me": the held note stays and is judged after it', () async {
    var attack = false;
    final run = _Run(
      wait: true,
      analyzer: (r) => Future.value(
        attack
            ? NoteJudgement(PracticeMark.correct, attackIndex: r.searchTo)
            : const NoteJudgement(PracticeMark.couldNotHear),
      ),
    );
    final c = run.c;
    await c.start();
    while (c.heldEvent == null) {
      await run.step();
    }
    await run.to(6000);
    run.jump(174);
    await run.step();
    expect(c.phase, PracticePhase.running);
    expect(c.heldEvent, 0);
    expect(c.notJudged, isEmpty);
    attack = true;
    for (var i = 0; i < 30 && c.outcomes.isEmpty; i++) {
      await run.step();
    }
    expect(c.outcomes.single.mark, PracticeMark.correct);
    await run.close();
  });

  test('"Wait for me": a verdict from before the jump is taken back', () async {
    var mark = PracticeMark.differentNote;
    final run = _Run(
      wait: true,
      analyzer: (r) => Future.value(
        NoteJudgement(mark, attackIndex: r.searchTo, observedMidi: 45),
      ),
    );
    final c = run.c;
    await c.start();
    for (var i = 0; i < 90 && c.marks.isEmpty; i++) {
      await run.step();
    }
    expect(c.marks[0]?.mark, PracticeMark.differentNote);
    run.jump(174);
    await run.step();
    expect(c.failure, isNull);
    mark = PracticeMark.correct;
    for (var i = 0; i < 30 && c.outcomes.isEmpty; i++) {
      await run.step();
    }
    expect(c.outcomes.single.mark, PracticeMark.correct);
    // The answer itself is taken back when a jump follows at once.
    run.jump(60);
    await run.step();
    expect(c.outcomes.where((o) => o.eventIndex == 0), isEmpty);
    expect(_events(c), contains(0));
    await run.close();
  });

  test('"Wait for me": a skipped note loses a verdict from the hole', () async {
    final run = _Run(
      wait: true,
      analyzer: (r) => Future.value(
        NoteJudgement(
          PracticeMark.differentNote,
          attackIndex: r.searchTo,
          observedMidi: 45,
        ),
      ),
    );
    final c = run.c;
    await c.start();
    for (var i = 0; i < 90 && c.marks.isEmpty; i++) {
      await run.step();
    }
    c.skipHeld();
    expect(c.outcomes.single.mark, PracticeMark.differentNote);
    run.jump(60);
    await run.step();
    expect(c.outcomes.where((o) => o.eventIndex == 0), isEmpty);
    expect(_events(c), contains(0));
    await run.close();
  });

  test('stopping a run in which nothing was judged says so', () async {
    final run = _Run();
    final c = run.c;
    await c.start();
    while (c.outcomes.isEmpty) {
      await run.step();
    }
    run.jump(60);
    await run.step();
    expect(c.outcomes, isEmpty);
    await c.stop();
    expect(c.phase, PracticePhase.finished);
    expect(c.summary!.nextStep, NextStep.checkSetup);
    await run.close();
  });

  test('the notice shows at the third jump, and can be closed', () async {
    final run = _Run();
    final c = run.c;
    await c.start();
    await run.to(5000);
    for (var i = 1; i <= 3; i++) {
      expect(c.setupCardDue, isFalse, reason: 'after ${i - 1} jumps');
      run.jump(60);
      await run.step();
      await run.step();
    }
    expect(c.phase, PracticePhase.running);
    expect(c.setupCardDue, isTrue);
    c.dismissSetupCard();
    expect(c.setupCardDue, isFalse);
    run.jump(60);
    await run.step();
    expect(c.setupCardDue, isFalse);
    await run.close();
  });

  test('another sample rate is another device: practice ends', () async {
    final run = _Run();
    final c = run.c;
    await c.start();
    await run.to(6000);
    run.channel.pushChunk(
      Float64List(4410),
      sampleRate: 44100,
      tNativeUs: run.captureUs,
      playbackActive: false,
    );
    await pumpEventQueue();
    expect(c.phase, PracticePhase.failed);
    expect(c.failure, 'input_changed');
    await run.close();
  });

  test('another device right after a jump: practice ends', () async {
    final run = _Run();
    final c = run.c;
    await c.start();
    run.channel.pushRouteChange('android:TYPE_BUILTIN_MIC');
    await run.to(6000);
    run.jump(60);
    await run.step();
    expect(c.phase, PracticePhase.running);
    run.channel.pushRouteChange('android:TYPE_WIRED_HEADSET');
    await pumpEventQueue();
    expect(c.failure, 'input_changed');
    await run.close();
  });

  test('a new start knows nothing of the jumps before', () async {
    final run = _Run();
    final c = run.c;
    await c.start();
    await run.to(6000);
    for (var i = 0; i < 3; i++) {
      run.jump(60);
      await run.step();
    }
    expect(c.setupCardDue, isTrue);
    await c.stop();
    await pumpEventQueue();
    await c.start();
    expect(c.setupCardDue, isFalse);
    expect(c.notJudged, isEmpty);
    await run.finish();
    expect(c.summary!.notJudged, 0);
    expect(c.summary!.total, 12);
    await run.close();
  });

  test('room check: a jump alone does not end it', () async {
    final channel = FakeAudioCaptureChannel();
    final audio = _input(channel);
    final c = SetupAudioController(
      audio: audio,
      store: MemorySetupProfileStore(),
    );
    await c.measureRoom();
    var at = 0;
    Future<void> push() async {
      channel.pushChunk(Float64List(4800), sampleRate: _rate, tNativeUs: at);
      at += _chunkUs;
      await pumpEventQueue();
    }

    while (c.phase != SetupAudioPhase.roomPlay && at < 4000000) {
      await push();
    }
    at += 60000;
    await push();
    expect(c.phase, SetupAudioPhase.roomPlay);
    expect(c.failure, isNull);
    c.dispose();
    await audio.dispose();
    await channel.dispose();
  });

  group('the summary', () {
    PracticeRunSummary summary(int judged, List<int> notJudged) =>
        PracticeRunSummary.of(
          score: PracticeScore.parse(_line),
          outcomes: [
            for (var i = 0; i < 12; i++)
              if (!notJudged.contains(i) && i < judged + notJudged.length)
                NoteOutcome(
                  eventIndex: i,
                  bar: i ~/ 4,
                  pass: 0,
                  mark: PracticeMark.correct,
                ),
          ],
          notJudged: notJudged,
          bpm: 60,
          openBpm: 60,
          targetBpm: 60,
          completed: true,
          loopUsed: false,
          waitUsed: false,
        );

    test('a few notes not judged take nothing away', () {
      final s = summary(10, [3, 4]);
      expect(s.gate.eligible, isTrue);
      expect(s.gate.passed, isTrue);
      expect((s.total, s.correct, s.notJudged), (10, 10, 2));
      final best = BestAttempt.of(s, DateTime.utc(2026))!;
      expect((best.correct, best.unheard), (10, 2));
    });

    test('more than a fifth not judged: no pass, check the setup', () {
      final s = summary(9, [3, 4, 5]);
      expect(s.gate.passed, isFalse);
      expect(s.gate.heardTooLow, isTrue);
      expect(s.gate.ineligible, [GateIneligible.notMeasured]);
      expect(s.nextStep, NextStep.checkSetup);
      expect(s.accuracy, 1);
      expect(BestAttempt.of(s, DateTime.utc(2026)), isNull);
      final record = const V1PracticeRecord(
        lessonId: 'x',
      ).withRun(s, DateTime.utc(2026));
      expect(record.bestAccuracy, isNull);
    });

    test('nothing judged at all: check the setup', () {
      final s = summary(0, [for (var i = 0; i < 12; i++) i]);
      expect((s.total, s.heard, s.accuracy), (0, 0, null));
      expect(s.nextStep, NextStep.checkSetup);
      expect(s.gate.passed, isFalse);
    });

    test('not judged and unheard notes count together against a pass', () {
      final s = PracticeRunSummary.of(
        score: PracticeScore.parse(_line),
        outcomes: [
          for (var i = 2; i < 12; i++)
            NoteOutcome(
              eventIndex: i,
              bar: i ~/ 4,
              pass: 0,
              mark: i < 4 ? PracticeMark.couldNotHear : PracticeMark.correct,
            ),
        ],
        notJudged: const [0, 1],
        bpm: 60,
        openBpm: 60,
        targetBpm: 60,
        completed: true,
        loopUsed: false,
        waitUsed: false,
      );
      expect(s.gate.eligible, isTrue);
      expect(s.heard, closeTo(8 / 12, 1e-9));
      expect(s.gate.passed, isFalse);
    });

    test('a note that is simply missing still means "stopped early"', () {
      final s = summary(9, [3]);
      expect(s.gate.ineligible, [GateIneligible.stoppedEarly]);
    });
  });
}
