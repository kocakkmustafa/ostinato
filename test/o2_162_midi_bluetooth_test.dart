import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/midi/bluetooth_pairing.dart';
import 'package:ostinato/app/midi/keyboard_offset.dart';
import 'package:ostinato/app/midi/keyboard_offset_controller.dart';
import 'package:ostinato/app/midi/midi_bluetooth_port.dart';
import 'package:ostinato/app/midi/midi_event.dart';
import 'package:ostinato/app/midi/midi_input_port.dart';
import 'package:ostinato/app/midi/midi_keyboard.dart';
import 'package:ostinato/app/midi/midi_keyboard_host.dart';
import 'package:ostinato/app/ostinato_release_policy.dart';
import 'package:ostinato/app/practice/setup/latency_calibration.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';
import 'package:permission_handler/permission_handler.dart';

import 'support/fake_midi_bluetooth.dart';
import 'support/fake_midi_keyboard.dart';

/// O2-162: a keyboard over Bluetooth. Every radio here is a stand-in.
const _radio = MidiSource(id: 'a', name: 'Radio keys', bluetooth: true);
final _at = DateTime.utc(2026, 12, 23);

KeyboardOffset _offset(int us) =>
    KeyboardOffset(offsetUs: us, spreadUs: 9000, taps: 8, measuredAt: _at);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the switch', () {
    test('ships closed', () {
      expect(ostinatoMidiBluetoothAvailable, isFalse);
    });

    testWidgets('no Bluetooth part while either switch is closed', (t) async {
      final port = FakeMidiBluetooth();
      for (final (available, bluetooth, expected) in [
        (true, null, isNull),
        (false, port, isNull),
        (true, port, same(port)),
      ]) {
        MidiBluetoothPort? seen;
        await t.pumpWidget(
          MidiKeyboardHost(
            key: UniqueKey(),
            available: available,
            port: FakeMidiKeyboard(),
            bluetooth: bluetooth,
            child: Builder(
              builder: (context) {
                seen = MidiKeyboardHost.bluetoothOf(context);
                return const SizedBox();
              },
            ),
          ),
        );
        expect(seen, expected);
      }
      expect(port.calls, isEmpty);
    });

    testWidgets('the phone is told whether Bluetooth keyboards count', (
      t,
    ) async {
      final arguments = <Object?>[];
      t.binding.defaultBinaryMessenger.setMockStreamHandler(
        PlatformMidiInputPort.channel,
        MockStreamHandler.inline(
          onListen: (argument, _) => arguments.add(argument),
        ),
      );
      for (final port in const [
        PlatformMidiInputPort(),
        PlatformMidiInputPort(bluetooth: true),
      ]) {
        final keyboard = MidiKeyboard(port)..start(t);
        await t.pump();
        keyboard.dispose();
        await t.pump();
      }
      expect(arguments, [
        {'bluetooth': false},
        {'bluetooth': true},
      ]);
      final wire = midiInputEventFromWire(const {
        'type': 'connected',
        'id': 'a',
        'name': 'Radio keys',
        'bluetooth': true,
      });
      expect((wire as MidiSourceConnected).source, _radio);
    });

    test('Android declares its permissions only behind the switch', () {
      const overlay = 'android/app/src/bluetoothMidi/AndroidManifest.xml';
      final added = File(overlay).readAsStringSync();
      final named = RegExp(
        r'<uses-permission[^>]*android:name="([^"]+)"',
      ).allMatches(added).map((m) => m[1]);
      expect(named, [
        'android.permission.BLUETOOTH',
        'android.permission.BLUETOOTH_CONNECT',
      ]);
      expect(added, contains('android:maxSdkVersion="30"'));
      expect(added, isNot(contains('android:required="true"')));
      for (final flavor in ['main', 'debug', 'profile']) {
        expect(
          File(
            'android/app/src/$flavor/AndroidManifest.xml',
          ).readAsStringSync(),
          isNot(contains('permission.BLUETOOTH')),
        );
      }
      final gradle = File('android/app/build.gradle.kts').readAsStringSync();
      expect(gradle, contains('ostinatoMidiBluetoothAvailable = (true|false)'));
      expect('src/bluetoothMidi/'.allMatches(gradle), hasLength(1));
    });

    test('iOS gives its reason in all 14 languages', () {
      const key = 'NSBluetoothAlwaysUsageDescription';
      expect(
        File('ios/Runner/Info.plist').readAsStringSync(),
        contains('<key>$key</key>'),
      );
      final reasons = {
        for (final dir in Directory('ios/Runner').listSync())
          if (File('${dir.path}/InfoPlist.strings').existsSync())
            RegExp('"$key" = "(.+)";').firstMatch(
              File('${dir.path}/InfoPlist.strings').readAsStringSync(),
            )![1],
      };
      expect(reasons, hasLength(14));
    });
  });

  group('the platform port', () {
    late List<String> calls;
    late Map<String, List<Object?>> answers;
    var permission = PermissionStatus.granted;
    var asked = 0;
    final port = PlatformMidiBluetoothPort(
      requestConnectPermission: () async {
        asked++;
        return permission;
      },
    );

    setUp(() {
      calls = [];
      answers = {};
      asked = 0;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(PlatformMidiBluetoothPort.channel, (
            call,
          ) async {
            calls.add(call.method);
            return answers[call.method]?.removeAt(0);
          });
    });

    test('every answer of the phone is a state', () async {
      for (final (answer, state) in [
        ('ready', MidiBluetoothAccess.ready),
        ('off', MidiBluetoothAccess.off),
        ('blocked', MidiBluetoothAccess.blocked),
        ('denied', MidiBluetoothAccess.denied),
        ('unsupported', MidiBluetoothAccess.unsupported),
        ('something new', MidiBluetoothAccess.unsupported),
        (null, MidiBluetoothAccess.unsupported),
      ]) {
        answers['requestAccess'] = [answer];
        expect(await port.requestAccess(), state, reason: '$answer');
      }
      expect(asked, 0, reason: 'iOS and older Androids need no request');
    });

    test('Android 12: asked once, refused and refused for good', () async {
      for (final (status, state) in [
        (PermissionStatus.denied, MidiBluetoothAccess.denied),
        (PermissionStatus.permanentlyDenied, MidiBluetoothAccess.blocked),
        (PermissionStatus.restricted, MidiBluetoothAccess.blocked),
        (PermissionStatus.granted, MidiBluetoothAccess.off),
      ]) {
        permission = status;
        answers['requestAccess'] = ['needsPermission', 'off'];
        expect(await port.requestAccess(), state, reason: '$status');
      }
      expect(asked, 4);
    });

    test('the other calls', () async {
      answers['choose'] = [true, null];
      answers['pairedCount'] = [2, null];
      expect(await port.choose(), isTrue);
      expect(await port.choose(), isFalse);
      expect(await port.pairedCount(), 2);
      expect(await port.pairedCount(), 0);
      await port.cancelChoose();
      await port.forgetPaired();
      expect(calls.sublist(4), ['cancelChoose', 'forgetPaired']);
    });
  });

  group('pairing', () {
    late FakeMidiKeyboard fake;
    late MidiKeyboard keyboard;
    late FakeMidiBluetooth bluetooth;
    late BluetoothPairing pairing;

    setUp(() {
      fake = FakeMidiKeyboard();
      keyboard = MidiKeyboard(fake)..start(#test);
      bluetooth = FakeMidiBluetooth();
      pairing = BluetoothPairing(bluetooth, keyboard);
    });

    void finish() {
      pairing.dispose();
      keyboard.dispose();
    }

    testWidgets('nothing is asked before the tap', (t) async {
      fake
        ..plug()
        ..appear('b');
      await t.pump(const Duration(minutes: 5));
      expect(bluetooth.calls, isEmpty);
      expect(pairing.step, BluetoothPairingStep.idle);
      finish();
    });

    testWidgets('tap, list, keyboard', (t) async {
      final steps = <BluetoothPairingStep>[];
      pairing.addListener(() => steps.add(pairing.step));
      unawaited(pairing.connect());
      unawaited(pairing.connect()); // A second tap is the same tap.
      await t.pump();
      expect(bluetooth.calls, ['requestAccess', 'choose']);
      bluetooth.list!.complete(true);
      await t.pump();
      expect(pairing.step, BluetoothPairingStep.connecting);
      fake.plug(); // A cable is not what was asked for.
      expect(pairing.busy, isTrue);
      fake.appear('b');
      expect(steps, [
        BluetoothPairingStep.choosing,
        BluetoothPairingStep.connecting,
        BluetoothPairingStep.idle,
      ]);
      await t.pump(BluetoothPairing.connectLimit);
      expect(pairing.step, BluetoothPairingStep.idle);
      finish();
    });

    testWidgets('every refusal is a state and can be tried again', (t) async {
      for (final (access, step) in [
        (MidiBluetoothAccess.denied, BluetoothPairingStep.denied),
        (MidiBluetoothAccess.blocked, BluetoothPairingStep.blocked),
        (MidiBluetoothAccess.off, BluetoothPairingStep.off),
        (MidiBluetoothAccess.unsupported, BluetoothPairingStep.unsupported),
      ]) {
        bluetooth
          ..access = access
          ..calls.clear();
        await pairing.connect();
        expect(pairing.step, step);
        expect(pairing.busy, isFalse);
        expect(bluetooth.calls, ['requestAccess'], reason: 'no list');
      }
      finish();
    });

    testWidgets('closed list, no answer and a fault end without a keyboard', (
      t,
    ) async {
      unawaited(pairing.connect());
      await t.pump();
      bluetooth.list!.complete(false);
      await t.pump();
      expect(pairing.step, BluetoothPairingStep.notConnected);

      unawaited(pairing.connect());
      await t.pump();
      bluetooth.list!.complete(true);
      await t.pump(BluetoothPairing.connectLimit);
      expect(pairing.step, BluetoothPairingStep.notConnected);

      bluetooth.broken = true;
      await pairing.connect();
      expect(pairing.step, BluetoothPairingStep.notConnected);
      finish();
    });

    testWidgets('with one connected: only another one counts as new', (
      t,
    ) async {
      fake.appear('b');
      unawaited(pairing.connect());
      await t.pump();
      // The app was away for a moment: the same keyboard with a new id.
      fake
        ..leaveApp(5)
        ..returnToApp()
        ..appear('c');
      fake.appear('d'); // The same model once more.
      expect(pairing.step, BluetoothPairingStep.choosing);
      bluetooth.list!.complete(true);
      await t.pump();
      expect(pairing.step, BluetoothPairingStep.idle);

      unawaited(pairing.connect());
      await t.pump();
      bluetooth.list!.complete(false);
      await t.pump();
      expect(
        pairing.step,
        BluetoothPairingStep.idle,
        reason: 'one is there: nothing is missing',
      );
      finish();
    });

    testWidgets('while connecting: the same one with a new id is not new', (
      t,
    ) async {
      fake.appear('b');
      unawaited(pairing.connect());
      await t.pump();
      bluetooth.list!.complete(true);
      await t.pump();
      fake
        ..leaveApp(5)
        ..returnToApp()
        ..appear('c');
      expect(pairing.step, BluetoothPairingStep.connecting);
      fake.appear('d');
      expect(pairing.step, BluetoothPairingStep.idle);
      finish();
    });

    testWidgets('one that drops and comes back takes the message away', (
      t,
    ) async {
      fake.appear('b');
      unawaited(pairing.connect());
      await t.pump();
      fake.pullCable(5, 'b');
      bluetooth.list!.complete(false);
      await t.pump();
      expect(pairing.step, BluetoothPairingStep.notConnected);
      fake.appear('b');
      expect(pairing.step, BluetoothPairingStep.idle);
      finish();
    });

    testWidgets('a message goes when it is no longer true', (t) async {
      unawaited(pairing.connect());
      await t.pump();
      bluetooth.list!.complete(true);
      await t.pump(BluetoothPairing.connectLimit);
      expect(pairing.step, BluetoothPairingStep.notConnected);
      pairing.returned();
      expect(pairing.step, BluetoothPairingStep.notConnected);
      fake.appear('late');
      expect(pairing.step, BluetoothPairingStep.idle);
      for (final access in [
        MidiBluetoothAccess.denied,
        MidiBluetoothAccess.blocked,
        MidiBluetoothAccess.off,
      ]) {
        bluetooth.access = access;
        await pairing.connect();
        expect(pairing.step, isNot(BluetoothPairingStep.idle));
        pairing.returned();
        expect(pairing.step, BluetoothPairingStep.idle);
      }
      finish();
    });

    testWidgets('leaving the page closes the list', (t) async {
      unawaited(pairing.connect());
      await t.pump();
      pairing.dispose();
      expect(bluetooth.calls.last, 'cancelChoose');
      bluetooth.list!.complete(true);
      await t.pump();
      keyboard.dispose();
    });
  });

  group('lost and back', () {
    late FakeMidiKeyboard fake;
    late MidiKeyboard keyboard;
    late List<String> log;

    setUp(() {
      fake = FakeMidiKeyboard();
      keyboard = MidiKeyboard(fake)..start(#test);
      log = [];
      keyboard.events.listen(
        (e) => log.add(switch (e) {
          MidiNoteOn() => '${e.sourceId} on ${e.note}',
          MidiNoteOff() => '${e.sourceId} off ${e.note} ${e.cause.name}',
          MidiPedal() =>
            '${e.sourceId} pedal ${e.down ? 'down' : e.cause.name}',
        }),
      );
    });

    test('a broken connection ends what is held, with the cause', () async {
      fake
        ..appear('a')
        ..press(60, 10, id: 'a')
        ..press(64, 11, id: 'a')
        ..send(12, [0xB0, 64, 127], 'a')
        ..pullCable(20, 'a')
        ..release(60, 25, id: 'a') // Comes too late: the source is gone.
        ..appear('b')
        ..press(60, 30, id: 'b')
        ..release(60, 40, id: 'b');
      await pumpEventQueue();
      expect(log, [
        'a on 60',
        'a on 64',
        'a pedal down',
        'a off 60 sourceLost',
        'a off 64 sourceLost',
        'a pedal sourceLost',
        'b on 60',
        'b off 60 played',
      ]);
      keyboard.dispose();
      await pumpEventQueue();
    });

    test('two at once: one is lost, the other plays on', () async {
      fake
        ..plug('cable')
        ..appear('a')
        ..press(60, 10, id: 'cable')
        ..press(60, 11, id: 'a')
        ..pullCable(20, 'a');
      await pumpEventQueue();
      expect(log, ['cable on 60', 'a on 60', 'a off 60 sourceLost']);
      expect(keyboard.sources.value.single.bluetooth, isFalse);
      fake.release(60, 30, id: 'cable');
      await pumpEventQueue();
      expect(log.last, 'cable off 60 played');
      keyboard.dispose();
      await pumpEventQueue();
    });

    test('app in the background', () async {
      fake
        ..appear('a')
        ..press(60, 10, id: 'a')
        ..leaveApp(20);
      await pumpEventQueue();
      expect(log, ['a on 60', 'a off 60 appLeft']);
      expect(keyboard.sources.value, isEmpty);
      fake
        ..returnToApp()
        ..appear('b')
        ..press(62, 30, id: 'b');
      await pumpEventQueue();
      expect(log.last, 'b on 62');
      keyboard.dispose();
      await pumpEventQueue();
      expect(log.last, 'b off 62 stopped');
    });

    test('two users: the first to go silences nobody', () async {
      final other = Object();
      keyboard
        ..start(other)
        ..start(other)
        ..stop(#test)
        ..stop(#test)
        ..stop(#neverStarted);
      expect(fake.isOpen, isTrue);
      expect(fake.listens, 1);
      keyboard.stop(other);
      expect(fake.isOpen, isFalse);
      keyboard.dispose();
      await pumpEventQueue();
    });
  });

  group('the offset', () {
    final clicks = [for (var i = 0; i < 8; i++) 1000000 + i * 600000];
    KeyboardOffsetResult measure(List<int> distances) => measureKeyboardOffset(
      clicksUs: clicks,
      keysUs: [for (final (i, d) in distances.indexed) clicks[i] + d],
      at: _at,
    );

    test('the middle of the distances', () {
      final o =
          (measure([90000, 80000, 85000, 95000, 88000, 92000, 86000, 84000])
                  as KeyboardOffsetMeasured)
              .offset;
      expect(o.offsetUs, 87000);
      expect(o.taps, 8);
      expect(o.spreadUs, lessThan(10000));
      expect(o.measuredAt, _at);
    });

    test('a chord is one tap; early taps count', () {
      final result = measureKeyboardOffset(
        clicksUs: clicks,
        keysUs: [
          for (final c in clicks) ...[c - 20000, c - 15000, c + 2000],
        ],
        at: _at,
      );
      expect((result as KeyboardOffsetMeasured).offset.offsetUs, -20000);
    });

    test('too few and too uneven taps give no offset', () {
      expect(
        measure([80000, 80000, 80000, 80000, 80000]),
        isA<KeyboardOffsetTooFewTaps>().having((r) => r.taps, 'taps', 5),
      );
      expect(measure([]), isA<KeyboardOffsetTooFewTaps>());
      expect(
        measure([for (var i = 0; i < 8; i++) 450000]),
        isA<KeyboardOffsetTooFewTaps>(),
      );
      expect(
        measure([0, 0, 10000, 20000, 300000, 390000]),
        isA<KeyboardOffsetUneven>(),
        reason: 'with six taps two far ones are too many',
      );
      expect(
        measure([0, 200000, 10000, 190000, 0, 200000, 10000, 210000]),
        isA<KeyboardOffsetUneven>().having(
          (r) => r.spreadUs,
          'spread',
          greaterThan(kOffsetMaxSpreadUs),
        ),
      );
    });

    test('an unknown offset is never judged', () {
      expect(
        keyTiming(keyUs: 1090000, expectedUs: 1000000, offset: null),
        isA<KeyTimingNotJudged>(),
      );
      final known = keyTiming(
        keyUs: 1090000,
        expectedUs: 1000000,
        offset: _offset(100000),
      );
      expect((known as KeyTimingKnown).deviationUs, -10000);
    });

    test('belongs to connection, output and keyboard', () {
      const cable = MidiSource(id: 'a', name: 'Radio keys');
      expect({
        keyboardOffsetKey(_radio, CalibrationRoute.speaker),
        keyboardOffsetKey(_radio, CalibrationRoute.bluetooth),
        keyboardOffsetKey(cable, CalibrationRoute.speaker),
      }, hasLength(3));
      expect(keyboardOffsetKey(_radio, null), isNull);
      expect(
        keyboardOffsetKey(
          const MidiSource(id: 'a', name: '', bluetooth: true),
          CalibrationRoute.speaker,
        ),
        isNull,
      );
    });

    test('a keyboard with a name keeps the key it always had', () {
      const cable = MidiSource(id: 'a', name: ' Keys ');
      expect(
        keyboardOffsetKey(cable, CalibrationRoute.speaker),
        'cable/speaker/ Keys ',
      );
      expect(
        keyboardOffsetKey(_radio, CalibrationRoute.bluetooth),
        'bluetooth/bluetooth/Radio keys',
      );
    });

    test('keyboards without a name share a delay only as the same model', () {
      const one = MidiSource(id: 'a', name: 'P-1', model: 'Maker/P-1');
      const others = [
        MidiSource(id: 'b', name: 'P-1', model: 'Other/P-1'),
        MidiSource(id: 'b', name: 'P-1', model: 'P-1'),
        MidiSource(id: 'b', name: 'P-1'),
        MidiSource(id: 'b', name: 'Maker/P-1'),
      ];
      final keys = {
        for (final s in [one, ...others])
          keyboardOffsetKey(s, CalibrationRoute.speaker),
      };
      expect(keys, hasLength(5));
      expect(keys, isNot(contains(null)));
      for (final other in others) {
        expect(one.isSameKeyboard(other), isFalse);
      }
      const again = MidiSource(id: 'b', name: 'P-1', model: 'Maker/P-1');
      expect(one.isSameKeyboard(again), isTrue);
      expect(one, isNot(again));
      expect(const MidiSource(id: 'a', name: 'P-1', model: 'Maker/P-1'), one);
      // Only the maker, or nothing at all: two of them may be two models.
      for (final name in ['Maker', '']) {
        expect(
          keyboardOffsetKey(
            MidiSource(id: 'a', name: name, model: ''),
            CalibrationRoute.speaker,
          ),
          isNull,
        );
      }
    });

    test('is kept in the profile; a damaged one is unknown', () {
      final profile = SetupProfile.empty
          .withKeyboardOffset('a', _offset(90000))
          .withKeyboardOffset('b', _offset(5000));
      Map<String, dynamic> json() =>
          jsonDecode(jsonEncode(profile.toJson())) as Map<String, dynamic>;
      final back = SetupProfile.fromJson(json());
      expect(back.keyboardOffsets['a']!.toJson(), _offset(90000).toJson());
      expect(
        SetupProfile.empty.toJson().containsKey('keyboardOffsets'),
        isFalse,
      );
      for (final (field, value) in <(String, Object?)>[
        ('offsetUs', '90000'),
        ('offsetUs', kOffsetMaxUs + 1),
        ('offsetUs', kOffsetMinUs - 1),
        ('spreadUs', -1),
        ('spreadUs', kOffsetMaxSpreadUs + 1),
        ('taps', kOffsetMinTaps - 1),
        ('measuredAt', 'yesterday'),
      ]) {
        final damaged = json();
        ((damaged['keyboardOffsets'] as Map)['a'] as Map)[field] = value;
        expect(SetupProfile.fromJson(damaged).keyboardOffsets.keys, [
          'b',
        ], reason: '$field $value');
      }
      expect(KeyboardOffset.tryParse('x'), isNull);
    });
  });

  group('the tapping step', () {
    late MidiScreenRig rig;
    late AudioInputController audio;
    late KeyboardOffsetController c;
    const anchorUs = 500000;

    var heardUs = 0;

    Future<void> begin({
      List<String> outputs = const ['Speaker'],
      Duration anchorTimeout = const Duration(minutes: 1),
    }) async {
      rig = MidiScreenRig(outputs: outputs);
      audio = rig.createAudio();
      c = KeyboardOffsetController(
        audio: audio,
        keyboard: rig.keyboard,
        store: rig.store,
        environment: rig.environment,
        anchorTimeout: anchorTimeout,
        now: () => _at,
      );
      heardUs = 0;
      rig.keyboard.start(#test);
      await pumpEventQueue();
    }

    /// Unbroken silence from the microphone up to [us].
    Future<void> listenTo(int us) async {
      rig.channel.pushChunk(
        Float64List(((us - heardUs) * 48 / 1000).round()),
        sampleRate: 48000,
        tNativeUs: heardUs,
      );
      heardUs = us;
      await pumpEventQueue();
    }

    int click(int i) =>
        anchorUs +
        (i * calibrationFramesPerBeat(48000) * 1000000 / 48000).round();

    /// From the start to the first click.
    Future<void> clicking(MidiSource source) async {
      await c.start(source);
      rig.channel.pushRouteChange('ios:BuiltInMic');
      heardUs = 0;
      await listenTo(100000);
      rig.channel.pushMetronomeAnchor(anchorUs);
      await pumpEventQueue();
    }

    Future<void> end() async {
      c.dispose();
      await audio.dispose();
      rig.keyboard.dispose();
    }

    test('eight taps give the offset of this keyboard', () async {
      await begin();
      rig.port
        ..plug('cable')
        ..appear('a')
        ..appear('b'); // Its second output.
      final phases = <KeyboardOffsetPhase>{};
      c.addListener(() => phases.add(c.phase));
      rig.port.press(60, 100, id: 'a'); // Before the clicks.
      await clicking(rig.keyboard.sources.value[1]);
      for (var i = 4; i < 12; i++) {
        rig.port
          ..press(60, click(i) + 90000, id: i.isEven ? 'a' : 'b')
          ..release(60, click(i) + 200000, id: i.isEven ? 'a' : 'b')
          ..press(40, click(i) + 1000, id: 'cable'); // Another keyboard.
      }
      await pumpEventQueue();
      expect(c.keysHeard, 8);
      await listenTo(click(11));
      expect(c.phase, KeyboardOffsetPhase.clicking);
      await listenTo(click(11) + kOffsetMaxUs + 101000);
      expect(c.phase, KeyboardOffsetPhase.done);
      expect(phases, {
        KeyboardOffsetPhase.starting,
        KeyboardOffsetPhase.clicking,
        KeyboardOffsetPhase.done,
      });
      final kept = rig.store.profile.keyboardOffsets;
      expect(kept.keys, ['bluetooth/speaker/Radio keys']);
      expect(kept.values.single.offsetUs, 90000);
      expect(kept.values.single.measuredAt, _at);
      expect(rig.channel.isRunning, isFalse);
      expect(rig.channel.metronome, isNull);
      await end();
    });

    test('too few taps keep nothing, and it can be tried again', () async {
      await begin();
      rig.port.appear('a');
      await clicking(rig.keyboard.sources.value.single);
      rig.port.press(60, click(5), id: 'a');
      await listenTo(click(12) + kOffsetMaxUs);
      expect(c.phase, KeyboardOffsetPhase.done);
      expect(c.result, isA<KeyboardOffsetTooFewTaps>());
      expect(rig.store.profile.keyboardOffsets, isEmpty);
      await clicking(rig.keyboard.sources.value.single);
      expect(c.phase, KeyboardOffsetPhase.clicking);
      expect((c.result, c.keysHeard), (null, 0));
      c.cancel();
      expect(c.phase, KeyboardOffsetPhase.idle);
      await pumpEventQueue();
      expect(rig.channel.isRunning, isFalse);
      await end();
    });

    test('an output nobody can name keeps nothing', () async {
      await begin(outputs: const ['AirPlay']);
      rig.port.appear('a');
      await clicking(rig.keyboard.sources.value.single);
      for (var i = 4; i < 12; i++) {
        rig.port.press(60, click(i), id: 'a');
      }
      await pumpEventQueue();
      await listenTo(click(12) + kOffsetMaxUs);
      expect(c.failure, KeyboardOffsetFailure.other);
      expect(rig.store.profile.keyboardOffsets, isEmpty);
      await end();
    });

    test('another or an unread output at the end keeps nothing', () async {
      for (final later in [
        const ['BluetoothA2DP'],
        const <String>[],
      ]) {
        await begin();
        rig.port.appear('a');
        await clicking(rig.keyboard.sources.value.single);
        expect(c.phase, KeyboardOffsetPhase.clicking);
        for (var i = 4; i < 12; i++) {
          rig.port.press(60, click(i), id: 'a');
        }
        await pumpEventQueue();
        rig.environment.outputs = later;
        await listenTo(click(12) + kOffsetMaxUs);
        expect(c.failure, KeyboardOffsetFailure.other);
        expect(rig.store.profile.keyboardOffsets, isEmpty);
        expect(rig.channel.isRunning, isFalse);
        await end();
      }
    });

    test('a start waits until the sound before is closed', () async {
      await begin();
      rig.port.appear('a');
      final source = rig.keyboard.sources.value.single;
      await clicking(source);
      var told = 0;
      c.cancel();
      c.addListener(() => told++);
      expect(c.closing, isTrue);
      await c.start(source);
      expect(c.phase, KeyboardOffsetPhase.idle);
      await pumpEventQueue();
      expect((c.closing, told), (false, 1));
      await clicking(source);
      expect(c.phase, KeyboardOffsetPhase.clicking);
      await end();
    });

    test('each way it can break off has a cause', () async {
      await begin();
      rig.port.appear('a');
      final source = rig.keyboard.sources.value.single;

      rig.microphone = PermissionStatus.permanentlyDenied;
      await c.start(source);
      await pumpEventQueue();
      expect(c.failure, KeyboardOffsetFailure.microphone);

      rig.microphone = PermissionStatus.granted;
      await clicking(source);
      expect(c.failure, isNull);
      rig.channel.pushRouteChange('ios:HeadsetMic');
      await pumpEventQueue();
      expect(c.failure, KeyboardOffsetFailure.other);

      // A hole in the sound may be another output: not measured.
      await clicking(source);
      heardUs += 500000;
      await listenTo(heardUs + 100000);
      expect(c.failure, KeyboardOffsetFailure.other);

      await clicking(source);
      rig.port.pullCable(9, 'a');
      await pumpEventQueue();
      expect(c.failure, KeyboardOffsetFailure.keyboardLost);
      expect(rig.channel.isRunning, isFalse);

      await c.start(source);
      expect(
        c.phase,
        KeyboardOffsetPhase.failed,
        reason: 'no step without its keyboard',
      );
      expect(rig.channel.isRunning, isFalse);
      await end();
    });

    test('clicks that never sound end the step', () async {
      await begin(anchorTimeout: const Duration(milliseconds: 20));
      rig.port.appear('a');
      await c.start(rig.keyboard.sources.value.single);
      await listenTo(100000);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(c.failure, KeyboardOffsetFailure.other);
      expect(rig.channel.isRunning, isFalse);
      await end();
    });

    test('an offset that cannot be kept is not claimed', () async {
      await begin();
      c.dispose();
      c = KeyboardOffsetController(
        audio: audio,
        keyboard: rig.keyboard,
        store: _FullDisk(),
        environment: rig.environment,
      );
      rig.port.appear('a');
      await clicking(rig.keyboard.sources.value.single);
      for (var i = 4; i < 12; i++) {
        rig.port.press(60, click(i), id: 'a');
      }
      await pumpEventQueue();
      await listenTo(click(12) + kOffsetMaxUs);
      expect(c.phase, KeyboardOffsetPhase.failed);
      await end();
    });
  });
}

final class _FullDisk implements SetupProfileStore {
  @override
  Future<SetupProfile> load() async => SetupProfile.empty;
  @override
  Future<SetupProfile> update(SetupProfile Function(SetupProfile) change) =>
      throw const FileSystemException('full');
}
