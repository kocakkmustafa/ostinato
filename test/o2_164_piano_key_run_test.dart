// O2-164: a line played on a keyboard without hardware, judged by the real
// Rust judge.
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/midi/keyboard_offset.dart';
import 'package:ostinato/app/piano/piano_key_run.dart';
import 'package:ostinato/app/practice/setup/latency_calibration.dart';
import 'package:ostinato/src/rust/api.dart';
import 'package:ostinato/src/rust/frb_generated.dart';
import 'package:permission_handler/permission_handler.dart';

import 'support/piano_rig.dart';

// E4 F4 G4 F4 | E4 D4 C4:h
const _keys = [64, 65, 67, 65, 64, 62, 60];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadHostKeyJudge);
  tearDownAll(RustLib.dispose);

  late PianoRig rig;
  PianoKeyRun run() => rig.run;

  Future<void> begin({List<String> outputs = const ['Speaker']}) async {
    // Each rig puts away itself: a test may begin more than one.
    final mine = rig = PianoRig(pianoLesson('pno-s1-m02-02'), outputs: outputs);
    rig.phone.keyboard.start(#test);
    await pumpEventQueue();
    rig.phone.port.plug();
    addTearDown(() async {
      mine.run.dispose();
      await mine.audio?.dispose();
      mine.phone.keyboard.dispose();
    });
  }

  Future<void> hear(int us) async {
    rig.listenTo(us);
    await pumpEventQueue();
  }

  Future<void> startClick({int bpm = 60, int latencyUs = 0}) async {
    await run().start(rig.phone.keyboard.sources.value.first, bpm: bpm);
    rig.phone.channel.pushRouteChange('ios:BuiltInMic');
    await hear(100000);
    rig.phone.channel.pushMetronomeAnchor(PianoRig.anchorUs);
    await pumpEventQueue();
    expect(run().phase, PianoKeyPhase.running);
  }

  /// Plays the whole line; every key [lateUs] after its beat.
  Future<void> play({int lateUs = 0, List<int> keys = _keys}) async {
    for (final (i, key) in keys.indexed) {
      final at = rig.beatAt(i) + lateUs;
      rig.phone.port
        ..press(key, at)
        ..release(key, at + (i == 6 ? 1900000 : 900000));
    }
    await pumpEventQueue();
  }

  group('without the click', () {
    test('the line ends by itself, no microphone is opened', () async {
      await begin();
      await run().start(rig.phone.keyboard.sources.value.first);
      expect(run().phase, PianoKeyPhase.running);
      await play();
      expect(run().phase, PianoKeyPhase.finished);
      final r = run().result!;
      expect((r.hits, r.notes, r.extra), (7, 7, 0));
      expect((r.withClick, r.timingKnown), (false, false));
      expect((r.onTime, r.lengths, r.together), (null, null, null));
      expect(rig.phone.channel.sessionMode, isNull);
    });

    test('"I am done" judges what was played', () async {
      await begin();
      await run().start(rig.phone.keyboard.sources.value.first);
      await play(keys: const [64, 66, 67]);
      expect(run().phase, PianoKeyPhase.running);
      expect(run().live!.notes.first.status, KeyNoteStatus.hit);
      run().finish();
      final r = run().result!;
      expect((r.hits, r.notes, r.extra), (2, 7, 1));
    });

    test('nothing played, nothing told', () async {
      await begin();
      await run().start(rig.phone.keyboard.sources.value.first);
      run().finish();
      expect((run().phase, run().result), (PianoKeyPhase.idle, null));
    });

    test('keys that belong together are looked at', () async {
      rig = PianoRig(
        pianoLessonWith(right: 'C4/E4:h D4/F4:h', sequence: 'C4/E4:h D4/F4:h'),
      );
      rig.phone.keyboard.start(#test);
      await pumpEventQueue();
      rig.phone.port.plug();
      await pumpEventQueue();
      addTearDown(() {
        run().dispose();
        rig.phone.keyboard.dispose();
      });
      await run().start(rig.phone.keyboard.sources.value.first);
      rig.phone.port
        ..press(60, 1000000)
        ..press(64, 1010000)
        ..release(60, 1500000)
        ..release(64, 1500000)
        ..press(62, 2000000)
        ..press(65, 2400000)
        ..release(62, 2900000)
        ..release(65, 2900000);
      await pumpEventQueue();
      final r = run().result!;
      expect(r.hits, 4);
      expect(r.together, (right: 1, judged: 2));
    });
  });

  group('with the click', () {
    test('an unknown delay: keys are judged, early and late are not', () async {
      await begin();
      await startClick();
      expect(run().beat, -4);
      rig.phone.port.press(60, rig.beatAt(-2)); // Trying a key.
      await hear(rig.beatAt(-1) + 1000);
      expect(run().beat, -1);
      await play();
      await hear(rig.beatAt(8));
      expect(run().phase, PianoKeyPhase.running);
      await hear(rig.beatAt(9) + 100000);
      expect(run().phase, PianoKeyPhase.finished);
      final r = run().result!;
      expect((r.hits, r.notes, r.extra), (7, 7, 0));
      expect((r.withClick, r.timingKnown, r.onTime), (true, false, null));
      expect(r.lengths, (right: 7, judged: 7));
      await pumpEventQueue();
      expect(run().closing, isFalse);
      expect(rig.phone.channel.isRunning, isFalse);
    });

    test('a measured delay is taken off, then early and late count', () async {
      Future<PianoKeyResult> played({required int lateUs}) async {
        // A keyboard's clock never goes back, so each run has its own rig.
        await begin();
        final source = rig.phone.keyboard.sources.value.first;
        final key = keyboardOffsetKey(source, CalibrationRoute.speaker)!;
        await rig.phone.store.update(
          (p) => p.withKeyboardOffset(
            key,
            KeyboardOffset(
              offsetUs: 150000,
              spreadUs: 1000,
              taps: 8,
              measuredAt: DateTime.utc(2026, 12, 23),
            ),
          ),
        );
        await startClick();
        await play(lateUs: lateUs);
        await hear(rig.beatAt(9) + 500000);
        return run().result!;
      }

      expect((await played(lateUs: 150000)).onTime, (right: 7, judged: 7));
      final late = await played(lateUs: 370000); // 220 ms after the delay.
      expect(late.hits, 7);
      expect(late.onTime!.right, lessThan(7));
    });

    test('late by a delay nobody measured: the keys are still right', () async {
      for (final late in [-120000, 300000, 450000]) {
        await begin();
        await startClick();
        await play(lateUs: late);
        await hear(rig.beatAt(10));
        final r = run().result!;
        expect((r.hits, r.extra), (7, 0), reason: '$late');
        expect((r.timingKnown, r.onTime), (false, null));
        expect(r.lengths, (right: 7, judged: 7));
      }
      // A line begun a whole beat late is no delay of the phone.
      await begin();
      await startClick();
      await play(lateUs: 1000000);
      await hear(rig.beatAt(11));
      expect(run().result!.hits, lessThan(7));
    });

    test('the sound goes to headphones in the run: no result', () async {
      await begin();
      final source = rig.phone.keyboard.sources.value.first;
      final key = keyboardOffsetKey(source, CalibrationRoute.speaker)!;
      await rig.phone.store.update(
        (p) => p.withKeyboardOffset(
          key,
          KeyboardOffset(
            offsetUs: 150000,
            spreadUs: 1000,
            taps: 8,
            measuredAt: DateTime.utc(2026, 12, 23),
          ),
        ),
      );
      await startClick();
      await play(lateUs: 150000);
      rig.phone.environment.outputs = const ['BluetoothA2DPOutput'];
      await hear(rig.beatAt(9) + 300000);
      expect(run().failure, PianoKeyFailure.other);
      expect(run().result, isNull);
    });

    test('the two clocks drift apart: the run goes on', () async {
      await begin();
      await startClick();
      for (var i = 1; i <= 5; i++) {
        await hear(rig.beatAt(i));
        rig.phone.channel.pushMetronomeAnchor(PianoRig.anchorUs + i * 2000);
        await pumpEventQueue();
        expect(run().phase, PianoKeyPhase.running, reason: '$i');
      }
    });

    test('no microphone: the click cannot run and that is said', () async {
      await begin();
      rig.phone.microphone = PermissionStatus.denied;
      await run().start(rig.phone.keyboard.sources.value.first, bpm: 60);
      await pumpEventQueue();
      expect(run().failure, PianoKeyFailure.microphone);
      expect(run().result, isNull);
    });

    test('the click moves: in the count-in fine, later the end', () async {
      await begin();
      await startClick();
      rig.phone.channel.pushMetronomeAnchor(PianoRig.anchorUs + 40000);
      await pumpEventQueue();
      expect(run().phase, PianoKeyPhase.running);
      await hear(rig.beatAt(1));
      rig.phone.channel.pushMetronomeAnchor(PianoRig.anchorUs + 90000);
      await pumpEventQueue();
      expect(run().failure, PianoKeyFailure.other);
      expect(run().result, isNull);
    });
  });

  group('the keyboard goes away', () {
    test('pulled out: no result, and another keyboard is not used', () async {
      await begin();
      final source = rig.phone.keyboard.sources.value.first;
      rig.phone.port.appear('radio');
      await run().start(source);
      rig.phone.port.press(64, 1000000, id: 'radio'); // Not the chosen one.
      await pumpEventQueue();
      expect(run().live, isNull);
      rig.phone.port
        ..press(64, 2000000)
        ..pullCable(3000000);
      await pumpEventQueue();
      expect(run().failure, PianoKeyFailure.keyboardLost);
      expect((run().result, run().live), (null, null));
      // Not there: it does not start.
      await run().start(source);
      expect(run().phase, PianoKeyPhase.failed);
      expect(run().failure, PianoKeyFailure.keyboardLost);
    });

    test('gone before the next start: no old result is left', () async {
      await begin();
      final source = rig.phone.keyboard.sources.value.first;
      await run().start(source);
      await play();
      expect(run().result, isNotNull);
      rig.phone.port.pullCable(20000000);
      await pumpEventQueue();
      await run().start(source, bpm: 60);
      expect(run().failure, PianoKeyFailure.keyboardLost);
      expect((run().result, run().live), (null, null));
      expect(rig.phone.channel.sessionMode, isNull);
    });

    test('the app leaves: interrupted, not "disconnected"', () async {
      await begin();
      await run().start(rig.phone.keyboard.sources.value.first);
      rig.phone.port.leaveApp(1000);
      await pumpEventQueue();
      expect(run().failure, PianoKeyFailure.other);
    });
  });
}
