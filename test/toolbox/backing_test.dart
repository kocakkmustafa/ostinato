import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/drill/drill_sound.dart';
import 'package:ostinato/app/practice/setup/audio_environment.dart';
import 'package:ostinato/app/toolbox/backing_plan.dart';
import 'package:ostinato/app/toolbox/backing_rules.dart';

BackingLimit? _limit(
  String platform,
  List<String> outputs, {
  List<String> inputs = const [],
  bool wantsCheck = true,
}) => decideBacking(
  AudioEnvironment(
    platform: platform,
    outputPorts: outputs,
    inputPorts: inputs,
  ),
  wantsCheck: wantsCheck,
).limit;

void main() {
  test('only wired headphones let the app check over a backing', () {
    expect(_limit('ios', ['Headphones'], inputs: ['MicrophoneBuiltIn']), null);
    expect(_limit('android', ['TYPE_WIRED_HEADPHONES']), null);
    expect(_limit('android', ['TYPE_WIRED_HEADSET']), null);
  });

  test('anything the microphone might hear is not checked', () {
    const refused = {
      'ios': [
        'Speaker',
        'Receiver',
        'LineOut',
        'BluetoothA2DPOutput',
        'BluetoothHFP',
        'BluetoothLE',
        'USBAudio',
        'SomethingNew',
      ],
      'android': [
        'TYPE_BUILTIN_SPEAKER',
        'TYPE_BLUETOOTH_A2DP',
        'TYPE_BLE_SPEAKER',
        'TYPE_USB_HEADSET',
      ],
    };
    refused.forEach((platform, ports) {
      for (final port in ports) {
        expect(
          _limit(platform, [port]),
          BackingLimit.needsWiredHeadphones,
          reason: port,
        );
      }
    });
    expect(_limit('ios', []), BackingLimit.needsWiredHeadphones);
    expect(_limit('', ['Headphones']), BackingLimit.needsWiredHeadphones);
    expect(
      _limit('ios', ['Headphones', 'Speaker']),
      BackingLimit.needsWiredHeadphones,
    );
  });

  test('a Bluetooth microphone is not used to check', () {
    expect(
      _limit('ios', ['Headphones'], inputs: ['BluetoothHFP']),
      BackingLimit.bluetoothMicrophone,
    );
  });

  test('without a check the backing asks for nothing', () {
    final decision = decideBacking(AudioEnvironment.unknown, wantsCheck: false);
    expect(decision.limit, BackingLimit.checkNotAsked);
    expect(decision.checksPlayer, isFalse);
  });

  test('count-in, then bass on 1 and 3 and the chord on 2 and 4', () {
    final sound = backingSound(['C', 'G7'], bpm: 60);
    final clicks = sound.notes.where((n) => n.timbre == DrillTimbre.click);
    expect(clicks.map((n) => n.at), [0, 1, 2, 3]);
    List<double> midisAt(double at) => [
      for (final n in sound.notes)
        if (n.at == at && n.timbre != DrillTimbre.click) n.midi,
    ]..sort();
    expect(midisAt(4), [36]);
    expect(midisAt(5), [55, 60, 64]);
    expect(midisAt(6), [36]);
    expect(midisAt(8), [43]);
    expect(midisAt(9), [55, 59, 62, 65]);
    expect(sound.notes.last.at, 11);
    expect(backingSound(['C'], bpm: 120, countIn: false).notes.first.at, 0);
  });

  test('the round renders, inside the level the drills keep', () {
    final pcm = renderDrillSound(
      backingSound(['Am', 'Fmaj7', 'C', 'Dm7'], bpm: 200),
      sampleRate: 44100,
    );
    expect(pcm.length, greaterThan(44100));
    expect(pcm.every((v) => v.abs() <= .8001), isTrue);
  });

  test('values outside the limits are refused', () {
    expect(() => backingSound([], bpm: 90), throwsRangeError);
    expect(
      () => backingSound(List.filled(backingMaxBars + 1, 'C'), bpm: 90),
      throwsRangeError,
    );
    expect(() => backingSound(['C'], bpm: 39), throwsRangeError);
    expect(() => backingSound(['C'], bpm: 201), throwsRangeError);
    expect(() => backingSound(['H'], bpm: 90), throwsFormatException);
  });
}
