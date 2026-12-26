// O2-164: the tuning check. The limits stand in
// `docs/piano/TUNING-CHECK-LIMITS.md`; what was measured against them stands
// beside it. Here: no number without three steady keys, one value on the phone
// that goes with the reset and into the copy, and a judge that is moved to the
// piano but never made milder.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/audio/mic_permission_gate.dart';
import 'package:ostinato/app/audio/practice_audio_lease.dart';
import 'package:ostinato/app/design/ostinato_theme.dart';
import 'package:ostinato/app/opening_copy.dart';
import 'package:ostinato/app/ostinato_release_policy.dart';
import 'package:ostinato/app/piano/piano_tuning.dart';
import 'package:ostinato/app/piano/piano_tuning_controller.dart';
import 'package:ostinato/app/piano/piano_copy.dart';
import 'package:ostinato/app/piano/piano_tuning_screen.dart';
import 'package:ostinato/app/practice/loop/practice_judge.dart';
import 'package:ostinato/app/practice/loop/practice_marks.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';
import 'package:ostinato/app/practice/loop/reference_listen.dart';
import 'package:ostinato/app/practice/loop/rust_first_judge.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';
import 'package:ostinato/app/progress_export.dart';
import 'package:ostinato/app/screens/settings_screen.dart';
import 'package:ostinato/app/tuner/tuner_analysis.dart';
import 'package:ostinato/app/tuner/tuner_controller.dart';
import 'package:ostinato_audio/ostinato_audio.dart';
import 'package:permission_handler/permission_handler.dart';

import 'support/fake_practice_audio_port.dart';
import 'support/piano_rig.dart';
import 'support/piano_tuning_rig.dart';

final class _BrokenStore implements SetupProfileStore {
  @override
  Future<SetupProfile> load() async => throw const FileSystemException('no');
  @override
  Future<SetupProfile> update(
    SetupProfile Function(SetupProfile) change,
  ) async => throw const FileSystemException('no');
}

/// A phone output that notes what it was given and when it was let go.
final class _Port implements ReferencePlaybackPort {
  final _lease = PracticeAudioLease(port: FakePracticeAudioPort());
  int samples = 0;
  int released = 0;

  /// Holds the letting go until the test says so.
  Completer<void>? hold;

  /// Asked at the moment the sound is let go.
  bool Function()? microphoneOpen;
  bool? openAtRelease;

  @override
  Future<String?> stage(Float32List samples, int sampleRate) async {
    this.samples = samples.length;
    return 'row';
  }

  @override
  Future<PracticeAudioTicket?> open(String assetId) async {
    final got = await _lease.acquire(
      PracticeAudioSide.output,
      context: _lease.captureContext(),
      assetId: assetId,
    );
    return got.ticket;
  }

  @override
  Future<void> release(PracticeAudioTicket ticket) async {
    released++;
    openAtRelease ??= microphoneOpen?.call();
    await hold?.future;
    await _lease.release(ticket);
  }
}

void main() {
  test('the limits of the document are the limits of the code', () {
    expect(kPianoTuningKeys, [69, 60, 48]);
    expect(
      (kPianoSteadyCents, kPianoKeysAgreeCents, kPianoMaxOffsetCents),
      (3, 20, 40),
    );
  });

  group('three keys, one value', () {
    PianoTuningResult? made(List<double> keys) =>
        combinePianoTuning(keys, at: tuningDay);

    test('the middle one is kept, not the mean', () {
      final kept = made([-12, -8, -20])! as PianoTuningKept;
      expect(kept.tuning.cents, -12);
      expect(kept.tuning.shownCents, -12);
    });

    test('keys that disagree or a piano too far off give no value', () {
      expect(made([0, 10, 20]), isA<PianoTuningKept>());
      expect(made([0, 10, 20.1]), isA<PianoTuningUneven>());
      expect(made([40, 40, 40]), isA<PianoTuningKept>());
      expect(made([40.1, 40.1, 41]), isA<PianoTuningTooFar>());
      expect(made([-40.1, -41, -40.1]), isA<PianoTuningTooFar>());
      expect(made([1, 2]), isNull);
    });

    test('a stored value is made again from its keys', () {
      final json = jsonDecode(jsonEncode(measuredTuning(-14).toJson())) as Map;
      final back = PianoTuning.tryParse(json)!;
      expect((back.cents, back.measuredAt), (-14, tuningDay));
      // Whatever stands beside the keys, no larger offset comes in.
      expect(PianoTuning.tryParse({...json, 'cents': 300})!.cents, -14);
      for (final bad in [
        null,
        'x',
        {
          ...json,
          'keyCents': [90, 90, 90],
        },
        {
          ...json,
          'keyCents': [0, 0],
        },
        {
          ...json,
          'keyCents': [0, 'a', 0],
        },
        {...json, 'measuredAt': 'yesterday'},
      ]) {
        expect(PianoTuning.tryParse(bad), isNull, reason: '$bad');
      }
    });
  });

  group('one key', () {
    test('two steady looks in a row; an unsure one starts again', () {
      final run = PianoTuningRun();
      expect(run.key, 69);
      expect(run.add(keyHeard(69, 10)), PianoTuningStep.steadying);
      expect(
        run.add(keyHeard(69, 10, confident: false)),
        PianoTuningStep.unsure,
      );
      expect(run.add(keyHeard(69, 10)), PianoTuningStep.steadying);
      expect(run.add(keyHeard(69, 14)), PianoTuningStep.steadying);
      expect(run.add(keyHeard(69, 12)), PianoTuningStep.accepted);
      expect(run.keyCents.single, closeTo(13, .01));
      expect(run.key, 60);
    });

    test('another key is named; the key before may still ring', () {
      final run = PianoTuningRun();
      expect(run.add(keyHeard(71, 0)), PianoTuningStep.otherKey);
      expect(run.add(keyHeard(57, 0)), PianoTuningStep.otherKey);
      run
        ..add(keyHeard(69, 0))
        ..add(keyHeard(69, 0));
      expect(run.add(keyHeard(69, 0)), PianoTuningStep.waiting);
      // Held on, its attack leaves the buffer: still nothing went wrong.
      expect(
        run.add(keyHeard(69, 0, confident: false)),
        PianoTuningStep.waiting,
      );
      // It rings into the next one: those two looks are not in a row.
      expect(run.add(keyHeard(60, 0)), PianoTuningStep.steadying);
      expect(run.add(keyHeard(69, 0)), PianoTuningStep.waiting);
      expect(run.add(keyHeard(60, 0)), PianoTuningStep.steadying);
      expect(run.add(keyHeard(48, 0)), PianoTuningStep.otherKey);
      expect(
        run.add(keyHeard(60, 0, confident: false)),
        PianoTuningStep.unsure,
      );
      expect(run.keyCents, hasLength(1));
    });

    test('silence waits; a sound without a pitch is not sure', () {
      final run = PianoTuningRun();
      expect(run.add(nothingHeard), PianoTuningStep.waiting);
      expect(
        run.add(const TunerAnalysis.refused(TunerRefusal.insufficientSamples)),
        PianoTuningStep.waiting,
      );
      final noPitch = TunerRefusal.values.firstWhere(
        (r) =>
            r != TunerRefusal.tooQuiet && r != TunerRefusal.insufficientSamples,
      );
      expect(run.add(TunerAnalysis.refused(noPitch)), PianoTuningStep.unsure);
    });
  });

  group('the check', () {
    test('three keys: one value on the phone, microphone shut', () async {
      final check = TuningCheckRig();
      await check.controller.load();
      expect(check.controller.saved, isNull);
      await check.controller.start();
      await check.room();
      await check.looks(threeKeys(-12, -10, -15));
      expect(check.kept!.cents, closeTo(-12, .01));
      expect(check.kept!.measuredAt, tuningDay);
      expect(check.controller.result, isA<PianoTuningKept>());
      expect(check.controller.active, isFalse);
      expect(check.source.isRunning, isFalse);
      await check.controller.delete();
      expect((check.kept, check.controller.result), (null, null));
      await check.close();
    });

    test('stopped half way: the older value stays', () async {
      final check = TuningCheckRig();
      await check.store.update((p) => p.withPianoTuning(measuredTuning(5)));
      await check.controller.load();
      await check.controller.start();
      await check.room();
      await check.looks(threeKeys(-12, -10, -15).take(3).toList());
      await check.controller.stop();
      expect(check.kept!.cents, 5);
      expect(check.controller.result, isNull);
      await check.close();
    });

    test('an uneven piano has no offset: the older value goes', () async {
      final check = TuningCheckRig();
      await check.store.update((p) => p.withPianoTuning(measuredTuning(5)));
      await check.controller.start();
      await check.room();
      await check.looks(threeKeys(0, 5, 30));
      expect(check.controller.result, isA<PianoTuningUneven>());
      expect(check.kept, isNull);
      await check.close();
    });

    test('nothing heard for a while is said', () async {
      final check = TuningCheckRig();
      await check.controller.start();
      await check.room();
      await check.looks(
        List.filled(PianoTuningController.quietLooks - 1, nothingHeard),
      );
      expect(check.controller.step, PianoTuningStep.waiting);
      await check.looks([nothingHeard]);
      expect(check.controller.step, PianoTuningStep.unsure);
      await check.close();
    });

    test('a slow phone still gets its two looks at one held key', () async {
      final check = TuningCheckRig();
      await check.controller.start();
      await check.room();
      await check.looks(List.filled(20, nothingHeard));
      expect(check.longestLook, 3 * TunerController.sampleRate);
      // A look reads to the end of it, so the second one confirms the first
      // with sound the first had not heard.
      expect(
        kPianoTunerProfile.skipAfterAttackMs + kPianoTunerProfile.maxSegmentMs,
        greaterThanOrEqualTo(kPianoTuningBufferMs),
      );
      await check.close();

      final lead = tuningRate * 8 ~/ 10;
      final key = SyntheticString.pluck(
        f0Hz: keyHz(69, 7),
        sampleRate: tuningRate,
        seconds: 4.5,
        inharmonicityB: 6e-4,
        fundamentalDecaySeconds: 2.2,
        peak: .3,
      );
      final heard = Float64List(lead + key.length)..setAll(lead, key);
      // One look in 0.7 s, wherever the first one falls.
      for (final firstMs in [1500, 1700, 1900, 2100]) {
        final run = PianoTuningRun(keys: const [69]);
        for (var ms = firstMs; !run.complete; ms += 700) {
          final end = ms * tuningRate ~/ 1000;
          if (end > heard.length) break;
          final start = end - kPianoTuningBufferMs * tuningRate ~/ 1000;
          run.add(
            analyzeTunerBuffer(
              heard.sublist(math.max(0, start), end),
              sampleRate: tuningRate,
              profile: kPianoTunerProfile,
              roomFloorDb: -90,
            ),
          );
        }
        expect(run.keyCents, [closeTo(7, 5)], reason: 'first at $firstMs ms');
      }
    });

    test('a phone that cannot save says so', () async {
      final check = TuningCheckRig(store: _BrokenStore());
      await check.controller.load();
      expect((check.controller.loaded, check.controller.saved), (true, null));
      await check.controller.start();
      await check.room();
      await check.looks(threeKeys(0, 0, 0));
      expect(check.controller.saveFailed, isTrue);
      await check.close();
    });
  });

  group('on the phone', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('o2164t'));
    tearDown(() => dir.deleteSync(recursive: true));
    Future<Directory> root() async => dir;
    FileSetupProfileStore store() =>
        FileSetupProfileStore(directoryProvider: root);

    test('kept with the setup, in the copy, gone with the reset', () async {
      await store().update((p) => p.withPianoTuning(measuredTuning(-14)));
      expect((await store().load()).pianoTuning!.cents, -14);

      final made = await ProgressExport.collect(
        null,
        directoryProvider: root,
        now: () => tuningDay,
      );
      expect(made.isEmpty, isFalse);
      final text = made.encode();
      expect((jsonDecode(text) as Map)['pianoTuning'], {
        'cents': -14,
        'keyCents': [-14, -14, -14],
        'measuredAt': '2026-12-26T09:00:00.000Z',
      });
      expect(ProgressExport.decode(text).pianoTuning!.cents, -14);

      await ProgressResetSettingCard.resetDevice(null, directoryProvider: root);
      expect((await store().load()).pianoTuning, isNull);
      expect(
        (await ProgressExport.collect(
          null,
          directoryProvider: root,
          now: () => tuningDay,
        )).encode(),
        isNot(contains('pianoTuning')),
      );
    });

    test('nothing measured: the reset writes no file', () async {
      await store().forgetPianoTuning();
      expect(dir.listSync(recursive: true).whereType<File>(), isEmpty);
    });
  });

  test('the reset and the copy name it only while the course is open', () {
    expect(OpeningCopy.resetPianoToo(piano: true), PianoTuningCopy.resetToo);
    expect(OpeningCopy.copyPianoToo(piano: true), PianoTuningCopy.copyToo);
    expect(OpeningCopy.resetPianoToo(piano: false), isNull);
    expect(OpeningCopy.copyPianoToo(piano: false), isNull);
    expect(OpeningCopy.resetPianoToo() == null, !ostinatoPianoAvailable);
  });

  group('the judge is moved, not made milder', () {
    /// .4 s of room, then one string.
    Float64List sound(double cents) {
      final rng = math.Random(3);
      final out = Float64List((1.4 * tuningRate).round());
      for (var i = 0; i < out.length; i++) {
        out[i] = (rng.nextDouble() * 2 - 1) * .002;
      }
      final string = SyntheticString.pluck(
        f0Hz: keyHz(60, cents),
        sampleRate: tuningRate,
        seconds: .9,
        seed: 3,
      );
      final at = .4 * tuningRate ~/ 1;
      for (var i = 0; i < string.length && at + i < out.length; i++) {
        out[at + i] += string[i];
      }
      return out;
    }

    NoteJudgeRequest asked(double cents, double offset) => NoteJudgeRequest(
      samples: sound(cents),
      sampleRate: tuningRate,
      kind: PracticeEventKind.pitch,
      expectedMidi: 60,
      expectedIndex: 400 * tuningRate ~/ 1000,
      searchFrom: 240 * tuningRate ~/ 1000,
      searchTo: 660 * tuningRate ~/ 1000,
      analysisMs: 320,
      roomFloorDb: -54,
      playback: false,
      config: JudgeConfig(tuningOffsetCents: offset),
    );
    PracticeMark mark(double cents, double offset) =>
        judgeNote(asked(cents, offset)).mark;

    test('the right key of a piano that is off is right', () {
      for (final offset in [-40.0, -20.0, 20.0, 40.0]) {
        expect(mark(offset, offset), PracticeMark.correct, reason: '$offset');
      }
    });

    test('what the offset gives on one side it takes on the other', () {
      // 45 cents flat passes on a piano at standard pitch, not on one that
      // is 40 cents sharp.
      expect(mark(-45, 0), PracticeMark.correct);
      expect(mark(-45, 40), isNot(PracticeMark.correct));
      expect(mark(45, -40), isNot(PracticeMark.correct));
    });

    test('the key beside it stays another key at the largest offset', () {
      for (final offset in [-40.0, 40.0]) {
        for (final step in [-100.0, 100.0]) {
          expect(
            mark(offset + step, offset),
            isNot(PracticeMark.correct),
            reason: '$offset $step',
          );
        }
      }
    });

    test('the Rust judge is not asked about such a piano', () async {
      const dart = NoteJudgement(PracticeMark.correct, attackIndex: 2);
      final judge = RustFirstJudge(
        rust: (_) => fail('Rust knows standard pitch only'),
        dart: (_) async => dart,
      );
      expect(await judge.analyze(asked(0, 12)), same(dart));
      expect((judge.closed, judge.fallbacks), (false, 0));
    });
  });

  group('the page', () {
    setUp(() {
      MicPermissionGate.resetForTest();
      MicPermissionGate.status = () async => PermissionStatus.granted;
    });
    tearDown(MicPermissionGate.resetForTest);

    Finder key(String k) => find.byKey(Key('piano-tuning-$k'));
    String text(WidgetTester t, String k) => t.widget<Text>(key(k)).data!;

    Future<void> open(
      WidgetTester t,
      TuningCheckRig check, {
      ReferencePlaybackPort? Function(BuildContext)? port,
      Future<bool> Function()? settings,
    }) async {
      t.view.physicalSize = const Size(420, 2400);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          theme: ostinatoTheme(),
          home: PianoTuningScreen(
            lesson: pianoLesson('pno-s1-m01-06'),
            controller: check.controller,
            port: port ?? (_) => null,
            openSettings: settings ?? () async => true,
          ),
        ),
      );
      await t.pump();
    }

    Future<void> close(WidgetTester t, TuningCheckRig check) async {
      await t.pumpWidget(const SizedBox());
      await t.pump();
      await t.runAsync(check.close);
    }

    testWidgets('measured, shown, measured again, deleted', (t) async {
      final check = TuningCheckRig();
      await open(t, check);
      expect(find.text(PianoTuningCopy.none.$1), findsOneWidget);
      await t.tap(key('start'));
      await t.pump();
      expect(text(t, 'ask'), PianoTuningCopy.quiet.$1);
      await check.room(t);
      expect(text(t, 'ask'), 'Play A4 and hold it down');
      expect(text(t, 'step'), PianoTuningCopy.listening.$1);
      expect(find.byKey(const Key('reference-listen')), findsNothing);
      await check.looks([keyHeard(71, 0)], t);
      expect(text(t, 'step'), startsWith('That was a different note.'));
      await check.looks([keyHeard(69, -12)], t);
      expect(text(t, 'step'), PianoTuningCopy.steadying.$1);
      await check.looks([keyHeard(69, -12, confident: false)], t);
      expect(text(t, 'step'), PianoTuningCopy.unsure.$1);
      await check.looks(threeKeys(-12, -10, -15), t);
      expect(text(t, 'result'), PianoTuningCopy.kept.$1);
      expect(text(t, 'value'), startsWith('Your piano: −12 cents'));
      expect(text(t, 'key-2'), 'C3: −15 cents');
      expect(find.text(PianoTuningCopy.again.$1), findsOneWidget);
      await t.tap(key('delete'));
      await t.pump();
      await t.pump();
      expect((check.kept, key('value').evaluate().length), (null, 0));
      expect(key('result'), findsNothing);
      await close(t, check);
    });

    testWidgets('too far off: said with the limit, nothing kept', (t) async {
      final check = TuningCheckRig();
      await open(t, check);
      await t.tap(key('start'));
      await check.room(t);
      await check.looks(threeKeys(45, 46, 44), t);
      expect(text(t, 'result'), contains('more than 40 cents'));
      expect(check.kept, isNull);
      await close(t, check);
    });

    testWidgets('stop, and the app going away, shut the microphone', (t) async {
      final check = TuningCheckRig();
      await open(t, check);
      await t.tap(key('start'));
      await check.room(t);
      expect(check.controller.active, isTrue);
      await t.tap(key('stop'));
      await t.pump();
      await t.pump();
      expect(check.controller.active, isFalse);
      await t.tap(key('start'));
      await check.room(t);
      expect(check.controller.active, isTrue);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await t.pump();
      await t.pump();
      expect(check.controller.active, isFalse);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pump();
      await close(t, check);
    });

    testWidgets('the microphone is lost on the way: said, not saved', (
      t,
    ) async {
      final check = TuningCheckRig();
      await open(t, check);
      await t.tap(key('start'));
      await check.room(t);
      await check.looks(threeKeys(-12, -10, -15).take(2).toList(), t);
      // The input stops by itself, as it does behind the control panel.
      await check.loseMicrophone(t);
      expect(check.controller.active, isFalse);
      expect(text(t, 'failure'), PianoTuningCopy.stopped.$1);
      expect(check.kept, isNull);
      await t.tap(key('start'));
      await t.pump();
      expect(key('failure'), findsNothing);
      await close(t, check);
    });

    testWidgets('not saved: said, and the reason beside it', (t) async {
      final store = HeldProfileStore()..failWrites = true;
      final check = TuningCheckRig(store: store);
      await open(t, check);
      await t.tap(key('start'));
      await check.room(t);
      await check.looks(threeKeys(0, 0, 0), t);
      expect(text(t, 'save-failed'), PianoTuningCopy.saveFailed.$1);
      expect(key('result'), findsNothing);
      await t.tap(key('start'));
      await check.room(t);
      await check.looks(threeKeys(0, 5, 30), t);
      expect(text(t, 'save-failed'), PianoTuningCopy.saveFailed.$1);
      expect(text(t, 'result'), PianoTuningCopy.uneven.$1);
      await close(t, check);
    });

    testWidgets('not saved beside an older value: that one is still there', (
      t,
    ) async {
      final store = HeldProfileStore(measuredTuning(5))..failWrites = true;
      final check = TuningCheckRig(store: store);
      await open(t, check);
      await t.tap(key('start'));
      await check.room(t);
      await check.looks(threeKeys(0, 5, 30), t);
      expect(text(t, 'save-failed'), PianoTuningCopy.saveFailed.$1);
      expect(text(t, 'value'), startsWith('Your piano: +5 cents'));
      expect(key('result'), findsNothing);
      await close(t, check);
    });

    testWidgets('"saved" is said when it is; deleting comes first', (t) async {
      final store = HeldProfileStore(measuredTuning(5));
      final check = TuningCheckRig(store: store);
      await open(t, check);
      await t.tap(key('start'));
      await check.room(t);
      store.hold = Completer<void>();
      await check.looks(threeKeys(0, 0, 0), t);
      expect(key('result'), findsNothing);
      store.hold!.complete();
      await t.pump();
      await t.pump();
      expect(text(t, 'result'), PianoTuningCopy.kept.$1);

      await t.tap(key('start'));
      await check.room(t);
      store
        ..hold = Completer<void>()
        ..failWrites = true;
      await check.looks(threeKeys(9, 9, 9), t);
      store.failWrites = false;
      await t.tap(key('delete'));
      await t.pump();
      store.hold!.complete();
      await t.pump();
      await t.pump();
      expect(key('result'), findsNothing);
      expect(key('save-failed'), findsNothing);
      expect(key('failure'), findsNothing);
      expect(store.profile.pianoTuning, isNull);
      expect(find.text(PianoTuningCopy.none.$1), findsOneWidget);
      await close(t, check);
    });

    testWidgets('no microphone access: said, with the way to it', (t) async {
      var opened = 0;
      final check = TuningCheckRig();
      check.source
        ..permissionGranted = false
        ..permissionPermanentlyDenied = true;
      await open(
        t,
        check,
        settings: () async {
          opened++;
          return true;
        },
      );
      await t.tap(key('start'));
      await t.pump();
      await t.pump();
      expect(text(t, 'failure'), PianoTuningCopy.denied.$1);
      await t.tap(key('settings'));
      expect(opened, 1);
      await close(t, check);
    });

    testWidgets('the sound and the microphone take turns', (t) async {
      final check = TuningCheckRig();
      final port = _Port()..microphoneOpen = () => check.source.isRunning;
      await open(t, check, port: (_) => port);
      await t.runAsync(() async {
        await t.tap(find.byKey(const Key('reference-listen')));
        // Made in an isolate, outside the clock of the test.
        for (var i = 0; port.samples == 0 && i < 1000; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
      });
      for (var i = 0; i < 6; i++) {
        await t.pump();
      }
      expect(find.byKey(const Key('reference-stop')), findsOneWidget);
      expect(port.samples, greaterThan(9 * kReferenceSampleRate));
      port.hold = Completer<void>();
      await t.tap(key('start'));
      await t.pump();
      await t.pump();
      expect(check.source.isRunning, isFalse, reason: 'still sounding');
      port.hold!.complete();
      await t.pump();
      await t.pump();
      await check.room(t);
      expect((port.released, port.openAtRelease), (1, false));
      expect(check.source.isRunning, isTrue);
      expect(check.controller.active, isTrue);
      expect(find.byKey(const Key('reference-listen')), findsNothing);
      await close(t, check);
    });
  });
}
