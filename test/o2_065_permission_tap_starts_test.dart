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
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motion_account/motion_account.dart';
import 'package:ostinato/app/app_message_ids.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/account_connection.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/audio/guitar_note_observation_controller.dart';
import 'package:ostinato/app/audio/mic_permission_gate.dart';
import 'package:ostinato/app/audio/native_audio_arbiter_channel.dart';
import 'package:ostinato/app/audio/practice_audio_root.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/first_minutes/first_minutes_controller.dart';
import 'package:ostinato/app/first_minutes/first_minutes_copy.dart';
import 'package:ostinato/app/first_minutes/first_three_minutes_screen.dart';
import 'package:ostinato/app/motion_account_bootstrap.dart';
import 'package:ostinato/app/ostinato_paid_access.dart';
import 'package:ostinato/app/piano/piano_tuning_controller.dart';
import 'package:ostinato/app/piano/piano_tuning_screen.dart';
import 'package:ostinato/app/practice/loop/practice_loop_screen.dart';
import 'package:ostinato/app/practice/loop/practice_loop_chrome.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/practice_session_controller.dart';
import 'package:ostinato/app/practice/loop/reference_listen.dart';
import 'package:ostinato/app/practice/loop/reference_passage.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_practice_list_screen.dart';
import 'package:ostinato/app/practice/practice_audio_input.dart';
import 'package:ostinato/app/practice/setup/audio_environment.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';
import 'package:ostinato/app/practice/setup/setup_wizard_screen.dart';
import 'package:ostinato/app/screens/guitar_note_observation_screen.dart';
import 'package:ostinato/app/stage/ghost_policy.dart';
import 'package:ostinato/app/tuner/tuner_copy.dart';
import 'package:ostinato/app/tuner/tuner_screen.dart';
import 'package:ostinato/app/voice/voice_copy.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show User;

import 'support/piano_rig.dart';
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
          if (askingHangs) return Completer<Object?>().future;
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
  final phase = ValueNotifier(MotionIdentityPhase.signedOut);
  int context = 0;
  int revision = 0;
  int windows = 0;
  int settingsOpened = 0;

  /// How often an output asked for the audio.
  int reserved = 0;

  /// O2-057: the lease of a clip, while it plays or closes. Null [clipClose]:
  /// this phone plays nothing.
  Duration? clipClose;
  Map<String, Object?>? _clip;
  bool _clipClosing = false;
  bool readable = true;
  bool foreground = true;

  /// The state is not all-clear: a close is still on its way.
  bool closing = false;

  /// Runs while a state is read, before its answer.
  void Function()? duringRead;
  bool silent = false;

  /// The permission plugin never answers the controller's own question.
  bool askingHangs = false;

  /// iOS, and a route change on Android: the end of a capture moves the native
  /// context on, and nobody tells the app.
  bool contextMovesOnStop = false;

  /// Holds the answer whether an earlier microphone is closed.
  Completer<void>? closeRead;

  /// How long the microphone takes to close after a stop.
  Duration closeTime = Duration.zero;
  String? lastAttempt;
  final starts = <String>[];
  String? running;

  /// The next start gets no answer in time and stays held.
  bool failStart = false;

  /// The attempt that only a retry closes.
  String? held;
  int retries = 0;
  Duration retryTime = Duration.zero;

  Map<String, Object?> _state() => {
    'schemaVersion': 1,
    'ownerToken': _token,
    'engineGeneration': 1,
    'contextGeneration': context,
    'stateRevision': revision,
    'activeSide': _clip == null ? null : 'output',
    'activeLeaseGeneration': _clip?['leaseGeneration'],
    'inputPhase': held != null
        ? 'releasedAwaitingExplicitRetry'
        : closing
        ? 'closing'
        : (running == null ? 'clear' : 'running'),
    'outputPhase': _clip == null
        ? 'clear'
        : (_clipClosing ? 'closing' : 'playing'),
    'inputReleased': running == null && !closing,
    'outputReleased': _clip == null,
    'sessionReleased': _clip == null,
    'nativeOperationInFlight': closing || _clipClosing,
    'requiresExplicitRetry': held != null,
    'allClear': held == null && running == null && !closing && _clip == null,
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
        if (silent) return Completer<Object?>().future;
        if (!readable) throw PlatformException(code: 'audio_state_unknown');
        final hook = duringRead;
        duringRead = null;
        hook?.call();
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
      case 'stageReference':
        return {'assetId': 'ref-1'};
      case 'reserve':
        ++reserved;
        if (clipClose == null) break;
        _clip = {
          'leaseId': (call.arguments as Map)['leaseId'],
          'leaseGeneration': reserved,
        };
        return {..._clip!, 'status': 'reserved', 'stateRevision': ++revision};
      case 'startOutput':
        return {..._clip!, 'status': 'playing', 'stateRevision': ++revision};
      case 'closeAll':
        // PracticeAudioArbiter: the worker stops the sound, the reply does
        // not wait for it.
        _clipClosing = true;
        ++revision;
        Timer(clipClose!, () {
          _clip = null;
          _clipClosing = false;
          ++revision;
        });
        return {'status': 'pending', 'snapshot': _state()};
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
        if (!foreground) {
          throw PlatformException(code: 'not_foreground_or_permitted');
        }
        if (failStart) {
          failStart = false;
          held = args['attemptId'] as String;
          ++revision;
          throw PlatformException(code: 'capture_close_unconfirmed');
        }
        running = lastAttempt = args['attemptId'] as String;
        ++revision;
        starts.add('${args['sessionMode'] ?? 'record'}');
        return null;
      case 'retryStop':
        ++retries;
        await Future<void>.delayed(retryTime);
        held = null;
        ++revision;
        return null;
      case 'stop':
        if (held != null) {
          throw PlatformException(code: 'capture_close_unconfirmed');
        }
        if (running != null) {
          ++revision;
          if (contextMovesOnStop) ++context;
        }
        running = null;
        if (closeTime > Duration.zero) {
          closing = true;
          await Future<void>.delayed(closeTime);
          closing = false;
          ++revision;
        }
        return null;
      case 'closeState':
        await closeRead?.future;
        if (held != null) {
          return {
            'phase': 'releasedAwaitingExplicitRetry',
            'attemptId': held,
            'attemptInFlight': false,
            'resourcesReleased': true,
            'requiresExplicitRetry': true,
          };
        }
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
          ...event,
          'attemptId': lastAttempt,
        }),
        (_) {},
      );

  /// The capture clock goes on from one [play] to the next.
  int _playedMs = 0;

  /// Sound at the microphone: first the quiet room, then a string.
  Future<void> play({required int silentMs, required int loudMs}) async {
    for (var ms = 0; ms < silentMs + loudMs; ms += 100) {
      if (running == null) return;
      final level = ms < silentMs ? 0.0005 : 0.5;
      await _event({
        'type': 'chunk',
        'samples': Float64List.fromList([
          for (var i = 0; i < 4800; i++) i.isEven ? level : -level,
        ]),
        'sampleRate': 48000,
        't': 1000000 + _playedMs * 1000,
      });
      _playedMs += 100;
      await tester.pump(const Duration(milliseconds: 10));
    }
  }

  /// Activity.onPause, and the lifecycle message Flutter gets for it.
  void loseForeground() {
    foreground = false;
    running = null; // the native owner closes a capture itself
    ++context;
    ++revision;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  }

  void regainForeground() {
    foreground = true;
    ++revision;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  }

  /// The permission window. Its answer reaches Dart before the app is in front
  /// again, as on a phone (onRequestPermissionsResult precedes onResume).
  void permissionWindow(
    PermissionStatus answer, {
    bool silent = false,
    Duration back = const Duration(milliseconds: 50),
  }) {
    MicPermissionGate.knownGranted = false;
    // iOS says it from the start once it was refused; Android only after a
    // request.
    MicPermissionGate.status = () async =>
        silent ? answer : PermissionStatus.denied;
    MicPermissionGate.request = () async {
      ++windows;
      loseForeground();
      await Future<void>.delayed(const Duration(milliseconds: 500));
      Timer(back, regainForeground);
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
Future<_Phone> _open(
  WidgetTester tester,
  Widget Function() screen, {
  Completer<void>? closeRead,
  bool output = false,
}) async {
  tester.view.physicalSize = const Size(420, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final phone = _Phone(tester)..closeRead = closeRead;
  final home = screen();
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  final user = ValueNotifier<String?>(null);
  addTearDown(user.dispose);
  addTearDown(phone.phase.dispose);
  await tester.pumpWidget(
    OstinatoAudioRoot(
      userId: user,
      phase: phone.phase,
      testCaptureArbiter: NativeAudioArbiterChannel(),
      allowTestAcquisition: output,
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

Widget _wizard(SetupStep step, {SetupProfileStore? store}) => SetupWizardScreen(
  start: step,
  store: store ?? MemorySetupProfileStore(),
  environment: const _Probe(),
);

/// A phone whose storage answers late.
final class _SlowStore implements SetupProfileStore {
  final _memory = MemorySetupProfileStore();
  @override
  Future<SetupProfile> load() => _memory.load();
  @override
  Future<SetupProfile> update(
    SetupProfile Function(SetupProfile) change,
  ) async {
    await Future<void>.delayed(const Duration(milliseconds: 400));
    return _memory.update(change);
  }
}

Widget _practice({
  ReferenceListenController? listen,
  GhostLevel? help,
  Future<bool> Function()? beforeStart,
  PracticeStartHost? startHost,
  ValueChanged<bool>? onPreview,
  ValueChanged<bool>? onStarting,
}) => PracticeLoopScreen(
  listenController: listen,
  ghostLevel: help,
  beforeStart: beforeStart,
  startHost: startHost,
  onPreviewChanged: onPreview,
  onStarting: onStarting,
  lesson: V1Lesson.fromJson(
    jsonDecode(File('content/v1/gtr/gtr-s1-m02-02.json').readAsStringSync()),
  ),
  progress: _NoProgress(),
);

final class _NoProgress implements V1PracticeProgress {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      Future<Map<String, V1PracticeRecord>>.value({});
}

const _missing = 'Microphone permission is missing.';

/// A signed-in person on a slow network: the server answers when the test says
/// so, and that answer is remembered, as the app's membership cache does it.
final class _SlowAccount implements MotionAccountClient {
  final answer = Completer<bool>();
  int asked = 0;

  @override
  User? get currentUser => const User(
    id: 'user-a',
    appMetadata: {},
    userMetadata: {},
    aud: 'authenticated',
    createdAt: '2026-12-27T00:00:00Z',
  );

  @override
  Future<MotionMembershipStatus?> cachedMembershipStatus() async => null;

  @override
  Future<bool> hasActiveMembership() {
    ++asked;
    return answer.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A read of the progress waits for [held].
final class _HeldProgress implements V1PracticeProgress {
  Completer<void>? held;

  @override
  Future<Map<String, V1PracticeRecord>> load() async {
    await held?.future;
    return {};
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Every free lesson is passed, so the first paid module is open too.
final class _PassedS1 implements V1LessonChecks {
  const _PassedS1(this.ids);

  final Iterable<String> ids;

  @override
  Future<Map<String, V1LessonCheck>> load() async => {
    for (final id in ids)
      if (id.startsWith('gtr-s1-'))
        id: V1LessonCheck(
          lessonId: id,
          evidence: V1CheckEvidence.testPass,
          at: DateTime.utc(2026, 11, 2),
        ),
  };

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The real lesson list behind the paid gate as the app wires it.
Widget _list(_SlowAccount account, {V1PracticeProgress? progress}) {
  final course = V1CourseCatalog([
    for (final f in Directory('content/v1/gtr').listSync())
      if (f is File && f.path.endsWith('.json'))
        V1Lesson.fromJson(jsonDecode(f.readAsStringSync())),
  ]);
  WidgetBuilder page(String name) =>
      (_) => Scaffold(body: Text(name));
  return AccountScope(
    currentUserId: 'user-a',
    connection: AccountConnection(
      userId: ValueNotifier('user-a'),
      pageBuilder: page('account page'),
      requirePaidAccess: (context) => paidAccessFromRemembered(
        account,
        salesAvailable: true,
        otherwise: () => requireOstinatoPaidAccess(
          context,
          account: account,
          membershipPageBuilder: page('membership page'),
          salesAvailable: true,
          coreGate: () => requireMotionPaidAccess(
            context,
            account: account,
            accountPageBuilder: page('account page'),
            membershipPageBuilder: page('membership page'),
            salesAvailable: true,
          ),
        ),
      ),
    ),
    child: V1PracticeListScreen(
      catalog: Future.value(course),
      progressFactory: (_) => progress ?? _NoProgress(),
      checksFactory: (_) => _PassedS1(course.orderedIds),
      setupStore: MemorySetupProfileStore(),
      paidFeaturesAvailable: true,
    ),
  );
}

Future<void> _tapLesson(WidgetTester tester, String id) async {
  tester.view.physicalSize = const Size(420, 9000);
  await tester.pump();
  if (find.byKey(Key('v1-practice-$id')).evaluate().isEmpty) {
    await _tap(tester, 'v1-course-unit-${V1CourseCatalog.unitIdOf(id)}');
    await _settle(tester);
  }
  await _tap(tester, 'v1-practice-$id');
}

/// Start, and sound until the line runs.
Future<void> _run(WidgetTester tester, _Phone phone) async {
  await _tap(tester, 'practice-start');
  await tester.pump(const Duration(milliseconds: 200));
  for (var i = 0; i < 20; i++) {
    if (_phaseOf(tester) == PracticePhase.running) return;
    await phone.play(silentMs: 100, loudMs: 0);
    await tester.pump(const Duration(milliseconds: 200));
  }
  fail('the practice never ran: ${_phaseOf(tester)}');
}

PracticePhase _phaseOf(WidgetTester tester) => tester
    .widget<PracticePrimary>(find.byType(PracticePrimary, skipOffstage: false))
    .c
    .phase;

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

  _case('practice: the same tap starts it; refused for good it names the '
      'permission and opens Settings', (tester) async {
    final phone = await _open(tester, _practice);
    phone.permissionWindow(PermissionStatus.permanentlyDenied);
    await _tap(tester, 'practice-start');
    await _settle(tester);
    expect(phone.starts, isEmpty);
    expect(find.textContaining('Microphone access is off'), findsOneWidget);
    await _tap(tester, 'practice-failure-action');
    await _settle(tester);
    expect(phone.settingsOpened, 1);

    phone.permissionWindow(PermissionStatus.granted);
    await _tap(tester, 'practice-start');
    await _settle(tester);
    expect(phone.starts, ['playAndRecord']);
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

  _case('after a start that failed, one tap closes and starts', (tester) async {
    final phone = await _open(tester, TunerScreen.new);
    phone.failStart = true;
    await _tap(tester, 'tuner-start-stop');
    await _settle(tester);
    expect(phone.starts, isEmpty);
    await _settle(tester);
    expect(phone.retries, 0, reason: 'only a tap closes again');
    await _tap(tester, 'tuner-start-stop');
    await _settle(tester);
    expect(phone.retries, 1);
    expect(phone.starts, ['record']);
  });

  _case('a second tap while it closes adds nothing', (tester) async {
    final phone = await _open(tester, TunerScreen.new);
    phone
      ..failStart = true
      ..retryTime = const Duration(seconds: 2);
    await _tap(tester, 'tuner-start-stop');
    await _settle(tester);
    await _settle(tester);
    await _tap(tester, 'tuner-start-stop');
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.byKey(const Key('tuner-start-stop')));
    await _settle(tester);
    await _settle(tester);
    expect(phone.retries, 1);
    expect(phone.starts, ['record']);
    expect(find.textContaining('could not open'), findsNothing);
  });

  _case('piano tuning, after a start that failed: one tap closes and starts', (
    tester,
  ) async {
    final phone = await _open(
      tester,
      () => PianoTuningScreen(
        lesson: pianoLesson('pno-s1-m01-06'),
        controller: PianoTuningController(store: MemorySetupProfileStore()),
        port: (_) => null,
      ),
    );
    phone.failStart = true;
    await _tap(tester, 'piano-tuning-start');
    await _settle(tester);
    expect(phone.starts, isEmpty);
    await _settle(tester);
    await _tap(tester, 'piano-tuning-start');
    await _settle(tester);
    expect(phone.retries, 1);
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
    phone.regainForeground();
    await _settle(tester);
    expect(phone.starts, isEmpty);
    expect(find.textContaining('could not open'), findsNothing);
    await _tap(tester, 'tuner-start-stop');
    await _settle(tester);
    expect(phone.starts, ['record']);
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
    expect(find.text('Open phone settings'), findsNothing);

    phone.permissionWindow(PermissionStatus.permanentlyDenied);
    await _tap(tester, 'tuner-start-stop');
    await _settle(tester);
    expect(phone.windows, 2);
    expect(find.textContaining('Microphone access is off.'), findsOneWidget);
    await tester.tap(find.text('Open phone settings'));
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
    phone.permissionWindow(PermissionStatus.permanentlyDenied);
    await _tap(tester, 'observation-start-stop');
    await _settle(tester);
    await tester.tap(find.text('Open phone settings'));
    await _settle(tester);
    expect(phone.settingsOpened, 1);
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
        find.text(
          "Microphone access is off. You can allow it in the phone's settings.",
        ),
        findsOneWidget,
      );
      await _tap(tester, 'setup-open-settings');
      await _settle(tester);
      expect(phone.settingsOpened, 1);
    });
  }

  _case('the foreground is lost while the state is read: that tap is over, '
      'nothing starts by itself, the next tap does', (tester) async {
    final phone = await _open(tester, TunerScreen.new);
    phone.duringRead = () {
      phone.loseForeground();
      phone.regainForeground();
    };
    await _tap(tester, 'tuner-start-stop');
    await _settle(tester);
    await _settle(tester);
    expect(phone.starts, isEmpty);
    expect(find.textContaining('could not open'), findsNothing);
    await _tap(tester, 'tuner-start-stop');
    await _settle(tester);
    expect(phone.starts, ['record']);
  });

  _case('a close still on its way: the tap says so, the one after it starts', (
    tester,
  ) async {
    final phone = await _open(tester, TunerScreen.new);
    phone.closing = true;
    ++phone.revision;
    await _tap(tester, 'tuner-start-stop');
    await _settle(tester);
    expect(phone.starts, isEmpty);
    expect(find.textContaining('could not open'), findsOneWidget);
    phone.closing = false;
    ++phone.revision;
    await _tap(tester, 'tuner-start-stop');
    await _settle(tester);
    expect(phone.starts, ['record']);
  });

  _case('a headset ended the capture: it stays closed, the next tap starts', (
    tester,
  ) async {
    final phone = await _open(tester, TunerScreen.new);
    await _tap(tester, 'tuner-start-stop');
    await _settle(tester);
    expect(phone.starts, hasLength(1));
    phone.running = null; // closed by the native owner, no lifecycle message
    ++phone.context;
    ++phone.revision;
    await phone._event({'type': 'interrupted', 'reason': 'route_changed'});
    await _settle(tester);
    expect(phone.starts, hasLength(1));
    expect(find.byIcon(Icons.stop), findsNothing);
    await _tap(tester, 'tuner-start-stop');
    await _settle(tester);
    expect(phone.starts, hasLength(2));
  });

  _case('the tuner opened as a setup step starts by itself while the route is '
      'still being fenced', (tester) async {
    final phone = await _open(
      tester,
      () => const TunerScreen(startOnOpen: true),
    );
    expect(phone.starts, ['record']);
  });

  _case('a state that never answers ends the tap after a moment', (
    tester,
  ) async {
    final phone = await _open(tester, TunerScreen.new);
    phone.silent = true;
    await _tap(tester, 'tuner-start-stop');
    await tester.pump(const Duration(seconds: 7));
    await _settle(tester);
    expect(phone.starts, isEmpty);
    expect(find.textContaining('could not open'), findsOneWidget);
    phone.silent = false;
  });

  _case('iOS after a refusal: no window, the way to Settings', (tester) async {
    final phone = await _open(tester, TunerScreen.new);
    phone.permissionWindow(PermissionStatus.permanentlyDenied, silent: true);
    await _tap(tester, 'tuner-start-stop');
    await _settle(tester);
    expect(phone.windows, 0);
    expect(find.text('Open phone settings'), findsOneWidget);
  });

  _case('setup: a refusal does not follow into the next step', (tester) async {
    final phone = await _open(tester, () => _wizard(SetupStep.room));
    phone.permissionWindow(PermissionStatus.denied);
    await _tap(tester, 'setup-primary');
    await _settle(tester);
    expect(find.byKey(const Key('setup-open-settings')), findsOneWidget);
    await _tap(tester, 'setup-skip');
    await _settle(tester);
    expect(find.byKey(const Key('setup-latency-status')), findsNothing);
    expect(find.byKey(const Key('setup-open-settings')), findsNothing);
  });

  _case('first three minutes: a refusal keeps the way to the permission', (
    tester,
  ) async {
    var left = 0;
    final phone = await _open(
      tester,
      () => FirstThreeMinutesScreen(onDone: () => left++),
    );
    await _tap(tester, 'fm-choice-voice');
    await _settle(tester);
    phone.permissionWindow(PermissionStatus.denied);
    await _tap(tester, 'fm-voice-allow');
    await _settle(tester);
    expect(find.textContaining(_missing), findsOneWidget);
    // Beside asking again: tapping, and the direct way to practice (O2-074).
    expect(find.byKey(const Key('fm-voice-fallback')), findsOneWidget);
    expect(find.byKey(const Key('fm-practice')), findsOneWidget);
    phone.permissionWindow(PermissionStatus.permanentlyDenied);
    await _tap(tester, 'fm-voice-allow');
    await _settle(tester);
    expect(find.byKey(const Key('fm-voice-allow')), findsNothing);
    await _tap(tester, 'fm-voice-settings');
    await _settle(tester);
    expect(phone.settingsOpened, 1);
    expect(find.byKey(const Key('fm-voice-fallback')), findsOneWidget);
    await _tap(tester, 'fm-practice');
    expect(left, 1);
  });

  _case('first three minutes: a permission question without a window and '
      'without an answer ends, and the ways on stay', (tester) async {
    final phone = await _open(
      tester,
      () => FirstThreeMinutesScreen(onDone: () {}),
    );
    await _tap(tester, 'fm-choice-voice');
    await _settle(tester);
    phone.permissionWindow(PermissionStatus.granted);
    final answered = MicPermissionGate.request;
    final late = Completer<PermissionStatus>();
    MicPermissionGate.request = () => late.future;
    await _tap(tester, 'fm-voice-allow');
    await tester.pump(const Duration(seconds: 9));
    expect(find.textContaining(_missing), findsNothing);
    expect(find.byKey(const Key('fm-practice')), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    expect(find.textContaining(_missing), findsOneWidget);
    expect(find.byKey(const Key('fm-voice-fallback')), findsOneWidget);
    // An answer after the end is not read as a grant.
    late.complete(PermissionStatus.granted);
    await _settle(tester);
    expect(find.byKey(const Key('fm-voice-library')), findsNothing);

    // Asking again: the window is up for a minute, the learner reads.
    MicPermissionGate.request = () async {
      phone.loseForeground();
      await Future<void>.delayed(const Duration(minutes: 1));
      return answered();
    };
    await _tap(tester, 'fm-voice-allow');
    await tester.pump(const Duration(seconds: 59));
    expect(find.byKey(const Key('fm-voice-library')), findsNothing);
    await tester.pump(const Duration(seconds: 2));
    await _settle(tester);
    expect(find.byKey(const Key('fm-voice-library')), findsOneWidget);
  });

  _case('allowed on an earlier day: the first tap after opening the app '
      'starts', (tester) async {
    final phone = await _open(tester, TunerScreen.new);
    MicPermissionGate.knownGranted = false;
    MicPermissionGate.status = () async => PermissionStatus.granted;
    addTearDown(() {
      MicPermissionGate.resetForTest();
      MicPermissionGate.knownGranted = true;
    });
    phone
      ..loseForeground()
      ..regainForeground();
    await _settle(tester);
    await _tap(tester, 'tuner-start-stop');
    await _settle(tester);
    expect(phone.starts, ['record']);
    expect(phone.windows, 0);
  });

  // O2-067: from the tap on Start to the first sound every wait has an end, and
  // the page then says so and offers Start again.
  const notOpened = 'The microphone could not be opened, or it stopped.';
  const opening = 'Opening the microphone…';

  Future<void> startsAgain(WidgetTester tester, _Phone phone) async {
    await _tap(tester, 'practice-start');
    await _settle(tester);
    expect(phone.starts, hasLength(1));
    expect(find.textContaining(notOpened), findsNothing);
  }

  _case('practice: a page that comes up while the microphone opens ends that '
      'start with a sentence, not with an endless wait', (tester) async {
    final read = Completer<void>();
    final phone = await _open(tester, _practice, closeRead: read);
    await _tap(tester, 'practice-start');
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text(opening), findsOneWidget);
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    unawaited(
      navigator.push(
        MaterialPageRoute<void>(builder: (_) => const Text('on top')),
      ),
    );
    await _settle(tester);
    read.complete();
    await _settle(tester);
    navigator.pop();
    await _settle(tester);
    expect(phone.starts, isEmpty);
    expect(find.text(opening), findsNothing);
    expect(find.textContaining(notOpened), findsOneWidget);
    await startsAgain(tester, phone);
  });

  _case('practice: a page that comes up before the first sound ends it too', (
    tester,
  ) async {
    final phone = await _open(tester, _practice);
    await _tap(tester, 'practice-start');
    await tester.pump(const Duration(milliseconds: 200));
    expect(phone.starts, hasLength(1));
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    unawaited(
      navigator.push(
        MaterialPageRoute<void>(builder: (_) => const Text('on top')),
      ),
    );
    await _settle(tester);
    navigator.pop();
    await _settle(tester);
    expect(phone.running, isNull);
    expect(find.text(opening), findsNothing);
    expect(find.textContaining(notOpened), findsOneWidget);
  });

  _case('practice: a page that comes up after the first sound, before the '
      'count-in, leaves no line running without a microphone', (tester) async {
    final phone = await _open(tester, _practice);
    await _tap(tester, 'practice-start');
    await tester.pump(const Duration(milliseconds: 200));
    await phone.play(silentMs: 100, loudMs: 0);
    expect(find.text(opening), findsOneWidget);
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    unawaited(
      navigator.push(
        MaterialPageRoute<void>(builder: (_) => const Text('on top')),
      ),
    );
    await _settle(tester);
    navigator.pop();
    await _settle(tester);
    expect(phone.running, isNull);
    expect(find.text(opening), findsNothing);
    expect(find.textContaining(notOpened), findsOneWidget);
  });

  _case('practice: the shade drawn at that moment is a pause, not a failure', (
    tester,
  ) async {
    final phone = await _open(tester, _practice);
    phone.closeTime = const Duration(milliseconds: 500);
    await _tap(tester, 'practice-start');
    await tester.pump(const Duration(milliseconds: 200));
    await phone.play(silentMs: 100, loudMs: 0);
    expect(find.text(opening), findsOneWidget);
    phone.loseForeground();
    await tester.pump(const Duration(milliseconds: 100));
    phone.regainForeground();
    await _settle(tester);
    expect(find.textContaining(notOpened), findsNothing);
    expect(find.byKey(const Key('practice-resume')), findsOneWidget);
  });

  // A late answer: the learner tapped a paid lesson, went on to a free one and
  // practises when the server answers.
  const paid = 'gtr-s2-m05-01';
  const free = 'gtr-s1-m02-02';

  for (final (name, answer) in [
    ('no member', (_SlowAccount a) => a.answer.complete(false)),
    ('a member', (_SlowAccount a) => a.answer.complete(true)),
    ('no answer', (_SlowAccount a) => a.answer.completeError('offline')),
  ]) {
    _case('list, $name: a late answer opens nothing over a running practice', (
      tester,
    ) async {
      final account = _SlowAccount();
      final phone = await _open(tester, () => _list(account));
      await _tapLesson(tester, paid);
      await tester.pump(const Duration(milliseconds: 100));
      expect(account.asked, 1);
      await _tapLesson(tester, free);
      await _settle(tester);
      await _run(tester, phone);
      answer(account);
      await tester.pump();
      await phone.play(silentMs: 100, loudMs: 0);
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('membership page'), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
      expect(
        tester.widget<PracticeLoopScreen>(find.byType(PracticeLoopScreen)),
        isA<PracticeLoopScreen>().having((s) => s.lesson.id, 'lesson', free),
      );
      expect(_phaseOf(tester), PracticePhase.running);
      expect(phone.running, isNotNull, reason: 'the microphone stays open');
    });
  }

  _case('list: a person who waited on it gets the membership page', (
    tester,
  ) async {
    final account = _SlowAccount();
    await _open(tester, () => _list(account));
    await _tapLesson(tester, paid);
    await _settle(tester);
    expect(find.text('membership page'), findsNothing);
    account.answer.complete(false);
    await _settle(tester);
    expect(find.text('membership page'), findsOneWidget);
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await _settle(tester);
    expect(find.byType(V1PracticeListScreen), findsOneWidget);
    expect(find.byType(PracticeLoopScreen), findsNothing);
  });

  _case('list: two taps on paid lessons before the answer open one membership '
      'page, and a later tap asks again', (tester) async {
    final account = _SlowAccount();
    await _open(tester, () => _list(account));
    await _tapLesson(tester, paid);
    await tester.pump();
    await _tapLesson(tester, paid);
    await tester.pump();
    account.answer.complete(false);
    await _settle(tester);
    expect(find.text('membership page'), findsOneWidget);
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.pop();
    await _settle(tester);
    expect(
      find.text('membership page', skipOffstage: false),
      findsNothing,
      reason: 'no second one below',
    );
    await _tapLesson(tester, paid);
    await _settle(tester);
    expect(find.text('membership page'), findsOneWidget);
  });

  _case('list: a check that fails while the person waits is said', (
    tester,
  ) async {
    final account = _SlowAccount();
    await _open(tester, () => _list(account));
    await _tapLesson(tester, paid);
    await _settle(tester);
    account.answer.completeError('offline');
    await _settle(tester);
    expect(find.text('membership page'), findsNothing);
    expect(find.byType(SnackBar), findsOneWidget);
  });

  _case('list: two lessons tapped while the progress is read open one page', (
    tester,
  ) async {
    final progress = _HeldProgress();
    await _open(tester, () => _list(_SlowAccount(), progress: progress));
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    await _tapLesson(tester, free);
    await _settle(tester);
    progress.held = Completer<void>();
    navigator.pop();
    await _settle(tester);
    await _tapLesson(tester, free);
    await tester.pump();
    await _tapLesson(tester, 'gtr-s1-m02-01');
    await tester.pump();
    progress.held!.complete();
    await _settle(tester);
    navigator.pop();
    await _settle(tester);
    expect(find.byType(V1PracticeListScreen), findsOneWidget);
  });

  _case('practice: a page that comes up while the line runs pauses it, and '
      'Continue goes on', (tester) async {
    final phone = await _open(tester, _practice);
    await _run(tester, phone);
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    unawaited(
      navigator.push(
        MaterialPageRoute<void>(builder: (_) => const Text('on top')),
      ),
    );
    await _settle(tester);
    expect(phone.running, isNull);
    navigator.pop();
    await _settle(tester);
    expect(_phaseOf(tester), PracticePhase.paused);
    expect(find.textContaining(notOpened), findsNothing);
    await _tap(tester, 'practice-resume');
    await _settle(tester);
    expect(phone.starts, hasLength(2));
    expect(phone.running, isNotNull);
  });

  _case('practice: a microphone that opens and never sends a sound ends the '
      'start', (tester) async {
    final phone = await _open(tester, _practice);
    await _tap(tester, 'practice-start');
    await _settle(tester);
    expect(phone.running, isNotNull);
    expect(find.text(opening), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await _settle(tester);
    expect(phone.running, isNull);
    expect(find.textContaining(notOpened), findsOneWidget);
  });

  _case('practice: a permission that is there but never confirmed ends the '
      'start after three seconds', (tester) async {
    final phone = await _open(tester, _practice);
    phone.askingHangs = true;
    await _tap(tester, 'practice-start');
    await _settle(tester); // two seconds
    expect(find.text(opening), findsOneWidget, reason: 'slow is no fault');
    await _settle(tester);
    expect(phone.starts, isEmpty);
    expect(find.textContaining(notOpened), findsOneWidget);
    phone.askingHangs = false;
    await startsAgain(tester, phone);
  });

  _case('practice: a permission question without a window and without an '
      'answer ends; one that is only read slowly does not', (tester) async {
    final phone = await _open(tester, _practice);
    phone.permissionWindow(PermissionStatus.granted);
    final answered = MicPermissionGate.request;
    MicPermissionGate.request = () => Completer<PermissionStatus>().future;
    await _tap(tester, 'practice-start');
    await tester.pump(const Duration(seconds: 9));
    expect(find.textContaining('Microphone access is off'), findsNothing);
    await tester.pump(const Duration(seconds: 2));
    await _settle(tester);
    expect(phone.starts, isEmpty);
    expect(find.textContaining('Microphone access is off'), findsOneWidget);

    // The window is up for a minute: the learner reads.
    MicPermissionGate.request = () async {
      phone.loseForeground();
      await Future<void>.delayed(const Duration(minutes: 1));
      return answered();
    };
    await _tap(tester, 'practice-start');
    await tester.pump(const Duration(seconds: 59));
    expect(phone.starts, isEmpty);
    await tester.pump(const Duration(seconds: 2));
    await _settle(tester);
    expect(phone.starts, hasLength(1));
  });

  for (final (name, screen, start) in [
    ('tuner', TunerScreen.new, 'tuner-start-stop'),
    ('practice', _practice, 'practice-start'),
  ]) {
    _case('$name: a phone that needs long to come back after "Allow" starts '
        'by itself, once', (tester) async {
      final phone = await _open(tester, screen);
      phone.permissionWindow(
        PermissionStatus.granted,
        back: const Duration(seconds: 20),
      );
      await _tap(tester, start);
      await tester.pump(const Duration(seconds: 20));
      expect(phone.starts, isEmpty, reason: 'not in front yet');
      await tester.pump(const Duration(seconds: 1));
      await _settle(tester);
      expect(phone.windows, 1);
      expect(phone.starts, hasLength(1));
      expect(MicPermissionGate.knownGranted, isTrue);
    });
  }

  _case('practice: a refusal on a phone that comes back late stays a refusal', (
    tester,
  ) async {
    final phone = await _open(tester, _practice);
    phone.permissionWindow(
      PermissionStatus.denied,
      back: const Duration(seconds: 20),
    );
    await _tap(tester, 'practice-start');
    await tester.pump(const Duration(seconds: 22));
    await _settle(tester);
    expect(phone.foreground, isTrue);
    expect(phone.starts, isEmpty);
    expect(phone.windows, 1);
    expect(MicPermissionGate.knownGranted, isFalse);
    expect(find.textContaining('Microphone access is off'), findsOneWidget);
  });

  _case('practice: a permission question that fails is a refusal, not '
      'silence', (tester) async {
    final phone = await _open(tester, _practice);
    phone.permissionWindow(PermissionStatus.granted);
    MicPermissionGate.request = () async =>
        throw PlatformException(code: 'ERROR_ALREADY_REQUESTING_PERMISSIONS');
    await _tap(tester, 'practice-start');
    await _settle(tester);
    expect(phone.starts, isEmpty);
    expect(find.textContaining('Microphone access is off'), findsOneWidget);
  });

  _case('a running capture is not disturbed by a read for another start', (
    tester,
  ) async {
    final phone = await _open(tester, TunerScreen.new);
    await _tap(tester, 'tuner-start-stop');
    await _settle(tester);
    expect(phone.running, isNotNull);
    expect(
      PracticeAudioCaptureScope.refreshFor(
        tester.element(find.byType(TunerScreen)),
      ),
      isNull,
    );
  });

  _case('the account changes while the state is read: that tap is over', (
    tester,
  ) async {
    final phone = await _open(tester, TunerScreen.new);
    phone.duringRead = () {
      phone.phase.value = MotionIdentityPhase.verifying;
      phone.phase.value = MotionIdentityPhase.signedOut;
    };
    await _tap(tester, 'tuner-start-stop');
    await _settle(tester);
    expect(phone.starts, isEmpty);
    expect(find.textContaining('could not open'), findsNothing);
  });

  _case('another page comes and goes while the state is read: that tap is '
      'over', (tester) async {
    final phone = await _open(tester, TunerScreen.new);
    final nav = Navigator.of(tester.element(find.byType(TunerScreen)));
    phone.duringRead = () {
      unawaited(
        nav.push(MaterialPageRoute<void>(builder: (_) => const Scaffold())),
      );
      nav.pop();
    };
    await _tap(tester, 'tuner-start-stop');
    await _settle(tester);
    expect(phone.starts, isEmpty);
    expect(find.textContaining('could not open'), findsNothing);
  });

  for (final (name, screen, start, stop) in [
    ('tuner', TunerScreen.new, 'tuner-start-stop', 'tuner-start-stop'),
    ('practice', _practice, 'practice-start', 'practice-stop'),
  ]) {
    for (final closeTime in [Duration.zero, const Duration(seconds: 1)]) {
      _case('$name: start, stop and start again on the same screen, three '
          'times, with a close of ${closeTime.inSeconds} s', (tester) async {
        final phone = await _open(tester, screen);
        phone
          ..contextMovesOnStop = true
          ..closeTime = closeTime;
        for (var i = 1; i <= 3; i++) {
          await _tap(tester, start);
          await _settle(tester);
          expect(phone.starts, hasLength(i));
          expect(phone.running, isNotNull);
          // Practice waits for its beat first and then runs silently.
          if (start != stop) {
            await phone.play(silentMs: 200, loudMs: 0);
            await _settle(tester);
          }
          await _tap(tester, stop);
          await _settle(tester);
          expect(phone.running, isNull);
        }
      });
    }
  }

  _case('practice: no reference sound while the microphone is about to open', (
    tester,
  ) async {
    final listen = ReferenceListenController(
      render: (score, bpm) async {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        return renderReferencePassage(
          score,
          bpm: bpm,
          sampleRate: kReferenceSampleRate,
        );
      },
    );
    final phone = await _open(
      tester,
      () => _practice(listen: listen),
      output: true,
    );
    phone.permissionWindow(PermissionStatus.granted);
    await _tap(tester, 'practice-start');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 100));
    expect(phone.starts, isEmpty, reason: 'the gate still waits');
    final button = find.byWidgetPredicate(
      (w) => '${w.key}'.contains('reference-listen-'),
    );
    expect(button, findsOneWidget);
    await tester.tap(button, warnIfMissed: false);
    await _settle(tester);
    expect(phone.starts, ['playAndRecord']);
    expect(phone.reserved, 0, reason: 'one owner');
    expect(find.byType(PracticeLoopScreen), findsOneWidget);
    await _close(tester);
    listen.dispose();
  });

  for (final (name, close, late) in [
    ('a moment', const Duration(milliseconds: 300), false),
    ('longer than the app waits', const Duration(seconds: 8), true),
  ]) {
    _case('O2-057 practice: Play while the clip needs $name to close: one '
        'question, and the learner stays where they are', (tester) async {
      final listen = ReferenceListenController(
        render: (score, bpm) async => renderReferencePassage(
          score,
          bpm: bpm,
          sampleRate: kReferenceSampleRate,
        ),
      );
      final phone = await _open(
        tester,
        () => _practice(listen: listen),
        output: true,
      );
      phone
        ..clipClose = close
        ..permissionWindow(PermissionStatus.granted);
      final screen = tester.state(find.byType(PracticeLoopScreen));
      await tester.tap(
        find.byWidgetPredicate((w) => '${w.key}'.contains('reference-listen-')),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(listen.state, ReferenceListenState.playing);

      await _tap(tester, 'practice-start');
      await _settle(tester);
      if (late) {
        await _settle(tester);
        // The page is up; no system question opens on top of it.
        expect(find.byType(PracticeLoopScreen), findsNothing);
        expect(phone.windows, 0);
        expect(phone.starts, isEmpty);
        await tester.pump(close);
        await _settle(tester);
        expect(phone.starts, isEmpty, reason: 'nothing listens unasked');
        await _tap(tester, 'practice-start');
        await _settle(tester);
      }
      expect(phone.windows, 1);
      expect(phone.starts, ['playAndRecord']);
      expect(tester.state(find.byType(PracticeLoopScreen)), same(screen));
      await _close(tester);
      listen.dispose();
    });
  }

  for (final (name, close, late) in [
    ('a usual', const Duration(milliseconds: 300), false),
    ('a slow', const Duration(seconds: 8), true),
  ]) {
    _case('O2-057 practice: Play right after the clip has ended by itself, '
        '$name close: one question, never over the page', (tester) async {
      final listen = ReferenceListenController(
        render: (score, bpm) async => renderReferencePassage(
          score,
          bpm: bpm,
          sampleRate: kReferenceSampleRate,
        ),
      );
      final phone = await _open(
        tester,
        () => _practice(listen: listen),
        output: true,
      );
      phone
        ..clipClose = close
        ..permissionWindow(PermissionStatus.granted);
      await tester.tap(
        find.byWidgetPredicate((w) => '${w.key}'.contains('reference-listen-')),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(listen.state, ReferenceListenState.playing);
      unawaited(listen.stop());
      await tester.pump(const Duration(milliseconds: 100));
      expect(listen.busy, isFalse);

      await _tap(tester, 'practice-start');
      expect(phone.windows, 0, reason: 'the clip is still closing');
      await _settle(tester);
      if (late) {
        await _settle(tester);
        expect(find.byType(PracticeLoopScreen), findsNothing);
        expect(phone.windows, 0);
        await tester.pump(close);
        await _settle(tester);
        expect(find.byType(PracticeLoopScreen), findsOneWidget);
        expect(find.byKey(const Key('practice-failure-action')), findsNothing);
        await _tap(tester, 'practice-start');
        await _settle(tester);
      }
      expect(phone.windows, 1);
      expect(phone.starts, ['playAndRecord']);
      await _close(tester);
      listen.dispose();
    });
  }

  _case('O2-057 first three minutes: no question while the clip closes', (
    tester,
  ) async {
    MicPermissionGate.status = () async => PermissionStatus.denied;
    var asked = 0;
    MicPermissionGate.request = () async {
      ++asked;
      return PermissionStatus.granted;
    };
    addTearDown(MicPermissionGate.resetForTest);
    final c = FirstMinutesController();
    await c.requestVoice(closed: () async => false);
    expect(asked, 0);
    expect(c.voiceBusy, isFalse);
    expect(c.voiceOutcome, VoiceOutcome.none);
    await c.requestVoice(closed: () async => true);
    expect(asked, 1);
    expect(c.voiceOutcome, VoiceOutcome.granted);
    c.dispose();
  });

  _case('first three minutes: allowed in Settings, the way back says so', (
    tester,
  ) async {
    final phone = await _open(
      tester,
      () => FirstThreeMinutesScreen(onDone: () {}),
    );
    await _tap(tester, 'fm-choice-voice');
    await _settle(tester);
    phone.permissionWindow(PermissionStatus.permanentlyDenied);
    await _tap(tester, 'fm-voice-allow');
    await _settle(tester);
    await _tap(tester, 'fm-voice-settings');
    phone.loseForeground();
    await _settle(tester);
    // Back without a change: the text stays.
    phone.regainForeground();
    await _settle(tester);
    expect(find.byKey(const Key('fm-voice-settings')), findsOneWidget);
    phone.loseForeground();
    MicPermissionGate.status = () async => PermissionStatus.granted;
    phone.regainForeground();
    await _settle(tester);
    expect(find.byKey(const Key('fm-voice-settings')), findsNothing);
    expect(find.byKey(const Key('fm-voice-library')), findsOneWidget);
    expect(phone.starts, isEmpty, reason: 'this screen never listens');
  });

  _case('setup: Skip during the wait drops the start', (tester) async {
    final phone = await _open(tester, () => _wizard(SetupStep.room));
    phone.permissionWindow(PermissionStatus.granted);
    await _tap(tester, 'setup-primary');
    await tester.pump(const Duration(milliseconds: 700));
    await _tap(tester, 'setup-skip');
    await _settle(tester);
    expect(phone.starts, isEmpty);
    expect(find.byKey(const Key('setup-latency-status')), findsNothing);
    await _tap(tester, 'setup-primary');
    await _settle(tester);
    expect(phone.starts, ['playAndRecord']);
  });

  _case('setup: Continue during the wait of "Measure again" drops the start', (
    tester,
  ) async {
    final phone = await _open(tester, () => _wizard(SetupStep.room));
    await _tap(tester, 'setup-primary');
    await _settle(tester);
    await phone.play(silentMs: 2100, loudMs: 200);
    await _settle(tester);
    expect(find.byKey(const Key('setup-secondary')), findsOneWidget);
    expect(phone.starts, ['record']);
    phone.permissionWindow(PermissionStatus.granted);
    await _tap(tester, 'setup-secondary');
    await tester.pump(const Duration(milliseconds: 700));
    await _tap(tester, 'setup-primary');
    await _settle(tester);
    expect(phone.starts, ['record']);
    expect(phone.running, isNull);
  });

  _case('practice: gone elsewhere while the membership is checked: no '
      'preview and no start; the next Play starts', (tester) async {
    var asked = Completer<bool>();
    var wanted = true;
    var dropped = 0;
    final previews = <bool>[];
    final phone = await _open(
      tester,
      () => _practice(
        help: GhostLevel.recall,
        beforeStart: () => asked.future,
        startHost: PracticeStartHost(
          wanted: () => wanted,
          dropped: () => dropped++,
        ),
        onPreview: previews.add,
      ),
    );
    await _tap(tester, 'practice-start');
    await tester.pump();
    wanted = false;
    asked.complete(true);
    await _settle(tester);
    await tester.pump(const Duration(seconds: 4));
    expect(previews, isEmpty);
    expect(phone.starts, isEmpty);
    expect(dropped, 1);
    wanted = true;
    asked = Completer<bool>()..complete(true);
    await _tap(tester, 'practice-start');
    await _settle(tester);
    await tester.pump(const Duration(seconds: 2));
    await _settle(tester);
    expect(previews, [true, false]);
    expect(phone.starts, ['playAndRecord']);
    expect(dropped, 1, reason: 'a start that came is not dropped');
  });

  _case('practice: the app goes away during the preview: the start is told as '
      'dropped', (tester) async {
    var dropped = 0;
    final phone = await _open(
      tester,
      () => _practice(
        help: GhostLevel.recall,
        startHost: PracticeStartHost(
          wanted: () => true,
          dropped: () => dropped++,
        ),
      ),
    );
    await _tap(tester, 'practice-start');
    await tester.pump(const Duration(seconds: 1));
    phone.loseForeground();
    await tester.pump(const Duration(seconds: 4));
    expect(phone.starts, isEmpty);
    expect(dropped, 1);
    phone.regainForeground();
    await _settle(tester);
    expect(phone.starts, isEmpty);
  });

  _case('practice: a start is told as under way during the membership check '
      'and the capture, and over after both', (tester) async {
    final asked = Completer<bool>();
    final told = <bool>[];
    final phone = await _open(
      tester,
      () => _practice(beforeStart: () => asked.future, onStarting: told.add),
    );
    phone.permissionWindow(PermissionStatus.granted);
    await _tap(tester, 'practice-start');
    await tester.pump();
    expect(told, [true], reason: 'the membership is being checked');
    asked.complete(true);
    await tester.pump(const Duration(milliseconds: 100));
    expect(told, [true, false, true], reason: 'the permission window is open');
    expect(phone.starts, isEmpty);
    await _settle(tester);
    expect(phone.starts, ['playAndRecord']);
    expect(told, [true, false, true, false]);
  });

  _case('practice: a refused membership ends the report', (tester) async {
    final told = <bool>[];
    final phone = await _open(
      tester,
      () => _practice(beforeStart: () async => false, onStarting: told.add),
    );
    await _tap(tester, 'practice-start');
    await _settle(tester);
    expect(phone.starts, isEmpty);
    expect(told, [true, false]);
  });

  _case('practice: the start after a pause is told as under way as well', (
    tester,
  ) async {
    final told = <bool>[];
    final phone = await _open(tester, () => _practice(onStarting: told.add));
    await _tap(tester, 'practice-start');
    await _settle(tester);
    expect(phone.starts, ['playAndRecord']);
    expect(told, [true, false]);
    phone.loseForeground();
    await _settle(tester);
    phone.regainForeground();
    await _settle(tester);
    expect(told, [true, false], reason: 'the pause itself starts nothing');
    await _tap(tester, 'practice-restart');
    await _settle(tester);
    expect(phone.starts, ['playAndRecord', 'playAndRecord']);
    expect(told, [true, false, true, false]);
  });

  _case('practice: a second Play while the first waits asks nothing again', (
    tester,
  ) async {
    var asked = 0;
    final phone = await _open(
      tester,
      () => _practice(
        beforeStart: () async => ++asked == 1, // a second answer would refuse
      ),
    );
    phone.permissionWindow(PermissionStatus.granted);
    await _tap(tester, 'practice-start');
    await tester.pump(const Duration(milliseconds: 100));
    await _tap(tester, 'practice-start');
    await _settle(tester);
    expect(asked, 1);
    expect(phone.windows, 1);
    expect(phone.starts, ['playAndRecord']);
  });

  _case('setup: a step that is being left starts nothing any more', (
    tester,
  ) async {
    final phone = await _open(
      tester,
      () => _wizard(SetupStep.room, store: _SlowStore()),
    );
    await _tap(tester, 'setup-skip');
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byKey(const Key('setup-primary')), findsOneWidget);
    await _tap(tester, 'setup-primary');
    await _settle(tester);
    expect(phone.starts, isEmpty);
    await _tap(tester, 'setup-primary');
    await _settle(tester);
    expect(phone.starts, ['playAndRecord'], reason: 'the next step measures');
  });

  test('a late end of an old screen does not free the reference sound', () {
    final listen = ReferenceListenController();
    final old = Object(), now = Object();
    listen.microphoneStart(old, underWay: true);
    listen.microphoneStart(now, underWay: true);
    listen.microphoneStart(old, underWay: false);
    expect(listen.microphoneStarting, isTrue);
    listen.microphoneStart(now, underWay: false);
    expect(listen.microphoneStarting, isFalse);
    listen.dispose();
  });

  for (final again in ['', ', also when it is given again']) {
    _case('note observer: readiness taken back during the wait drops the '
        'start$again', (tester) async {
      late final GuitarNoteObservationController observer;
      final phone = await _open(
        tester,
        () => GuitarNoteObservationScreen(controller: observer = _observer()),
      );
      await _tap(tester, 'note-session-acknowledge');
      await _settle(tester);
      phone.permissionWindow(PermissionStatus.granted);
      await _tap(tester, 'observation-start-stop');
      await tester.pump(const Duration(milliseconds: 700));
      await _tap(tester, 'note-session-after-break');
      if (again.isNotEmpty) {
        await tester.pump();
        await _tap(tester, 'note-session-acknowledge');
      }
      expect(phone.starts, isEmpty, reason: 'the gate still waits');
      await _settle(tester);
      expect(phone.starts, isEmpty);
      await _close(tester);
      observer.dispose();
      await _settle(tester);
    });

    _case('another page opened during the wait: no start and no false fault', (
      tester,
    ) async {
      final phone = await _open(tester, TunerScreen.new);
      phone.permissionWindow(PermissionStatus.granted);
      await _tap(tester, 'tuner-start-stop');
      await tester.pump(const Duration(milliseconds: 700));
      final nav = Navigator.of(tester.element(find.byType(TunerScreen)));
      unawaited(
        nav.push(MaterialPageRoute<void>(builder: (_) => const Scaffold())),
      );
      await _settle(tester);
      nav.pop();
      await _settle(tester);
      expect(phone.starts, isEmpty);
      expect(find.textContaining('could not open'), findsNothing);
    });
  }

  _case('the tuner opened as a setup step: a loss of foreground before its '
      'start ends that start', (tester) async {
    final read = Completer<void>();
    final phone = await _open(
      tester,
      () => const TunerScreen(startOnOpen: true),
      closeRead: read,
    );
    phone.loseForeground();
    await tester.pump(const Duration(milliseconds: 50));
    phone.regainForeground();
    read.complete();
    await _settle(tester);
    expect(phone.starts, isEmpty);
    await _tap(tester, 'tuner-start-stop');
    await _settle(tester);
    expect(phone.starts, ['record']);
  });

  _case('setup: only an end of the measurement is spoken', (tester) async {
    final phone = await _open(tester, () => _wizard(SetupStep.room));
    Finder live() => find.ancestor(
      of: find.byKey(const Key('setup-room-status')),
      matching: find.byWidgetPredicate(
        (w) => w is Semantics && (w.properties.liveRegion ?? false),
      ),
    );
    await _tap(tester, 'setup-primary');
    await _settle(tester);
    expect(phone.starts, ['record']);
    expect(find.byKey(const Key('setup-room-status')), findsOneWidget);
    expect(live(), findsNothing, reason: 'a voice would be measured');
    phone.loseForeground();
    phone.regainForeground();
    await _settle(tester);
    expect(live(), findsOneWidget);
  });

  test('the text names the button by its real label in all 14 languages', () {
    for (final locale in ostinatoSupportedLocales) {
      final tag = canonicalLanguageTag(locale);
      final messages =
          (jsonDecode(File('assets/l10n/$tag.json').readAsStringSync())
                  as Map<String, dynamic>)['messages']
              as Map<String, dynamic>;
      for (final (text, button) in [
        (TunerCopy.phaseDenied, TunerCopy.start),
        (VoiceCopy.micDenied, VoiceCopy.start),
        (FirstMinutesCopy.voiceDenied, FirstMinutesCopy.voiceAllow),
      ]) {
        final shown = messages[appMessageIds[text]] as String;
        expect(shown, contains(messages[appMessageIds[button]]), reason: tag);
        if (tag != 'en') expect(shown, isNot(text.$1), reason: tag);
      }
    }
  });
}
