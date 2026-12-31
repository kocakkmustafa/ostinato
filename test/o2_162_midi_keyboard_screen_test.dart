import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/audio/mic_permission_gate.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/design/app_scope.dart';
import 'package:ostinato/app/design/ostinato_theme.dart';
import 'package:ostinato/app/midi/bluetooth_pairing.dart';
import 'package:ostinato/app/midi/keyboard_offset.dart';
import 'package:ostinato/app/midi/midi_bluetooth_port.dart';
import 'package:ostinato/app/midi/midi_keyboard_host.dart';
import 'package:ostinato/app/midi/midi_keyboard_screen.dart';
import 'package:ostinato/app/practice/setup/latency_calibration.dart';
import 'package:ostinato/app/screens/settings_screen.dart';
import 'package:permission_handler/permission_handler.dart';

import 'support/fake_midi_bluetooth.dart';
import 'support/fake_midi_keyboard.dart';
import 'support/localized_widget_ready.dart';

/// O2-162: the page a person sees, with stand-ins for keyboard and radio.
Finder _key(String name) => find.byKey(Key(name));

Future<void> _open(
  WidgetTester t,
  MidiScreenRig rig, {
  TargetPlatform platform = TargetPlatform.iOS,
}) async {
  t.view.physicalSize = const Size(420, 3000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    MaterialApp(
      theme: ostinatoTheme().copyWith(platform: platform),
      home: rig.screen,
    ),
  );
  await _settle(t);
}

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 12; i++) {
    await t.pump(const Duration(milliseconds: 1));
  }
}

Future<void> _close(WidgetTester t, MidiScreenRig rig) async {
  await t.pumpWidget(const SizedBox());
  await _settle(t);
  expect(rig.port.isOpen, isFalse, reason: 'the page lets the keyboard go');
  rig.keyboard.dispose();
}

void main() {
  setUpAll(prepareRootTranslations);
  setUp(() {
    MicPermissionGate.resetForTest();
    MicPermissionGate.status = () async => PermissionStatus.granted;
  });
  tearDown(MicPermissionGate.resetForTest);

  testWidgets('opening asks the phone for nothing', (t) async {
    final rig = MidiScreenRig();
    await _open(t, rig);
    expect(_key('midi-none-connected'), findsOneWidget);
    expect(_key('midi-bluetooth-connect'), findsOneWidget);
    expect(rig.bluetooth!.calls, isEmpty);
    expect(rig.channel.isRunning, isFalse);
    await _close(t, rig);
  });

  testWidgets('without the Bluetooth part only the cable is spoken of', (
    t,
  ) async {
    final rig = MidiScreenRig(bluetooth: false);
    await _open(t, rig);
    expect(_key('midi-bluetooth-connect'), findsNothing);
    expect(find.textContaining('You can also use a cable'), findsOneWidget);
    rig.port.plug();
    await _settle(t);
    expect(find.text('Test keys'), findsOneWidget);
    expect(find.text('Connected by cable'), findsOneWidget);
    await _close(t, rig);
  });

  for (final (access, step) in [
    (MidiBluetoothAccess.denied, BluetoothPairingStep.denied),
    (MidiBluetoothAccess.blocked, BluetoothPairingStep.blocked),
    (MidiBluetoothAccess.off, BluetoothPairingStep.off),
    (MidiBluetoothAccess.unsupported, BluetoothPairingStep.unsupported),
  ]) {
    testWidgets('${access.name}: a state and a way on', (t) async {
      final rig = MidiScreenRig()..bluetooth!.access = access;
      await _open(t, rig);
      await t.tap(_key('midi-bluetooth-connect'));
      await _settle(t);
      expect(_key('midi-bluetooth-${step.name}'), findsOneWidget);
      expect(_key('midi-other-ways'), findsOneWidget);
      expect(
        _key('midi-bluetooth-connect'),
        access == MidiBluetoothAccess.unsupported
            ? findsNothing
            : findsOneWidget,
      );
      if (access == MidiBluetoothAccess.blocked) {
        await t.tap(_key('midi-bluetooth-settings'));
        expect(rig.settingsOpened, 1);
      } else {
        expect(_key('midi-bluetooth-settings'), findsNothing);
      }
      await _close(t, rig);
    });
  }

  testWidgets('connect, lose, reconnect, forget', (t) async {
    final rig = MidiScreenRig();
    await _open(t, rig);
    await t.tap(_key('midi-bluetooth-connect'));
    await _settle(t);
    expect(_key('midi-bluetooth-choosing'), findsOneWidget);
    rig.bluetooth!
      ..paired = 1
      ..list!.complete(true);
    await _settle(t);
    expect(_key('midi-bluetooth-connecting'), findsOneWidget);
    rig.port
      ..appear('a')
      ..appear('b'); // Two outputs of one keyboard are one keyboard.
    await _settle(t);
    expect(find.text('Radio keys'), findsOneWidget);
    expect(find.text('Connected over Bluetooth'), findsOneWidget);
    expect(find.textContaining('Timing not judged'), findsOneWidget);

    rig.port
      ..pullCable(5, 'a')
      ..pullCable(5, 'b');
    await _settle(t);
    expect(_key('midi-none-connected'), findsOneWidget);
    rig.port.appear('c');
    await _settle(t);
    expect(find.text('Radio keys'), findsOneWidget);

    await t.tap(_key('midi-bluetooth-forget'));
    await _settle(t);
    expect(rig.bluetooth!.calls.last, 'forgetPaired');
    expect(_key('midi-bluetooth-forget'), findsNothing);
    await _close(t, rig);
  });

  testWidgets('nothing connected: the Location line is for Android', (t) async {
    for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
      final rig = MidiScreenRig();
      await _open(t, rig, platform: platform);
      await t.tap(_key('midi-bluetooth-connect'));
      await _settle(t);
      rig.bluetooth!.list!.complete(false);
      await _settle(t);
      expect(_key('midi-bluetooth-notConnected'), findsOneWidget);
      expect(
        _key('midi-bluetooth-location'),
        platform == TargetPlatform.android ? findsOneWidget : findsNothing,
      );
      await _close(t, rig);
    }
  });

  testWidgets('what the phone cannot answer stays unknown', (t) async {
    final rig = MidiScreenRig()..bluetooth!.broken = true;
    await _open(t, rig);
    await t.tap(_key('midi-bluetooth-connect'));
    await _settle(t);
    expect(_key('midi-bluetooth-notConnected'), findsOneWidget);
    expect(_key('midi-bluetooth-forget'), findsNothing);
    await _close(t, rig);
  });

  testWidgets('a kept offset is found again on return to the app', (t) async {
    final rig = MidiScreenRig();
    await _open(t, rig);
    rig.port.appear('a');
    await _settle(t);
    expect(find.textContaining('Timing not judged'), findsOneWidget);
    await rig.store.update(
      (p) => p.withKeyboardOffset(
        keyboardOffsetKey(
          rig.keyboard.sources.value.single,
          CalibrationRoute.speaker,
        )!,
        KeyboardOffset(
          offsetUs: 90000,
          spreadUs: 9000,
          taps: 8,
          measuredAt: DateTime.utc(2026, 12, 23),
        ),
      ),
    );
    t.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await _settle(t);
    expect(find.textContaining('has been measured'), findsOneWidget);
    await _close(t, rig);
  });

  testWidgets('no name or no known output: nothing to measure', (t) async {
    final rig = MidiScreenRig();
    await _open(t, rig);
    rig.port.appear('a', name: '');
    await _settle(t);
    expect(_key('midi-timing'), findsOneWidget);
    expect(_key('midi-measure'), findsNothing);
    expect(_key('midi-cannot-measure'), findsOneWidget);
    await _close(t, rig);
  });

  testWidgets('without a name: product or maker, measured only by model', (
    t,
  ) async {
    final rig = MidiScreenRig();
    await _open(t, rig);
    rig.port
      ..appear('a', name: 'P-1', model: 'Maker/P-1')
      ..appear('b', name: 'P-1', model: 'Other/P-1')
      ..appear('c', name: 'Maker', model: '');
    await _settle(t);
    expect(find.text('P-1'), findsNWidgets(2));
    expect(find.text('Maker'), findsOneWidget);
    expect(_key('midi-measure'), findsNWidgets(2));
    expect(_key('midi-cannot-measure'), findsOneWidget);
    await _close(t, rig);
  });

  testWidgets('no keyboard input: said so, with a new try', (t) async {
    final rig = MidiScreenRig();
    await _open(t, rig);
    rig.port.fail();
    await _settle(t);
    expect(_key('midi-unavailable'), findsOneWidget);
    expect(_key('midi-none-connected'), findsNothing);
    await t.tap(_key('midi-retry'));
    await _settle(t);
    expect(_key('midi-none-connected'), findsOneWidget);
    expect(rig.port.listens, 2);
    await _close(t, rig);
  });

  testWidgets('back from the settings the refusal is not claimed', (t) async {
    final rig = MidiScreenRig()
      ..bluetooth!.access = MidiBluetoothAccess.blocked;
    await _open(t, rig, platform: TargetPlatform.android);
    await t.tap(_key('midi-bluetooth-connect'));
    await _settle(t);
    // The phone's own question only covers the app.
    t.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await _settle(t);
    expect(_key('midi-bluetooth-blocked'), findsOneWidget);
    expect(_key('midi-bluetooth-nearby'), findsOneWidget);
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      t.binding.handleAppLifecycleStateChanged(state);
    }
    await _settle(t);
    expect(_key('midi-bluetooth-blocked'), findsNothing);
    expect(rig.bluetooth!.calls, ['requestAccess']);
    await _close(t, rig);
  });

  testWidgets('measuring: heard keys, cancel, lost keyboard', (t) async {
    final rig = MidiScreenRig();
    await _open(t, rig);
    rig.port.appear('a');
    await _settle(t);
    await t.tap(_key('midi-measure'));
    await _settle(t);
    rig.channel.pushRouteChange('ios:BuiltInMic');
    rig.channel.pushChunk(Float64List(4800), sampleRate: 48000, tNativeUs: 0);
    await _settle(t);
    rig.channel.pushMetronomeAnchor(500000);
    await _settle(t);
    rig.port.press(60, 600000, id: 'a');
    await _settle(t);
    expect(find.text('Keys received: 1'), findsOneWidget);
    expect(_key('midi-measure'), findsNothing);
    await t.tap(_key('midi-measure-cancel'));
    await _settle(t);
    expect(rig.channel.isRunning, isFalse);
    expect(_key('midi-measure-state'), findsNothing);

    await t.tap(_key('midi-measure'));
    await _settle(t);
    rig.port.pullCable(700000, 'a');
    await _settle(t);
    expect(_key('midi-none-connected'), findsOneWidget);
    expect(find.textContaining('could not be measured'), findsOneWidget);
    expect(rig.channel.isRunning, isFalse);
    await _close(t, rig);
  });

  testWidgets('no microphone: notes still come, timing is not judged', (
    t,
  ) async {
    MicPermissionGate.status = () async => PermissionStatus.permanentlyDenied;
    final rig = MidiScreenRig()
      ..microphone = PermissionStatus.permanentlyDenied;
    await _open(t, rig);
    rig.port.appear('a');
    await _settle(t);
    await t.tap(_key('midi-measure'));
    await _settle(t);
    expect(find.textContaining('Your notes still arrive'), findsOneWidget);
    expect(find.textContaining('Timing not judged'), findsOneWidget);
    await t.tap(_key('midi-microphone-settings'));
    expect(rig.settingsOpened, 1);
    await _close(t, rig);
  });

  group('Settings', () {
    late ContentRepository repo;
    late CueTextResolver cues;
    setUpAll(() async {
      repo = await ContentRepository.load();
      cues = await CueTextResolver.load();
    });

    Future<void> settings(WidgetTester t, {required bool available}) async {
      t.view.physicalSize = const Size(420, 5000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MidiKeyboardHost(
          available: available,
          port: FakeMidiKeyboard(),
          child: ContentRepositoryScope(
            repo: repo,
            cueText: cues,
            child: MaterialApp(
              theme: ostinatoTheme(),
              home: const SettingsScreen(),
            ),
          ),
        ),
      );
      await _settle(t);
    }

    testWidgets('no row while the keyboard is switched off', (t) async {
      await settings(t, available: false);
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(_key('settings-midi-keyboard'), findsNothing);
    });

    testWidgets(
      'the row opens the page, with the way to a Bluetooth keyboard',
      (t) async {
        await settings(t, available: true);
        await t.ensureVisible(_key('settings-midi-keyboard'));
        await t.pump();
        await t.tap(_key('settings-midi-keyboard'));
        await t.pump();
        await t.pump(const Duration(seconds: 1));
        expect(find.byType(MidiKeyboardScreen), findsOneWidget);
        expect(_key('midi-bluetooth-connect'), findsOneWidget);
        await t.tap(find.text('‹').last);
        await t.pump();
        await t.pump(const Duration(seconds: 1));
        expect(find.byType(MidiKeyboardScreen), findsNothing);
      },
    );
  });
}
