import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:ostinato/app/audio/audio_capture_channel.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/midi/midi_bluetooth_port.dart';
import 'package:ostinato/app/midi/midi_keyboard.dart';
import 'package:ostinato/app/midi/midi_keyboard_screen.dart';
import 'package:ostinato/app/practice/setup/audio_environment.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';
import 'package:permission_handler/permission_handler.dart';

import 'fake_midi_keyboard.dart';

/// The phone's Bluetooth without a radio. [calls] shows what it was asked for.
final class FakeMidiBluetooth implements MidiBluetoothPort {
  MidiBluetoothAccess access = MidiBluetoothAccess.ready;
  int paired = 0;
  bool broken = false;
  final calls = <String>[];
  Completer<bool>? list;

  void _note(String call) {
    calls.add(call);
    if (broken) throw StateError(call);
  }

  @override
  Future<MidiBluetoothAccess> requestAccess() async {
    _note('requestAccess');
    return access;
  }

  @override
  Future<bool> choose() {
    _note('choose');
    return (list = Completer()).future;
  }

  @override
  Future<void> cancelChoose() async => _note('cancelChoose');

  @override
  Future<int> pairedCount() async {
    if (broken) throw StateError('pairedCount');
    return paired;
  }

  @override
  Future<void> forgetPaired() async {
    _note('forgetPaired');
    paired = 0;
  }
}

final class FixedAudioEnvironment extends AudioEnvironmentProbe {
  const FixedAudioEnvironment(this.outputs);
  final List<String> outputs;
  @override
  Future<AudioEnvironment> read() async =>
      AudioEnvironment(platform: 'ios', outputPorts: outputs);
}

/// The music keyboard page with nothing real behind it.
final class MidiScreenRig {
  MidiScreenRig({
    bool bluetooth = true,
    List<String> outputs = const ['Speaker'],
  }) : bluetooth = bluetooth ? FakeMidiBluetooth() : null,
       environment = FixedAudioEnvironment(outputs);

  final port = FakeMidiKeyboard();
  late final keyboard = MidiKeyboard(port);
  final FakeMidiBluetooth? bluetooth;
  final FixedAudioEnvironment environment;
  final store = MemorySetupProfileStore();
  final channel = FakeAudioCaptureChannel();
  PermissionStatus microphone = PermissionStatus.granted;
  int settingsOpened = 0;

  late final Widget screen = MidiKeyboardScreen(
    keyboard: keyboard,
    bluetooth: bluetooth,
    store: store,
    environment: environment,
    createAudio: createAudio,
    openSettings: () async {
      settingsOpened++;
      return true;
    },
  );

  AudioInputController createAudio() => AudioInputController(
    channel: channel,
    requestMicrophonePermission: () async => microphone,
    pcmDeliveryTimeout: const Duration(minutes: 5),
  );
}
