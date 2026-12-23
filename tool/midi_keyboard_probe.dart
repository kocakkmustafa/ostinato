// O2-161 · the keyboard input with a virtual keyboard, on a simulator or an
// emulator. Not part of the app: the switch stays closed and no lesson opens.
//
//   flutter run --debug -t tool/midi_keyboard_probe.dart -d <device>
//
// The virtual keyboard exists in debug builds only and is a real MIDI device
// for the system, so the whole way is measured: system, native part, channel,
// `MidiKeyboard`. When the line `MIDI_PROBE ACTION` appears, send the app to
// the background, wait three seconds and bring it back.
// Last line: `MIDI_PROBE DONE passed=<n> failed=<m>`.
//
// iOS refuses the virtual keyboard to this app (-10844, measured on 2026-12-23).
// The likely reason is the missing background mode "audio". For the probe only,
// add it to the BUILT app, never to ios/Runner/Info.plist: build with
// `flutter build ios --simulator --debug -t tool/midi_keyboard_probe.dart`, then
//   /usr/libexec/PlistBuddy -c "Add :UIBackgroundModes array" \
//     -c "Add :UIBackgroundModes:0 string audio" <Runner.app>/Info.plist
//   codesign --force --sign - --preserve-metadata=entitlements <Runner.app>
// and install that copy with `xcrun simctl install`.
// ignore_for_file: avoid_print
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:ostinato/app/midi/midi_event.dart';
import 'package:ostinato/app/midi/midi_input_port.dart';
import 'package:ostinato/app/midi/midi_keyboard.dart';

const _virtual = MethodChannel('com.yulalab.ostinato/debug_virtual_keyboard');

void main() {
  runApp(
    MaterialApp(
      home: Scaffold(
        body: SafeArea(
          child: ValueListenableBuilder(
            valueListenable: _lines,
            builder: (_, lines, _) =>
                ListView(children: [for (final l in lines) Text(l)]),
          ),
        ),
      ),
    ),
  );
  unawaited(_run());
}

final _lines = ValueNotifier<List<String>>(const []);
final _keyboard = MidiKeyboard(const PlatformMidiInputPort());
final _heard = <MidiKeyEvent>[];
var _passed = 0;
var _failed = 0;

void _say(String line) {
  print('MIDI_PROBE $line');
  _lines.value = [..._lines.value, line];
}

void _check(String name, bool ok, [String detail = '']) {
  ok ? _passed++ : _failed++;
  _say('${ok ? 'PASS' : 'FAIL'} $name $detail');
}

Future<bool> _until(bool Function() ok, {int seconds = 10}) async {
  final end = DateTime.now().add(Duration(seconds: seconds));
  while (!ok()) {
    if (DateTime.now().isAfter(end)) return false;
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
  return true;
}

/// The time stamp the message was sent with.
Future<int> _send(int status, int note, int value) async =>
    (await _virtual.invokeMethod<int>('send', {
      'bytes': Uint8List.fromList([status, note, value]),
    }))!;

bool _connected() =>
    _keyboard.sources.value.any((s) => s.name.contains('Virtual Keyboard'));

/// Connected is announced before the system has opened the way: a test note is
/// repeated until it is heard. Its events are not counted.
Future<bool> _plays() async {
  if (!await _until(_connected)) return false;
  for (var i = 0; i < 40; i++) {
    _heard.clear();
    try {
      await _send(0x90, 100, 1);
      await _send(0x80, 100, 0);
    } on PlatformException {
      // Not open yet.
    }
    if (await _until(() => _heard.length == 2, seconds: 1)) {
      _heard.clear();
      return true;
    }
  }
  return false;
}

/// Every note on has exactly one note off, with the given cause.
bool _allReleased(MidiReleaseCause cause, int count) {
  final offs = _heard.whereType<MidiNoteOff>();
  return offs.length == count && offs.every((e) => e.cause == cause);
}

Future<void> _run() async {
  try {
    await _steps();
  } on Object catch (error) {
    _check('no fault', false, '$error');
  }
  await _virtual.invokeMethod<void>('unplug');
  _keyboard.stop(_run);
  _say('DONE passed=$_passed failed=$_failed');
}

Future<void> _steps() async {
  _keyboard.events.listen(_heard.add);
  await _virtual.invokeMethod<void>('unplug');
  _keyboard.start(_run);
  await _virtual.invokeMethod<void>('plug');
  _check('keyboard found', await _plays());

  // Order and time stamps: 1000 pairs.
  final sent = <(bool, int, int)>[];
  for (var i = 0; i < 1000; i++) {
    final note = 21 + i % 88;
    sent
      ..add((true, note, await _send(0x90, note, 80)))
      ..add((false, note, await _send(0x80, note, 0)));
  }
  await _until(() => _heard.length >= sent.length);
  var wrong = 0;
  var worst = 0;
  for (var i = 0; i < sent.length && i < _heard.length; i++) {
    final e = _heard[i];
    final (on, note) = switch (e) {
      MidiNoteOn() => (true, e.note),
      MidiNoteOff() => (false, e.note),
      MidiPedal() => (false, -1),
    };
    if (on != sent[i].$1 || note != sent[i].$2) wrong++;
    final off = (e.timeUs - sent[i].$3).abs();
    if (off > worst) worst = off;
  }
  _check(
    '1000 pairs, in order',
    _heard.length == sent.length && wrong == 0,
    'heard=${_heard.length} of ${sent.length} wrong=$wrong',
  );
  _check(
    'time stamps kept',
    _heard.length == sent.length && worst <= 100,
    'largest difference $worst us',
  );

  // Cable pulled while a chord sounds.
  _heard.clear();
  for (final note in [60, 64, 67]) {
    await _send(0x90, note, 80);
  }
  await _until(() => _heard.length == 3);
  await _virtual.invokeMethod<void>('unplug');
  _check(
    'cable pulled, chord released',
    await _until(() => _allReleased(MidiReleaseCause.sourceLost, 3)) &&
        !_connected(),
  );
  await _virtual.invokeMethod<void>('plug');
  _check('plugged in again', await _plays());

  // Background and back while a chord sounds.
  _heard.clear();
  for (final note in [60, 64, 67]) {
    await _send(0x90, note, 80);
  }
  await _until(() => _heard.length == 3);
  _say('ACTION background now, wait 3 seconds, bring the app back');
  _check(
    'app left, chord released',
    await _until(() => _allReleased(MidiReleaseCause.appLeft, 3), seconds: 120),
  );
  _check(
    'app back, keyboard found again',
    await _until(
      () =>
          _keyboard.status.value == MidiKeyboardStatus.listening &&
          _connected(),
      seconds: 120,
    ),
  );
  _check('app back, keyboard plays', await _plays());
  await _send(0x80, 60, 0); // The late release of the chord: dropped.
  await _send(0x90, 72, 80);
  await _send(0x80, 72, 0);
  _check(
    'plays again',
    await _until(() => _allReleased(MidiReleaseCause.played, 1)) &&
        _heard.length == 2,
  );
}
