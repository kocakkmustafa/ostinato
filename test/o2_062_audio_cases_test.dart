// O2-062 (OST-151/263/266): the audio cases a learner meets, on fake
// providers only (no recording in the repo; the strings are synthesized):
//   2. another app or a call takes the microphone,
//   3. the app's own sample is never heard as the learner's note,
//   4. the input route changes while listening,
//   5. the first analysis window is missing or short.
// Case 1 (one tap, one permission request) is pinned by
// `ost_263_tek_dokunus_tek_istek_test.dart` and
// `ost_266_pending_yarisi_test.dart`. Real device behaviour is not proven here.
// Known limit: Android asks for audio focus only in play+record (practice,
// latency step). The record-only tuner, room step and note observer get no
// focus event there; for them only the iOS interruption is tested.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/audio/audio_capture_channel.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/audio/guitar_note_observation_controller.dart'
    hide NoteAnalyzer;
import 'package:ostinato/app/practice/loop/practice_judge.dart';
import 'package:ostinato/app/practice/loop/practice_marks.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';
import 'package:ostinato/app/practice/loop/practice_session_controller.dart';
import 'package:ostinato/app/practice/loop/practice_transport.dart';
import 'package:ostinato/app/practice/setup/setup_audio_controller.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';
import 'package:ostinato/app/tuner/tuner_controller.dart';
import 'package:ostinato_audio/ostinato_audio.dart';
import 'package:permission_handler/permission_handler.dart';

const _rate = 48000;
const _chunkUs = 100000;

double _hz(int midi) => 440 * math.pow(2, (midi - 69) / 12).toDouble();

/// Quiet room plus synthesized plucks (capture time in ms → midi).
Float64List _room(int ms, [Map<int, int> plucks = const {}]) {
  final rng = math.Random(5);
  final out = Float64List(ms * _rate ~/ 1000);
  for (var i = 0; i < out.length; i++) {
    out[i] = (rng.nextDouble() * 2 - 1) * .002;
  }
  plucks.forEach((atMs, midi) {
    final p = SyntheticString.pluck(
      f0Hz: _hz(midi),
      sampleRate: _rate,
      seconds: 1.5,
      seed: atMs,
    );
    final at = atMs * _rate ~/ 1000;
    for (var i = 0; i < p.length && at + i < out.length; i++) {
      out[at + i] += p[i];
    }
  });
  return out;
}

AudioInputController _input(FakeAudioCaptureChannel channel) =>
    AudioInputController(
      channel: channel,
      requestMicrophonePermission: () async => PermissionStatus.granted,
      pcmDeliveryTimeout: const Duration(minutes: 5),
    );

/// One practice run on the fake channel. The grid is silent: it is anchored
/// 0.4 s after the first 0.1 s chunk, so at 60 BPM lesson beat k is due at
/// (4.5 + k) s of capture time.
final class _Run {
  _Run({String line = 'E2 F2 G2 F2', NoteAnalyzer? analyzer, bool wait = false})
    : channel = FakeAudioCaptureChannel() {
    audio = _input(channel);
    c = PracticeSessionController(
      score: PracticeScore.parse(line),
      tempo: PracticeTempo(openBpm: 60, targetBpm: 60),
      audio: audio,
      analyzer: (r) {
        requests.add(r);
        return analyzer == null ? Future.value(judgeNote(r)) : analyzer(r);
      },
      localClockUs: () => localUs,
    )..metronomeSound = false;
    if (wait) c.waitMode = true;
  }

  final FakeAudioCaptureChannel channel;
  late final AudioInputController audio;
  late final PracticeSessionController c;
  final requests = <NoteJudgeRequest>[];
  Float64List sound = Float64List(0);
  int captureUs = 0;
  int localUs = 0;

  /// The next 100 ms of [sound] (silence past its end), then one frame.
  Future<void> step({bool playback = false, bool lost = false}) async {
    if (!lost) {
      final from = captureUs * _rate ~/ 1000000;
      final pcm = Float64List(_chunkUs * _rate ~/ 1000000);
      for (var i = 0; i < pcm.length && from + i < sound.length; i++) {
        pcm[i] = sound[from + i];
      }
      channel.pushChunk(
        pcm,
        sampleRate: _rate,
        tNativeUs: captureUs,
        playbackActive: playback,
      );
    }
    captureUs += _chunkUs;
    localUs = captureUs;
    await pumpEventQueue();
    c.tick();
    await pumpEventQueue();
  }

  Future<void> to(int ms, {bool playback = false, bool lost = false}) async {
    while (captureUs < ms * 1000) {
      await step(playback: playback, lost: lost);
    }
  }

  Future<void> until(bool Function() done) async {
    for (var i = 0; i < 300 && !done(); i++) {
      await step();
    }
    expect(done(), isTrue, reason: '${c.phase} ${c.failure}');
  }

  Future<void> close() async {
    c.dispose();
    await audio.dispose();
    await channel.dispose();
  }
}

Future<NoteJudgement> _alwaysCorrect(NoteJudgeRequest r) async =>
    const NoteJudgement(PracticeMark.correct);

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  setUp(resetAudioCaptureCoordinatorForTest);

  group('2 · another app or a call takes the microphone', () {
    // `input_changed` is how iOS reports a route change while running.
    for (final reason in [
      'audio_focus_lost',
      'session_interrupted',
      'input_changed',
    ]) {
      test('practice, $reason: closes, says so, waits for the learner '
          'and drops the late analysis', () async {
        final stuck = Completer<NoteJudgement>();
        var calls = 0;
        final run = _Run(
          analyzer: (r) => ++calls == 2 ? stuck.future : _alwaysCorrect(r),
        );
        final c = run.c;
        await c.start();
        await run.until(() => calls == 2);
        final firstAttempt = run.channel.attemptId;
        expect(firstAttempt, isNotNull);

        run.channel.pushInterruption(reason);
        await pumpEventQueue();
        expect(c.phase, PracticePhase.failed);
        expect(c.failure, reason, reason: 'the screen shows its stop text');
        expect(run.channel.isRunning, isFalse);

        // The other app gives the microphone back: nothing restarts, and
        // neither time nor the late analysis adds a mark.
        stuck.complete(
          const NoteJudgement(PracticeMark.differentNote, observedMidi: 45),
        );
        binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        run.localUs += 20000000;
        c.tick();
        await pumpEventQueue();
        expect(run.channel.attemptId, isNull);
        expect(c.outcomes, hasLength(1));
        expect(c.summary, isNull);

        // The learner starts again: a fresh run that finishes normally.
        run.captureUs = 0;
        await c.start();
        expect(run.channel.attemptId, isNot(firstAttempt));
        await run.until(() => c.phase == PracticePhase.finished);
        expect(c.outcomes.map((o) => o.eventIndex), [0, 1, 2, 3]);
        await run.close();
      });
    }

    test('practice, taken before the grid exists: no run is left', () async {
      final run = _Run(analyzer: _alwaysCorrect);
      await run.c.start();
      run.channel.pushInterruption('audio_focus_lost');
      await pumpEventQueue();
      expect(run.c.phase, PracticePhase.failed);
      expect(run.channel.isRunning, isFalse);
      expect(run.c.outcomes, isEmpty);
      await run.close();
    });

    test('iOS says "foreground_lost" before the lifecycle message: a pause '
        '(OST-159), not a failure', () async {
      addTearDown(
        () => binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed),
      );
      final run = _Run(analyzer: _alwaysCorrect);
      final c = run.c;
      await c.start();
      await run.until(() => c.outcomes.isNotEmpty);

      run.channel.pushInterruption('foreground_lost');
      await pumpEventQueue();
      binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await pumpEventQueue();
      expect(c.phase, PracticePhase.paused);
      expect(c.failure, isNull);
      expect(run.channel.isRunning, isFalse);

      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await pumpEventQueue();
      expect(
        run.channel.isRunning,
        isFalse,
        reason: 'only the learner resumes',
      );
      run.captureUs = 0;
      await c.resumeAfterBackground();
      await run.until(() => c.phase == PracticePhase.finished);
      expect(c.outcomes.map((o) => o.eventIndex), [0, 1, 2, 3]);
      await run.close();
    });

    test(
      'tuner: closes as unavailable and starts again only on a tap',
      () async {
        final channel = FakeAudioCaptureChannel();
        final audio = _input(channel);
        final tuner = TunerController(source: audio);
        await pumpEventQueue();
        await tuner.start();
        channel.pushRouteChange('ios:MicrophoneBuiltIn');
        await pumpEventQueue();
        expect(tuner.phase, TunerPhase.calibrating);

        channel.pushInterruption('session_interrupted');
        await pumpEventQueue();
        expect(tuner.phase, TunerPhase.unavailable);
        expect(tuner.isActive, isFalse);
        expect(channel.isRunning, isFalse);
        binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await pumpEventQueue();
        expect(channel.isRunning, isFalse);

        expect(tuner.canStart, isTrue);
        await tuner.start();
        expect(channel.isRunning, isTrue);
        tuner.dispose();
        await audio.dispose();
        await channel.dispose();
      },
    );

    test('note observer: an interruption or iOS leaving the foreground closes '
        'it, and it waits for a tap', () async {
      final config = GuitarObservationConfig.fromJson(
        jsonDecode(
              File(
                'assets/config/guitar-observation.v2.json',
              ).readAsStringSync(),
            )
            as Map<String, dynamic>,
      );
      for (final (reason, phase) in [
        ('session_interrupted', NoteObservationPhase.unavailable),
        ('foreground_lost', NoteObservationPhase.idle),
      ]) {
        final channel = FakeAudioCaptureChannel();
        final audio = _input(channel);
        final observer = GuitarNoteObservationController(
          config: config,
          source: audio,
        );
        await pumpEventQueue();
        await observer.start();
        channel.pushRouteChange('ios:BuiltInMic');
        await pumpEventQueue();
        expect(observer.phase, NoteObservationPhase.calibrating);
        channel.pushInterruption(reason);
        await pumpEventQueue();
        expect(observer.phase, phase);
        expect(observer.isActive, isFalse);
        expect(observer.observation, isNull);
        binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await pumpEventQueue();
        expect(channel.isRunning, isFalse);
        expect(observer.canStart, isTrue);
        observer.dispose();
        await audio.dispose();
        await channel.dispose();
      }
    });

    test('setup: neither measuring step stores a half result', () async {
      for (final latency in [false, true]) {
        final channel = FakeAudioCaptureChannel();
        final audio = _input(channel);
        final store = MemorySetupProfileStore();
        final c = SetupAudioController(audio: audio, store: store);
        latency ? await c.calibrateLatency() : await c.measureRoom();
        final reason = latency ? 'audio_focus_lost' : 'session_interrupted';
        channel.pushChunk(Float64List(4800), sampleRate: _rate, tNativeUs: 0);
        await pumpEventQueue();
        expect(c.busy, isTrue);
        channel.pushInterruption(reason);
        await pumpEventQueue();
        expect(c.phase, SetupAudioPhase.failed);
        expect(c.failure, reason);
        expect(channel.isRunning, isFalse);
        expect(store.profile.room, isNull);
        expect(store.profile.latency, isEmpty);
        c.dispose();
        await audio.dispose();
        await channel.dispose();
      }
    });
  });

  group('3 · the app never hears its own sample as the learner', () {
    /// "Wait for me" holds E2; the speaker plays E2 and the microphone picks
    /// it up at 13 s. The learner plays E2 at 16 s.
    Future<_Run> heldRun() async {
      final run = _Run(line: 'E2 F2', wait: true)
        ..sound = _room(18000, {13000: 40, 16000: 40});
      await run.c.start();
      await run.to(12900);
      expect(run.c.heldEvent, 0);
      await run.c.listenHeld();
      expect(run.channel.playedCues, hasLength(1));
      return run;
    }

    test('"Listen to this note" leaks into the microphone: still waiting; '
        'the learner\'s own note counts afterwards', () async {
      final run = await heldRun();
      // 1.2 s cue plus the native 0.3 s tail.
      await run.to(14600, playback: true);
      await run.to(16000);
      expect(run.c.heldEvent, 0);
      expect(run.c.outcomes, isEmpty);
      expect(run.c.marks, isEmpty);
      await run.to(17500);
      expect(run.c.outcomes.single.mark, PracticeMark.correct);
      await run.close();
    });

    test(
      'control: the same sound without the playback flag would count',
      () async {
        final run = await heldRun();
        await run.to(14600);
        expect(run.c.outcomes.single.mark, PracticeMark.correct);
        await run.close();
      },
    );

    test(
      'app sound inside a flow window: "could not hear", no verdict',
      () async {
        final run = _Run(line: 'E2 F2')
          ..sound = _room(7000, {4500: 40, 5500: 41});
        await run.c.start();
        await run.to(4400);
        await run.to(4800, playback: true);
        await run.until(() => run.c.phase == PracticePhase.finished);
        final [first, second] = run.c.outcomes;
        expect(first.mark, PracticeMark.couldNotHear);
        expect(first.reason, HearingReason.appPlayback);
        expect(second.mark, PracticeMark.correct);
        await run.close();
      },
    );
  });

  group('4 · the input route changes while listening', () {
    const speaker = 'android:TYPE_BUILTIN_MIC';
    const wired = 'android:TYPE_WIRED_HEADSET';
    const bluetooth = 'android:TYPE_BLUETOOTH_SCO';
    for (final (name, from, to) in [
      ('headset in', speaker, wired),
      ('headset out', wired, speaker),
      ('Bluetooth in', speaker, bluetooth),
      ('Bluetooth out', bluetooth, speaker),
      ('to a device we do not know', speaker, 'android:TYPE_HDMI'),
    ]) {
      test('practice, $name: the run stops and says so, no mark', () async {
        final run = _Run(analyzer: _alwaysCorrect);
        final c = run.c;
        await c.start();
        run.channel.pushRouteChange(from);
        await run.until(() => c.outcomes.length == 1);
        run.channel.pushRouteChange(to);
        await pumpEventQueue();
        expect(c.phase, PracticePhase.failed);
        expect(c.failure, 'input_changed');
        expect(run.channel.isRunning, isFalse);
        run.localUs += 5000000;
        c.tick();
        await pumpEventQueue();
        expect(c.outcomes, hasLength(1));
        expect(c.summary, isNull);
        await run.close();
      });
    }

    test(
      'practice, changed before the grid: the run is on the new route',
      () async {
        final run = _Run(analyzer: _alwaysCorrect);
        await run.c.start();
        run.channel
          ..pushRouteChange(speaker)
          ..pushRouteChange(wired);
        await run.until(() => run.c.outcomes.isNotEmpty);
        expect(run.c.inputRoute, AudioRoute.wiredHeadset);
        expect(run.c.failure, isNull);
        await run.close();
      },
    );

    test('tuner: a headset or Bluetooth microphone closes it; back on the '
        'phone it waits for a tap', () async {
      for (final external in [wired, bluetooth]) {
        final channel = FakeAudioCaptureChannel();
        final audio = _input(channel);
        final tuner = TunerController(source: audio);
        await pumpEventQueue();
        await tuner.start();
        channel.pushRouteChange(speaker);
        for (var i = 0; i < 12; i++) {
          channel.pushChunk(
            Float64List(4410),
            sampleRate: 44100,
            tNativeUs: i * _chunkUs,
          );
        }
        await pumpEventQueue();
        expect(tuner.phase, TunerPhase.listening);
        channel.pushRouteChange(external);
        await pumpEventQueue();
        expect(tuner.phase, TunerPhase.unsupportedInput);
        expect(channel.isRunning, isFalse);

        await tuner.start();
        channel.pushRouteChange(speaker);
        await pumpEventQueue();
        expect(tuner.phase, TunerPhase.calibrating);
        tuner.dispose();
        await audio.dispose();
        await channel.dispose();
      }
    });

    test('setup: a change after the quiet part fails the room step', () async {
      final channel = FakeAudioCaptureChannel();
      final audio = _input(channel);
      final store = MemorySetupProfileStore();
      final c = SetupAudioController(audio: audio, store: store);
      await c.measureRoom();
      channel.pushRouteChange(speaker);
      for (var i = 0; c.phase != SetupAudioPhase.roomPlay && i < 40; i++) {
        channel.pushChunk(
          Float64List(4800),
          sampleRate: _rate,
          tNativeUs: i * _chunkUs,
        );
        await pumpEventQueue();
      }
      expect(c.phase, SetupAudioPhase.roomPlay);
      channel.pushRouteChange(bluetooth);
      await pumpEventQueue();
      expect(c.failure, 'input_changed');
      expect(channel.isRunning, isFalse);
      expect(store.profile.room, isNull);
      c.dispose();
      await audio.dispose();
      await channel.dispose();
    });
  });

  group('5 · the first analysis window is missing or short', () {
    /// The first route report arrives late, together with a hole in capture
    /// over the start of the first window (due at 4.5 s). A string has been
    /// ringing since 4.0 s; nothing is played for the first note.
    Future<_Run> lateStart(String line, int ringing) async {
      final run = _Run(line: line)..sound = _room(8000, {4000: ringing});
      await run.c.start();
      await run.to(4300);
      await run.to(4500, lost: true);
      run.channel.pushRouteChange('android:TYPE_BUILTIN_MIC');
      await run.until(() => run.c.outcomes.isNotEmpty);
      return run;
    }

    test(
      'start missing, another string ringing: no false "different note"',
      () async {
        final run = await lateStart('E2 F2', 45);
        expect(run.c.outcomes.first.mark, PracticeMark.couldNotHear);
        expect(run.c.outcomes.first.reason, HearingReason.unclear);
        await run.close();
      },
    );

    test('start missing, the expected string ringing: no false pass', () async {
      final run = await lateStart('E2 F2', 40);
      expect(run.c.outcomes.first.mark, PracticeMark.couldNotHear);
      expect(run.c.outcomes.first.reason, HearingReason.unclear);
      // Control: without the "incomplete" mark this window would pass.
      final r = run.requests.first;
      expect(r.incomplete, isTrue);
      final unaware = judgeNote(
        NoteJudgeRequest(
          samples: r.samples,
          sampleRate: r.sampleRate,
          kind: r.kind,
          expectedMidi: r.expectedMidi,
          expectedIndex: r.expectedIndex,
          searchFrom: r.searchFrom,
          searchTo: r.searchTo,
          analysisMs: r.analysisMs,
          roomFloorDb: r.roomFloorDb,
        ),
      );
      expect(unaware.mark, PracticeMark.correct);
      await run.close();
    });

    test('a rhythm onset is not passed by the edge of a hole either', () {
      final buffer = CaptureBuffer();
      final x = _room(3000, {300: 40});
      for (var ms = 1000; ms < 3000; ms += 100) {
        buffer.push(
          AudioChunk(
            samples: x.sublist(ms * 48, (ms + 100) * 48),
            sampleRate: _rate,
            tStartUs: ms * 1000,
            clockDomain: AudioClockDomain.monotonic,
          ),
        );
      }
      NoteJudgement judge({required bool told}) {
        final s = buffer.slice(740000, 1700000);
        expect(s.incomplete, isTrue);
        return judgeNote(
          NoteJudgeRequest(
            samples: s.samples,
            sampleRate: _rate,
            kind: PracticeEventKind.onset,
            expectedIndex: s.indexOf(1000000),
            searchFrom: s.indexOf(840000),
            searchTo: s.indexOf(1260000),
            analysisMs: 320,
            incomplete: told && s.incomplete,
          ),
        );
      }

      expect(judge(told: false).mark, PracticeMark.correct, reason: 'control');
      expect(judge(told: true).mark, PracticeMark.couldNotHear);
    });

    test('an empty buffer or a missing end is incomplete', () {
      final buffer = CaptureBuffer();
      expect(buffer.slice(0, 1000000).incomplete, isTrue);
      buffer.push(
        AudioChunk(
          samples: Float64List(4800),
          sampleRate: _rate,
          tStartUs: 0,
          clockDomain: AudioClockDomain.monotonic,
        ),
      );
      expect(buffer.slice(0, 100000).incomplete, isFalse);
      expect(buffer.slice(0, 200000).incomplete, isTrue);
    });

    test('a slice is complete up to the allowed clock jitter, not beyond', () {
      bool incomplete(int gapUs) {
        final buffer = CaptureBuffer();
        for (final at in [0, 100000 + gapUs]) {
          buffer.push(
            AudioChunk(
              samples: Float64List(4800),
              sampleRate: _rate,
              tStartUs: at,
              clockDomain: AudioClockDomain.monotonic,
            ),
          );
        }
        return buffer.slice(0, 200000 + gapUs).incomplete;
      }

      expect(incomplete(0), isFalse);
      expect(incomplete(-5000), isFalse, reason: 'overlap is not a hole');
      expect(incomplete(20000), isFalse);
      expect(incomplete(20001), isTrue);
    });

    test('short (the last chunk is late): the note waits for its samples and '
        'is then judged', () async {
      final run = _Run(line: 'E2 F2')..sound = _room(8000, {4500: 40});
      await run.c.start();
      await run.to(5100);
      expect(run.requests, isEmpty, reason: 'ready at 5.2 s');
      // 250 ms pass on the clock before the next chunk is delivered.
      run.localUs += 250000;
      run.c.tick();
      await pumpEventQueue();
      expect(run.requests, isEmpty);
      expect(run.c.outcomes, isEmpty);
      await run.to(5200);
      expect(run.requests.single.incomplete, isFalse);
      expect(run.c.outcomes.single.mark, PracticeMark.correct);
      await run.close();
    });

    test(
      'short in "Wait for me": only captured samples are searched',
      () async {
        final run = _Run(line: 'E2 F2', wait: true)
          ..sound = _room(8000, {5300: 40});
        await run.c.start();
        await run.to(5400);
        run.requests.clear();
        run.localUs += 200000;
        run.c.tick();
        await pumpEventQueue();
        final late = run.requests.single;
        expect(late.incomplete, isFalse);
        expect(late.samples.last, isNot(0), reason: 'no zero-filled tail');
        await run.until(() => run.c.outcomes.isNotEmpty);
        expect(run.c.outcomes.first.mark, PracticeMark.correct);
        await run.close();
      },
    );
  });
}
