// O2-165 · the piano pilot with a virtual keyboard, on a simulator or an
// emulator. Not part of the app: piano stays closed and no lesson opens.
//
// Nothing has to be touched while it runs (about five minutes), but the screen
// has to stay on and the app in front: without frames there is nothing to
// measure. Android emulator:
//
//   adb shell svc power stayon true
//   flutter run --debug -t tool/piano_pilot_probe.dart -d <device>
//
// The profile build has no virtual keyboard of its own; `tool/desk/keyboard.py`
// lends it the one of the debug build. Which build answers for the time from
// the key to the frame: `tool/desk/README.md`, "The two builds of the piano".
//
// iPhone simulator, where iOS allows the virtual keyboard only to an app with
// the background mode "audio"; it goes into the BUILT copy, never into
// ios/Runner/Info.plist (this way was not tried before 2026-12-24):
//
//   flutter build ios --simulator --debug -t tool/piano_pilot_probe.dart
//   A=build/ios/iphonesimulator/Runner.app
//   /usr/libexec/PlistBuddy -c "Add :UIBackgroundModes array" \
//     -c "Add :UIBackgroundModes:0 string audio" $A/Info.plist
//   codesign --force --sign - --preserve-metadata=entitlements $A
//   xcrun simctl install <id> $A
//   xcrun simctl spawn <id> log stream --level debug \
//     --predicate 'eventMessage CONTAINS "PIANO_PILOT"' > pilot-ios.log &
//   sleep 3
//   xcrun simctl launch <id> com.yulalab.ostinato
//
// `FAIL keyboard found · the system refused the virtual keyboard: …-10844…`:
// the background mode did not arrive in the installed copy. Every line contains
// `PIANO_PILOT`; the last one is `PIANO_PILOT DONE passed=<n> failed=<m>`.
// Nothing ends by itself after it: quit `flutter run`, or stop the log by its
// own process number. What is measured, and the limits,
// written down before the first run: `tool/piano_pilot/pilot.dart`.
// ignore_for_file: avoid_print
import 'dart:async';
import 'dart:developer' show Timeline;
import 'dart:io' show Platform;
import 'dart:ui' show FramePhase, FrameTiming;

import 'package:flutter/foundation.dart' show kProfileMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/design/ostinato_theme.dart';
import 'package:ostinato/app/midi/midi_input_port.dart';
import 'package:ostinato/app/midi/midi_keyboard.dart';
import 'package:ostinato/app/piano/piano_task.dart';
import 'package:ostinato/app/piano/piano_task_screen.dart';
import 'package:ostinato/app/practice/loop/rust_bridge_loader.dart';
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
  say('BUILD ${stage.build}');
  try {
    await loadRustBridge();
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
  String get build => kProfileMode ? 'profile' : 'debug';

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
    await WidgetsBinding.instance.endOfFrame.timeout(
      const Duration(seconds: 20),
    );
  }

  /// Frames whose end was not reported yet, by number: when they began.
  final _open = <int, List<(int, Completer<PilotFrame?>)>>{};

  void _timings(List<FrameTiming> timings) {
    for (final t in timings) {
      // Only the length is taken from the engine: its clock may be another
      // one. The callback runs a moment after the start, so this is never
      // shorter than the truth.
      final length =
          t.timestampInMicroseconds(FramePhase.rasterFinish) -
          t.timestampInMicroseconds(FramePhase.buildStart);
      for (final (begun, done)
          in _open.remove(t.frameNumber) ??
              const <(int, Completer<PilotFrame?>)>[]) {
        if (!done.isCompleted) {
          done.complete((beganUs: begun, endUs: begun + length));
        }
      }
    }
  }

  @override
  Future<PilotFrame?> frameShowing(bool Function() shown) {
    final done = Completer<PilotFrame?>();
    final binding = WidgetsBinding.instance;
    var tries = 0;
    void next() {
      var begun = 0;
      binding
        ..scheduleFrameCallback((_) => begun = Timeline.now)
        ..addPostFrameCallback((_) {
          if (!shown()) return ++tries < 300 ? next() : done.complete(null);
          (_open[binding.platformDispatcher.frameData.frameNumber] ??= []).add((
            begun,
            done,
          ));
        });
    }

    next();
    return done.future.timeout(
      const Duration(seconds: 10),
      onTimeout: () => null,
    );
  }
}
