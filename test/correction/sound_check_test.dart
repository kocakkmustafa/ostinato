import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/correction/sound_check.dart';
import 'package:ostinato/app/practice/setup/latency_calibration.dart';

void main() {
  test('no microphone permission stops the check and says nothing else', () {
    final check = SoundCheck.of(
      microphoneAllowed: false,
      floorDb: -20,
      route: CalibrationRoute.bluetooth,
    );
    expect(check.findings, [SoundFinding.microphoneNotAllowed]);
    expect(check.ready, isFalse);
  });

  test('a quiet room, a heard sound and wired headphones: ready', () {
    final check = SoundCheck.of(
      microphoneAllowed: true,
      floorDb: -70,
      heard: true,
      route: CalibrationRoute.wiredHeadset,
    );
    expect(check.findings, isEmpty);
    expect(check.ready, isTrue);
  });

  test('noise and route are hints that do not stop', () {
    final loud = SoundCheck.of(
      microphoneAllowed: true,
      floorDb: -30,
      heard: true,
      route: CalibrationRoute.speaker,
    );
    expect(loud.findings, [SoundFinding.roomLoud, SoundFinding.noHeadphones]);
    expect(loud.ready, isTrue);
    final some = SoundCheck.of(
      microphoneAllowed: true,
      floorDb: -50,
      heard: true,
      route: CalibrationRoute.bluetooth,
    );
    expect(some.findings, [
      SoundFinding.roomSomeNoise,
      SoundFinding.bluetoothAudio,
    ]);
  });

  test('nothing heard stops; not measured yet is not ready', () {
    final silent = SoundCheck.of(
      microphoneAllowed: true,
      floorDb: -70,
      heard: false,
    );
    expect(silent.findings, [SoundFinding.nothingHeard]);
    expect(silent.ready, isFalse);
    expect(SoundCheck.of(microphoneAllowed: true).ready, isFalse);
  });

  test('offered until it passed once', () {
    expect(SoundCheck.due(passedBefore: false), isTrue);
    expect(SoundCheck.due(passedBefore: true), isFalse);
  });
}
