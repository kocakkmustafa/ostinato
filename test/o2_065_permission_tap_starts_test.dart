// O2-065: the tap that gives the microphone permission starts listening.
//
// The system's permission window takes the foreground for a moment. On Android
// the native audio owner then moves to a new context (MainActivity.onPause ->
// PracticeAudioArbiter.foreground), without a fence from Dart. The real root,
// gate, controllers and channel adapters run here over a native side that does
// exactly that; a real microphone and a real window are the emulator's part.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motion_account/motion_account.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/audio/guitar_note_observation_controller.dart';
import 'package:ostinato/app/audio/mic_permission_gate.dart';
import 'package:ostinato/app/audio/native_audio_arbiter_channel.dart';
import 'package:ostinato/app/audio/practice_audio_root.dart';
import 'package:ostinato/app/practice/setup/audio_environment.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';
import 'package:ostinato/app/practice/setup/setup_wizard_screen.dart';
import 'package:ostinato/app/screens/guitar_note_observation_screen.dart';
import 'package:ostinato/app/tuner/tuner_screen.dart';
import 'package:permission_handler/permission_handler.dart';

import 'support/practice_host.dart';

const _capture = MethodChannel('com.yulalab.ostinato/audio_capture');
const _captureEvents = MethodChannel(
  'com.yulalab.ostinato/audio_capture/events',
);
const _arbiter = MethodChannel('com.yulalab.ostinato/practice_audio_v1');
const _settings = MethodChannel('flutter.baseflow.com/permissions/methods');
final _token = 'a' * 32;

/// The native side of Android: PracticeAudioArbiter and the capture
/// coordinator, as far as a start and a loss of foreground touch them.
final class _Phone {
  _Phone(this.tester) {
    final m = tester.binding.defaultBinaryMessenger;
    m.setMockMethodCallHandler(_arbiter, _onArbiter);
    m.setMockMethodCallHandler(_captureEvents, (_) async => null);
    m.setMockMethodCallHandler(_capture, _onCapture);
    m.setMockMethodCallHandler(_settings, (call) async {
      switch (call.method) {
        case 'openAppSettings':
          ++settingsOpened;
          return true;
        case 'requestPermissions':
          // The controller asks again after a grant: no window, granted.
          return {
            for (final p in call.arguments as List)
              p: PermissionStatus.granted.index,
          };
      }
      return null;
    });
    addTearDown(() {
      for (final c in [_arbiter, _captureEvents, _capture, _settings]) {
        m.setMockMethodCallHandler(c, null);
      }
    });
  }

  final WidgetTester tester;
  int context = 0;
  int revision = 0;
  int windows = 0;
  int settingsOpened = 0;
  bool readable = true;
  final starts = <String>[];
  String? running;

  Map<String, Object?> _state() => {
    'schemaVersion': 1,
    'ownerToken': _token,
    'engineGeneration': 1,
    'contextGeneration': context,
    'stateRevision': revision,
    'activeSide': null,
    'activeLeaseGeneration': null,
    'inputPhase': running == null ? 'clear' : 'running',
    'outputPhase': 'clear',
    'inputReleased': running == null,
    'outputReleased': true,
    'sessionReleased': true,
    'nativeOperationInFlight': false,
    'requiresExplicitRetry': false,
    'allClear': running == null,
  };

  Future<Object?> _onArbiter(MethodCall call) async {
    switch (call.method) {
      case 'bind':
        return {
          'schemaVersion': 1,
          'ownerToken': _token,
          'engineGeneration': 1,
          'contextGeneration': context,
          'stateRevision': revision,
        };
      case 'readAllAudioState':
        if (!readable) throw PlatformException(code: 'audio_state_unknown');
        return _state();
      case 'fenceContext':
        if ((call.arguments as Map)['contextGeneration'] != context) {
          throw PlatformException(code: 'stale_audio_context');
        }
        ++context;
        ++revision;
        return {
          'status': 'closed',
          'contextGeneration': context,
          'stateRevision': revision,
          'snapshot': _state(),
        };
    }
    throw PlatformException(code: 'unexpected_${call.method}');
  }

  Future<Object?> _onCapture(MethodCall call) async {
    final args = call.arguments is Map ? call.arguments as Map : const {};
    switch (call.method) {
      case 'ready':
        return true;
      case 'start':
        if (args['contextGeneration'] != context) {
          throw PlatformException(code: 'capture_context_stale');
        }
        running = args['attemptId'] as String;
        ++revision;
        starts.add('${args['sessionMode'] ?? 'record'}');
        return null;
      case 'stop':
        if (running != null) ++revision;
        running = null;
        return null;
      case 'closeState':
        return {
          'phase': running == null ? 'clear' : 'running',
          'attemptId': running,
          'attemptInFlight': false,
          'resourcesReleased': running == null,
          'requiresExplicitRetry': false,
        };
    }
    return null;
  }

  /// Activity.onPause, and the lifecycle message Flutter gets for it.
  void loseForeground() {
    ++context;
    ++revision;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  }

  void regainForeground() {
    ++revision;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  }

  /// The permission window. Its answer reaches Dart before the app is in front
  /// again, as on a phone (onRequestPermissionsResult precedes onResume).
  void permissionWindow(PermissionStatus answer) {
    MicPermissionGate.knownGranted = false;
    MicPermissionGate.status = () async => PermissionStatus.denied;
    MicPermissionGate.request = () async {
      ++windows;
      loseForeground();
      await Future<void>.delayed(const Duration(milliseconds: 500));
      Timer(const Duration(milliseconds: 50), regainForeground);
      return answer;
    };
    addTearDown(() {
      MicPermissionGate.resetForTest();
      MicPermissionGate.knownGranted = true;
    });
  }
}

final class _Probe extends AudioEnvironmentProbe {
  const _Probe();
  @override
  Future<AudioEnvironment> read() async => AudioEnvironment.unknown;
}

/// Longer than the window, the gate's quiet time and every channel call.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 40; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _tap(WidgetTester tester, String key) async {
  final found = find.byKey(Key(key));
  await tester.ensureVisible(found);
  await tester.pump();
  await tester.tap(found);
}

/// [screen] is built after the native side is there: a controller reads it at
/// once.
Future<_Phone> _open(WidgetTester tester, Widget Function() screen) async {
  tester.view.physicalSize = const Size(420, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final phone = _Phone(tester);
  final home = screen();
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  final user = ValueNotifier<String?>(null);
  final phase = ValueNotifier(MotionIdentityPhase.signedOut);
  addTearDown(user.dispose);
  addTearDown(phase.dispose);
  await tester.pumpWidget(
    OstinatoAudioRoot(
      userId: user,
      phase: phase,
      testCaptureArbiter: NativeAudioArbiterChannel(),
      builder: (host) => host.wrap(
        builder: (observer) => practiceHost(home, observers: [observer]),
      ),
    ),
  );
  await _settle(tester);
  return phone;
}

Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await _settle(tester);
}

/// Unmounts also after a failed expectation: the audio owner of one test must
/// not hold up the next one.
void _case(String name, Future<void> Function(WidgetTester tester) body) =>
    testWidgets(name, (tester) async {
      try {
        await body(tester);
      } finally {
        await _close(tester);
      }
    });

GuitarNoteObservationController _observer() => GuitarNoteObservationController(
  config: GuitarObservationConfig.fromJson(
    jsonDecode(
          File('assets/config/guitar-observation.v2.json').readAsStringSync(),
        )
        as Map<String, dynamic>,
  ),
);

Widget _wizard(SetupStep step) => SetupWizardScreen(
  start: step,
  store: MemorySetupProfileStore(),
  environment: const _Probe(),
);

const _missing = 'Microphone permission is missing.';

void main() {
  setUp(resetAudioCaptureCoordinatorForTest);

  _case('tuner: the tap that gives the permission starts listening', (
    tester,
  ) async {
    final phone = await _open(tester, TunerScreen.new);
    phone.permissionWindow(PermissionStatus.granted);
    await _tap(tester, 'tuner-start-stop');
    await _settle(tester);
    expect(phone.starts, ['record']);
    expect(phone.running, isNotNull);
    expect(phone.windows, 1);
    await _close(tester);
    expect(phone.running, isNull);
  });

  for (final (step, mode) in [
    (SetupStep.room, 'record'),
    (SetupStep.latency, 'playAndRecord'),
  ]) {
    _case('setup, ${step.name}: the same tap starts the measurement', (
      tester,
    ) async {
      final phone = await _open(tester, () => _wizard(step));
      phone.permissionWindow(PermissionStatus.granted);
      await _tap(tester, 'setup-primary');
      await _settle(tester);
      expect(phone.starts, [mode]);
    });
  }

  _case('note observer: the same tap starts it', (tester) async {
    late final GuitarNoteObservationController observer;
    final phone = await _open(
      tester,
      () => GuitarNoteObservationScreen(controller: observer = _observer()),
    );
    await _tap(tester, 'note-session-acknowledge');
    await _settle(tester);
    phone.permissionWindow(PermissionStatus.granted);
    await _tap(tester, 'observation-start-stop');
    await _settle(tester);
    expect(phone.starts, ['record']);
    await _close(tester);
    observer.dispose();
    await _settle(tester);
  });

  _case('permission already given: the first tap after another window '
      'took the foreground starts too', (tester) async {
    final phone = await _open(tester, TunerScreen.new);
    phone.loseForeground();
    await tester.pump(const Duration(milliseconds: 300));
    phone.regainForeground();
    await _settle(tester);
    expect(phone.starts, isEmpty, reason: 'only a tap starts');
    await _tap(tester, 'tuner-start-stop');
    // A second tap while the native state is read opens nothing of its own.
    await tester.tap(find.byKey(const Key('tuner-start-stop')));
    await _settle(tester);
    expect(phone.starts, ['record']);
  });

  _case('a real loss of foreground still closes it and never restarts '
      'by itself; the next tap works', (tester) async {
    final phone = await _open(tester, TunerScreen.new);
    phone.permissionWindow(PermissionStatus.granted);
    await _tap(tester, 'tuner-start-stop');
    await _settle(tester);
    expect(phone.running, isNotNull);

    phone.loseForeground();
    await _settle(tester);
    expect(phone.running, isNull);
    phone.regainForeground();
    await _settle(tester);
    await _settle(tester);
    expect(phone.starts, hasLength(1));

    await _tap(tester, 'tuner-start-stop');
    await _settle(tester);
    expect(phone.starts, hasLength(2));
  });

  _case('the app goes to the background with the window open: nothing '
      'starts', (tester) async {
    final phone = await _open(tester, TunerScreen.new);
    phone.permissionWindow(PermissionStatus.granted);
    await _tap(tester, 'tuner-start-stop');
    await tester.pump(const Duration(milliseconds: 100));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await _settle(tester);
    expect(phone.starts, isEmpty);
  });

  _case('a native state that cannot be read ends the tap with an '
      'open text, not with a start', (tester) async {
    final phone = await _open(tester, TunerScreen.new);
    phone
      ..loseForeground()
      ..regainForeground()
      ..readable = false;
    await _tap(tester, 'tuner-start-stop');
    await _settle(tester);
    expect(phone.starts, isEmpty);
    expect(
      find.textContaining('The microphone stopped or could not open'),
      findsOneWidget,
    );
    phone.readable = true; // so that the owner can close
  });

  _case('tuner refused: says the permission is missing and how to give '
      'it; refused for good: the way to Settings works', (tester) async {
    final phone = await _open(tester, TunerScreen.new);
    phone.permissionWindow(PermissionStatus.denied);
    await _tap(tester, 'tuner-start-stop');
    await _settle(tester);
    expect(phone.starts, isEmpty);
    expect(phone.windows, 1);
    expect(find.textContaining(_missing), findsOneWidget);
    expect(find.text('Open Settings'), findsNothing);

    phone.permissionWindow(PermissionStatus.permanentlyDenied);
    await _tap(tester, 'tuner-start-stop');
    await _settle(tester);
    expect(phone.windows, 2);
    expect(find.textContaining('Microphone access is off.'), findsOneWidget);
    await tester.tap(find.text('Open Settings'));
    await _settle(tester);
    expect(phone.settingsOpened, 1);
  });

  _case('note observer refused: says the permission is missing', (
    tester,
  ) async {
    late final GuitarNoteObservationController observer;
    final phone = await _open(
      tester,
      () => GuitarNoteObservationScreen(controller: observer = _observer()),
    );
    await _tap(tester, 'note-session-acknowledge');
    await _settle(tester);
    phone.permissionWindow(PermissionStatus.denied);
    await _tap(tester, 'observation-start-stop');
    await _settle(tester);
    expect(find.textContaining(_missing), findsOneWidget);
    expect(phone.starts, isEmpty);
    await _close(tester);
    observer.dispose();
    await _settle(tester);
  });

  for (final step in [SetupStep.room, SetupStep.latency]) {
    _case('setup, ${step.name}, refused: names the permission and opens '
        'Settings', (tester) async {
      final phone = await _open(tester, () => _wizard(step));
      phone.permissionWindow(PermissionStatus.permanentlyDenied);
      await _tap(tester, 'setup-primary');
      await _settle(tester);
      expect(phone.starts, isEmpty);
      expect(
        find.text('Microphone access is off. You can allow it in Settings.'),
        findsOneWidget,
      );
      await _tap(tester, 'setup-open-settings');
      await _settle(tester);
      expect(phone.settingsOpened, 1);
    });
  }

  _case('a read that never answers holds the tap for a moment only', (
    tester,
  ) async {
    MicPermissionGate.knownGranted = true;
    var starts = 0;
    Future<void> tap() => MicPermissionGate.run(
      mounted: () => true,
      mint: () => null,
      refresh: () => Completer<void>().future,
      start: (_) async => ++starts,
    );
    unawaited(tap());
    unawaited(tap());
    await tester.pump(MicPermissionGate.statusTimeout);
    await tester.pump();
    expect(starts, 1, reason: 'the second tap joined nothing and opened none');
    unawaited(tap());
    await tester.pump(MicPermissionGate.statusTimeout);
    await tester.pump();
    expect(starts, 2);
  });
}
