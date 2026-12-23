// Start, stop, start again: the second start opens at its first tap.
//
// The iOS audio owner raises its state revision for every claim and every phase
// of a capture, and says nothing to Dart about it. A capture action is checked
// against the exact snapshot it was made from, so an action made from the
// snapshot of before the last capture is refused. The real root, gate,
// controllers and channel adapters run here over a native side that counts a
// start and a stop the way the iOS owner does, and a loss of foreground the way
// the Android owner does (there the permission window alone moves the context).
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motion_account/motion_account.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/audio/guitar_note_observation_controller.dart';
import 'package:ostinato/app/audio/mic_permission_gate.dart';
import 'package:ostinato/app/audio/native_audio_arbiter_channel.dart';
import 'package:ostinato/app/audio/practice_audio_root.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/practice/loop/practice_loop_screen.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/setup/audio_environment.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';
import 'package:ostinato/app/practice/setup/setup_wizard_screen.dart';
import 'package:ostinato/app/screens/guitar_note_observation_screen.dart';
import 'package:ostinato/app/tuner/tuner_analysis.dart';
import 'package:ostinato/app/tuner/tuner_controller.dart';
import 'package:ostinato/app/tuner/tuner_screen.dart';
import 'package:ostinato_audio/ostinato_audio.dart';
import 'package:permission_handler/permission_handler.dart';

import 'support/practice_host.dart';

const _capture = MethodChannel('com.yulalab.ostinato/audio_capture');
const _captureEvents = MethodChannel(
  'com.yulalab.ostinato/audio_capture/events',
);
const _arbiter = MethodChannel('com.yulalab.ostinato/practice_audio_v1');
const _permissions = MethodChannel('flutter.baseflow.com/permissions/methods');
final _token = 'a' * 32;

final class _Phone {
  _Phone(this.tester) {
    _current = this;
    final m = tester.binding.defaultBinaryMessenger;
    m.setMockMethodCallHandler(_arbiter, _onArbiter);
    m.setMockMethodCallHandler(_captureEvents, (_) async => null);
    m.setMockMethodCallHandler(_capture, _onCapture);
    m.setMockMethodCallHandler(
      _permissions,
      (call) async => call.method == 'requestPermissions'
          ? {
              for (final p in call.arguments as List)
                p: PermissionStatus.granted.index,
            }
          : null,
    );
    addTearDown(() {
      _current = null;
      for (final c in [_arbiter, _captureEvents, _capture, _permissions]) {
        m.setMockMethodCallHandler(c, null);
      }
    });
  }

  static _Phone? _current;
  final WidgetTester tester;
  int context = 0;
  int revision = 0;
  int reads = 0;
  bool readable = true;
  bool silent = false;

  /// Holds the answer to a state read, a native start or a route fence.
  Completer<void>? holdRead;
  Completer<void>? holdStart;
  Completer<void>? holdFence;

  /// Runs while a state is read, before its answer.
  void Function()? duringRead;
  final starts = <String>[];
  String? running;
  int _rate = 0;
  int _heardUs = 0;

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
        ++reads;
        if (silent) return Completer<Object?>().future;
        if (!readable) throw PlatformException(code: 'audio_state_unknown');
        final hook = duringRead;
        duringRead = null;
        hook?.call();
        await holdRead?.future;
        return _state();
      case 'fenceContext':
        if ((call.arguments as Map)['contextGeneration'] != context) {
          throw PlatformException(code: 'stale_audio_context');
        }
        ++context;
        ++revision;
        await holdFence?.future;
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
        _rate = args['sampleRate'] as int;
        unawaited(
          _event({'type': 'routeChanged', 'route': 'ios:MicrophoneBuiltIn'}),
        );
        revision += 3; // the claim, starting, running
        starts.add('${args['sessionMode'] ?? 'record'}');
        await holdStart?.future;
        return null;
      case 'stop':
        if (running != null) revision += 3; // closing, clear, claim released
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

  Future<void> _event(Map<String, Object?> event) =>
      tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        _captureEvents.name,
        const StandardMethodCodec().encodeSuccessEnvelope({
          'attemptId': running,
          ...event,
        }),
        (_) {},
      );

  /// 50 ms of a quiet room, while the microphone runs.
  void hear() {
    if (running == null) return;
    final samples = Float64List(_rate ~/ 20)..fillRange(0, _rate ~/ 20, .0005);
    unawaited(
      _event({
        'type': 'chunk',
        'samples': samples,
        'sampleRate': _rate,
        't': _heardUs += 50000,
      }),
    );
  }

  void loseForeground() {
    running = null;
    ++context;
    ++revision;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  }

  void regainForeground() {
    ++revision;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  }
}

/// Half a second by default: the tuner is still calibrating then, so no
/// analysis runs in a real isolate the fake clock would not wait for.
Future<void> _settle(WidgetTester tester, {int steps = 10}) async {
  for (var i = 0; i < steps; i++) {
    _Phone._current?.hear();
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _tap(WidgetTester tester, String key) async {
  final found = find.byKey(Key(key));
  await tester.ensureVisible(found);
  await tester.pump();
  await tester.tap(found);
  await _settle(tester);
}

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

/// Unmounts also after a failed expectation: the audio owner of one test must
/// not hold up the next one.
void _case(String name, Future<void> Function(WidgetTester tester) body) =>
    testWidgets(name, (tester) async {
      try {
        await body(tester);
      } finally {
        await tester.pumpWidget(const SizedBox());
        await _settle(tester, steps: 40);
      }
    });

final class _NoProgress implements V1PracticeProgress {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      Future<Map<String, V1PracticeRecord>>.value({});
}

Widget _practice() => PracticeLoopScreen(
  lesson: V1Lesson.fromJson(
    jsonDecode(File('content/v1/gtr/gtr-s1-m02-02.json').readAsStringSync()),
  ),
  progress: _NoProgress(),
);

Widget _roomStep() => SetupWizardScreen(
  start: SetupStep.room,
  store: MemorySetupProfileStore(),
  environment: const _NoProbe(),
);

final class _NoProbe extends AudioEnvironmentProbe {
  const _NoProbe();
  @override
  Future<AudioEnvironment> read() async => AudioEnvironment.unknown;
}

/// A headset source whose close takes until [closed] is completed.
final class _SlowCloseSource implements AudioSource {
  final closed = Completer<void>();
  final _status = StreamController<AudioSurfaceState>.broadcast();
  @override
  Stream<AudioChunk> get chunks => const Stream.empty();
  @override
  Stream<AudioSurfaceState> get status => _status.stream;
  @override
  Future<void> start({required int sampleRate}) async =>
      _status.add(const AudioCalibrating(AudioRoute.wiredHeadset));
  @override
  Future<void> stop() => closed.future;
}

void main() {
  setUp(() {
    resetAudioCaptureCoordinatorForTest();
    MicPermissionGate.knownGranted = true;
  });

  _case('tuner: every start after a stop opens at its first tap', (
    tester,
  ) async {
    final phone = await _open(tester, TunerScreen.new);
    for (var run = 1; run <= 3; run++) {
      await _tap(tester, 'tuner-start-stop');
      expect(phone.starts, hasLength(run));
      expect(phone.running, isNotNull);
      await _tap(tester, 'tuner-start-stop');
      expect(phone.running, isNull);
    }
    expect(phone.starts, everyElement('record'));
  });

  _case('practice: every start after a stop opens at its first tap', (
    tester,
  ) async {
    final phone = await _open(tester, _practice);
    for (var run = 1; run <= 3; run++) {
      await _tap(tester, 'practice-start');
      expect(phone.starts, hasLength(run));
      expect(phone.running, isNotNull);
      await _settle(tester, steps: 40); // no click anchor arrives here
      await _tap(tester, 'practice-stop');
      expect(phone.running, isNull);
    }
    expect(phone.starts, everyElement('playAndRecord'));
  });

  _case('practice: a changed input still ends it, the next tap starts again', (
    tester,
  ) async {
    final phone = await _open(tester, _practice);
    await _tap(tester, 'practice-start');
    await _settle(tester, steps: 40);
    expect(find.byKey(const Key('practice-stop')), findsOneWidget);
    // The native owner closes the capture itself and says why.
    await phone._event({'type': 'interrupted', 'reason': 'input_changed'});
    phone
      ..running = null
      ..revision += 3
      ..context += 1;
    await _settle(tester);
    expect(find.byKey(const Key('practice-failure')), findsOneWidget);
    expect(phone.starts, hasLength(1), reason: 'nothing restarts by itself');
    await _tap(tester, 'practice-start');
    expect(phone.starts, hasLength(2));
  });

  _case('note observer: a start after a stop opens at its first tap', (
    tester,
  ) async {
    late final GuitarNoteObservationController observer;
    final phone = await _open(
      tester,
      () => GuitarNoteObservationScreen(
        controller: observer = GuitarNoteObservationController(
          config: GuitarObservationConfig.fromJson(
            jsonDecode(
                  File(
                    'assets/config/guitar-observation.v2.json',
                  ).readAsStringSync(),
                )
                as Map<String, dynamic>,
          ),
        ),
      ),
    );
    await _tap(tester, 'note-session-acknowledge');
    await _tap(tester, 'observation-start-stop');
    expect(phone.starts, hasLength(1));
    expect(phone.running, isNotNull);
    await _tap(tester, 'observation-start-stop');
    expect(phone.running, isNull);
    await _tap(tester, 'observation-start-stop');
    expect(phone.starts, hasLength(2));
    await _tap(tester, 'observation-start-stop');

    // The preparation is withdrawn while the state is read.
    final hold = phone.holdRead = Completer<void>();
    await _tap(tester, 'observation-start-stop');
    phone.holdRead = null;
    await _tap(tester, 'note-session-after-break');
    hold.complete();
    await _settle(tester);
    expect(phone.starts, hasLength(2));
    await tester.pumpWidget(const SizedBox());
    await _settle(tester, steps: 40);
    observer.dispose();
    await _settle(tester);
  });

  _case('the tap that gives the permission starts, although the permission '
      'window moved the native context', (tester) async {
    final phone = await _open(tester, TunerScreen.new);
    MicPermissionGate.knownGranted = false;
    MicPermissionGate.status = () async => PermissionStatus.denied;
    MicPermissionGate.request = () async {
      phone.loseForeground();
      await Future<void>.delayed(const Duration(milliseconds: 500));
      Timer(const Duration(milliseconds: 50), phone.regainForeground);
      return PermissionStatus.granted;
    };
    addTearDown(() {
      MicPermissionGate.resetForTest();
      MicPermissionGate.knownGranted = true;
    });
    await _tap(tester, 'tuner-start-stop');
    await _settle(tester, steps: 30);
    expect(phone.starts, ['record']);
  });

  _case('the app goes to the background while the state is read: nothing '
      'starts, also not later; the next tap does', (tester) async {
    final phone = await _open(tester, TunerScreen.new);
    phone.duringRead = () {
      phone.loseForeground();
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
        ..handleAppLifecycleStateChanged(AppLifecycleState.paused);
    };
    await _tap(tester, 'tuner-start-stop');
    expect(phone.starts, isEmpty);
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    phone.regainForeground();
    await _settle(tester);
    expect(phone.starts, isEmpty);
    await _tap(tester, 'tuner-start-stop');
    expect(phone.starts, ['record']);
  });

  _case('background and back while the state is read: that tap is over', (
    tester,
  ) async {
    final phone = await _open(tester, TunerScreen.new);
    phone.duringRead = () {
      phone.loseForeground();
      phone.regainForeground();
    };
    await _tap(tester, 'tuner-start-stop');
    expect(phone.starts, isEmpty);
    await _tap(tester, 'tuner-start-stop');
    expect(phone.starts, ['record']);
  });

  _case('another screen opened and closed while the state is read: that tap '
      'is over', (tester) async {
    final phone = await _open(tester, TunerScreen.new);
    final hold = phone.holdRead = Completer<void>();
    await _tap(tester, 'tuner-start-stop');
    final navigator = tester.state<NavigatorState>(find.byType(Navigator).last);
    phone.holdRead = null;
    unawaited(
      navigator.push(MaterialPageRoute<void>(builder: (_) => const Scaffold())),
    );
    await _settle(tester);
    navigator.pop();
    await _settle(tester);
    hold.complete();
    await _settle(tester);
    expect(phone.starts, isEmpty);
    await _tap(tester, 'tuner-start-stop');
    expect(phone.starts, ['record']);
  });

  _case('a second tap while the native start is under way does not end it', (
    tester,
  ) async {
    final phone = await _open(tester, TunerScreen.new);
    final press = tester
        .widget<ButtonStyleButton>(find.byKey(const Key('tuner-start-stop')))
        .onPressed!;
    final hold = phone.holdStart = Completer<void>();
    press();
    await _settle(tester);
    expect(phone.starts, ['record']);
    press(); // the callback of the frame before the start
    await _settle(tester);
    hold.complete();
    await _settle(tester);
    expect(phone.starts, ['record']);
    expect(phone.running, isNotNull);
  });

  _case('a tap while the route fence is still open waits for it', (
    tester,
  ) async {
    final phone = await _open(tester, () => const Scaffold());
    final hold = phone.holdFence = Completer<void>();
    unawaited(
      tester
          .state<NavigatorState>(find.byType(Navigator).last)
          .push(MaterialPageRoute<void>(builder: (_) => const TunerScreen())),
    );
    await _settle(tester);
    await _tap(tester, 'tuner-start-stop');
    expect(phone.starts, isEmpty);
    phone.holdFence = null;
    hold.complete();
    await _settle(tester);
    expect(phone.starts, ['record']);
  });

  _case('a headset change while nothing runs does not cost the next tap', (
    tester,
  ) async {
    final phone = await _open(tester, TunerScreen.new);
    ++phone.context;
    ++phone.revision;
    await _tap(tester, 'tuner-start-stop');
    expect(phone.starts, ['record']);
  });

  _case('setup: measured again opens at the first tap', (tester) async {
    final phone = await _open(tester, _roomStep);
    await _tap(tester, 'setup-primary');
    await _settle(tester, steps: 400);
    expect(phone.starts, hasLength(1));
    expect(phone.running, isNull, reason: 'the measurement has ended');
    await _tap(tester, 'setup-secondary');
    expect(phone.starts, hasLength(2));
  });

  _case('setup: a step left while the state is read does not measure', (
    tester,
  ) async {
    final phone = await _open(tester, _roomStep);
    final hold = phone.holdRead = Completer<void>();
    await _tap(tester, 'setup-primary');
    phone.holdRead = null;
    await _tap(tester, 'setup-skip');
    hold.complete();
    await _settle(tester);
    expect(phone.starts, isEmpty);
    await _tap(tester, 'setup-primary');
    expect(phone.starts, ['playAndRecord'], reason: 'the next step measures');
  });

  test(
    'gate: one read at a time, one start for it, none after a false',
    () async {
      final read = Completer<bool>();
      var reads = 0;
      var starts = 0;
      Future<void> tap(Future<bool>? Function() refresh) =>
          MicPermissionGate.run(
            mounted: () => true,
            mint: () => null,
            refresh: refresh,
            start: (_) async => ++starts,
          );
      Future<bool> pending() {
        ++reads;
        return read.future;
      }

      final first = tap(pending);
      await tap(pending);
      expect((reads, starts), (1, 0));
      read.complete(true);
      await first;
      expect((reads, starts), (1, 1));
      await tap(() async => false);
      expect(starts, 1);
      await tap(() => null);
      expect(starts, 2);
    },
  );

  _case('a state that moves on after the tap is still refused', (tester) async {
    final phone = await _open(tester, TunerScreen.new);
    // The first read belongs to the tap, the second one to its preflight.
    phone.duringRead = () => phone.duringRead = () => ++phone.revision;
    await _tap(tester, 'tuner-start-stop');
    expect(phone.starts, isEmpty);
    await _tap(tester, 'tuner-start-stop');
    expect(phone.starts, ['record']);
  });

  _case('a state that cannot be read starts nothing', (tester) async {
    final phone = await _open(tester, TunerScreen.new);
    phone.readable = false;
    await _tap(tester, 'tuner-start-stop');
    expect(phone.starts, isEmpty);
    phone.readable = true;
    await _tap(tester, 'tuner-start-stop');
    expect(phone.starts, ['record']);
  });

  _case('a read that never answers does not hold the tap for good', (
    tester,
  ) async {
    final phone = await _open(tester, TunerScreen.new);
    phone.silent = true;
    await _tap(tester, 'tuner-start-stop');
    expect(phone.starts, isEmpty);
    phone.silent = false; // the start's own preflight is answered
    await tester.pump(const Duration(seconds: 3));
    await _settle(tester);
    expect(phone.starts, ['record']);
  });

  group('tuner start button', () {
    Future<void> show(WidgetTester tester, TunerController controller) async {
      tester.view.physicalSize = const Size(420, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        practiceHost(TunerScreen(controller: controller)),
      );
      await tester.pump();
    }

    bool enabled(WidgetTester tester) =>
        tester
            .widget<ButtonStyleButton>(
              find.byKey(const Key('tuner-start-stop')),
            )
            .onPressed !=
        null;

    testWidgets('stopped while an analysis runs: enabled when it ends', (
      tester,
    ) async {
      final source = FakeAudioSource();
      final analysis = Completer<TunerAnalysis>();
      final controller = TunerController(
        source: source,
        analyzer: (_, _, _, _) => analysis.future,
      );
      await show(tester, controller);
      await tester.tap(find.byKey(const Key('tuner-start-stop')));
      await tester.pump();
      source.pushChunk(List<double>.filled(44100, 0.0005));
      await tester.pump();
      for (var i = 0; i < 8; i++) {
        source.pushChunk(List<double>.filled(44100 ~/ 4, 0.001));
        await tester.pump();
      }
      expect(controller.phase, TunerPhase.listening);
      await tester.tap(find.byKey(const Key('tuner-start-stop')));
      await tester.pump();
      expect(controller.isActive, isFalse);
      expect(enabled(tester), isFalse, reason: 'the analysis still runs');

      analysis.complete(
        const TunerAnalysis.refused(TunerRefusal.insufficientSamples),
      );
      await tester.pump();
      await tester.pump();
      expect(controller.canStart, isTrue);
      expect(enabled(tester), isTrue);
      await tester.tap(find.byKey(const Key('tuner-start-stop')));
      await tester.pump();
      expect(controller.isActive, isTrue);

      await tester.pumpWidget(const SizedBox());
      controller.dispose();
      await source.dispose();
    });

    testWidgets('closed by the tuner itself: told when the close has ended', (
      tester,
    ) async {
      final source = _SlowCloseSource();
      final controller = TunerController(source: source);
      await show(tester, controller);
      await tester.tap(find.byKey(const Key('tuner-start-stop')));
      await tester.pump();
      await tester.pump();
      expect(controller.phase, TunerPhase.unsupportedInput);
      var rebuilds = 0;
      controller.addListener(() => ++rebuilds);
      source.closed.complete();
      await tester.pump();
      expect(rebuilds, 1);

      await tester.pumpWidget(const SizedBox());
      controller.dispose();
      await source._status.close();
    });
  });
}
