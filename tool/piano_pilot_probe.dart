// O2-165 · the piano pilot with a virtual keyboard, on a simulator or an
// emulator. Not part of the app: piano stays closed and no lesson opens.
//
//   flutter run --debug -t tool/piano_pilot_probe.dart -d <device>
//
// Nothing has to be touched while it runs (about four minutes). Every line
// starts with `PIANO_PILOT`; the last one is
// `PIANO_PILOT DONE passed=<n> failed=<m>`. What is measured, and the limits,
// written down before the first run: `tool/piano_pilot/pilot.dart`.
//
// The iPhone simulator needs the background mode "audio" in the BUILT app
// before iOS allows the virtual keyboard; the steps are in the head of
// `tool/midi_keyboard_probe.dart` (with this file as the target).
// ignore_for_file: avoid_print
import 'dart:async';
import 'dart:developer' show Timeline;
import 'dart:io' show Platform;
import 'dart:ui' show FramePhase, FrameTiming;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/design/ostinato_theme.dart';
import 'package:ostinato/app/midi/midi_input_port.dart';
import 'package:ostinato/app/midi/midi_keyboard.dart';
import 'package:ostinato/app/piano/piano_task.dart';
import 'package:ostinato/app/piano/piano_task_screen.dart';
import 'package:ostinato/app/practice/loop/rust_note_judge.dart'
    show loadNoteJudge;
import 'package:ostinato/src/rust/api.dart';

import 'piano_pilot/pilot.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final stage = _Device();
  runApp(
    ValueListenableBuilder(
      valueListenable: stage.page,
      builder: (_, page, _) => MaterialApp(
        theme: ostinatoTheme(),
        locale: const Locale('en'),
        supportedLocales: appSupportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        home: page,
      ),
    ),
  );
  unawaited(_run(stage));
}

Future<void> _run(_Device stage) async {
  final lines = <String>[];
  void say(String line) {
    lines.add(line);
    print('PIANO_PILOT $line');
  }

  say('${Platform.operatingSystem} ${Platform.operatingSystemVersion}');
  try {
    await loadNoteJudge();
    await PianoPilot(stage, say).run();
  } on Object catch (e) {
    say('FAIL the pilot broke off · $e');
    say('DONE passed=0 failed=1');
  }
  stage.page.value = Scaffold(
    body: SafeArea(child: ListView(children: [for (final l in lines) Text(l)])),
  );
}

final class _Device implements PilotStage {
  _Device() {
    WidgetsBinding.instance.addTimingsCallback(_timings);
  }

  static const _virtual = MethodChannel(
    'com.yulalab.ostinato/debug_virtual_keyboard',
  );

  final page = ValueNotifier<Widget>(const Scaffold());

  @override
  final keyboard = MidiKeyboard(const PlatformMidiInputPort());

  @override
  KeyJudge get judge => judgeKeyRun;

  @override
  Future<void> plug() => _virtual.invokeMethod<void>('plug');

  @override
  Future<void> unplug() => _virtual.invokeMethod<void>('unplug');

  @override
  Future<int> send(int status, int key, int value) async =>
      (await _virtual.invokeMethod<int>('send', {
        'bytes': Uint8List.fromList([status, key, value]),
      }))!;

  @override
  int get clockUs => Timeline.now;

  @override
  Future<void> wait(Duration time) => Future<void>.delayed(time);

  @override
  Future<void> open(PianoTask task) async {
    page.value = PianoTaskScreen(
      key: UniqueKey(),
      task: task,
      keyboard: keyboard,
    );
    WidgetsBinding.instance.scheduleFrame();
    await WidgetsBinding.instance.endOfFrame;
  }

  /// Frames whose end was not reported yet, by number: when they began.
  final _open = <int, (int, Completer<int?>)>{};

  void _timings(List<FrameTiming> timings) {
    for (final t in timings) {
      final (begun, done) = _open.remove(t.frameNumber) ?? (0, null);
      // Only the length is taken from the engine: its clock may be another
      // one. The callback runs a moment after the start, so this is never
      // shorter than the truth.
      done?.complete(
        begun +
            t.timestampInMicroseconds(FramePhase.rasterFinish) -
            t.timestampInMicroseconds(FramePhase.buildStart),
      );
    }
  }

  @override
  Future<int?> frameShowing(bool Function() shown) {
    final done = Completer<int?>();
    final binding = WidgetsBinding.instance;
    var tries = 0;
    void next() {
      var begun = 0;
      binding
        ..scheduleFrameCallback((_) => begun = Timeline.now)
        ..addPostFrameCallback((_) {
          if (!shown()) return ++tries < 300 ? next() : done.complete(null);
          _open[binding.platformDispatcher.frameData.frameNumber] = (
            begun,
            done,
          );
        });
    }

    next();
    return done.future.timeout(
      const Duration(seconds: 10),
      onTimeout: () => null,
    );
  }
}
