// O2-064 (OST-072/074): the stage and the plain practice screen show the SAME
// camera mirror card, and the camera cannot open while an exercise starts,
// counts in, plays, is paused or shows its result. The camera is released
// before the microphone can start, and the other way round.
//
// The release flag stays false; these tests inject `cameraLessonsOpen: true`
// with a scripted camera, so the claim is "the path works", never "the camera
// works on a phone". Every state check also runs on a deliberately BROKEN
// screen (a card that ignores the run) and must fail there.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/audio/audio_capture_channel.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/audio/practice_audio_lease.dart';
import 'package:ostinato/app/camera_session.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/design/ostinato_theme.dart';
import 'package:ostinato/app/ostinato_release_policy.dart';
import 'package:ostinato/app/practice/camera/camera_lesson.dart';
import 'package:ostinato/app/practice/camera/camera_lesson_copy.dart';
import 'package:ostinato/app/practice/camera/mirror_camera.dart';
import 'package:ostinato/app/practice/camera/mirror_hold_screen.dart';
import 'package:ostinato/app/practice/loop/practice_loop_mirror_card.dart';
import 'package:ostinato/app/practice/loop/practice_loop_screen.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/practice_result_screen.dart';
import 'package:ostinato/app/practice/loop/practice_session_controller.dart';
import 'package:ostinato/app/practice/loop/reference_listen.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';
import 'package:ostinato/app/stage/listening_off_store.dart';
import 'package:ostinato/app/stage/stage_home_screen.dart';
import 'package:ostinato_posture/ostinato_posture.dart';
import 'package:permission_handler/permission_handler.dart';

import 'support/fake_practice_audio_port.dart';
import 'support/localized_widget_ready.dart';
import 'support/ux_05f_rig.dart';

const _id = 'gtr-s1-m03-07';

V1Lesson _lesson() => V1Lesson.fromJson(
  jsonDecode(File('content/v1/gtr/$_id.json').readAsStringSync()),
);

enum _Where { plain, stage }

final class _Mirror implements MirrorCamera {
  _Mirror(this.world);
  final _World world;
  bool live = false, closed = false;

  @override
  Future<SurfaceState?> open() async {
    world.opens++;
    if (world.rig.channel.isRunning) world.overlap = true;
    await world.openGate?.future;
    if (world.failure != null) return world.failure;
    if (closed) return const CameraUnavailable('camera-busy');
    live = true;
    world.live++;
    return null;
  }

  @override
  Widget preview() => const SizedBox(key: Key('script-preview'), height: 40);

  @override
  Future<void> close() async {
    if (!closed) world.closes++;
    closed = true;
    await world.closeGate?.future;
    if (live) world.live--;
    live = false;
  }
}

/// A progress store whose write can wait (the result opens after it).
final class _Progress implements V1PracticeProgress {
  Completer<void>? gate;

  @override
  Future<Map<String, V1PracticeRecord>> load() async => {};

  @override
  Future<V1PracticeRecord> recordRun(
    String id,
    PracticeRunSummary s, {
    DateTime? at,
  }) async {
    await gate?.future;
    return V1PracticeRecord(lessonId: id);
  }
}

class _World {
  _World({PermissionStatus mic = PermissionStatus.granted})
    : rig = Rig05f(permission: mic);
  final Rig05f rig;
  final progress = _Progress();
  SurfaceState? failure;
  Completer<void>? closeGate, openGate;
  int opens = 0, closes = 0, live = 0, tuners = 0;
  bool overlap = false;
  ReferenceListenController? listen;

  Widget home(_Where where, {Future<bool> Function()? beforeStart}) =>
      switch (where) {
        _Where.plain => PracticeLoopScreen(
          lesson: _lesson(),
          progress: progress,
          seed: 1,
          setupStore: MemorySetupProfileStore(),
          controllerFactory: rig.factory,
          cameraLessonsOpen: true,
          mirrorCamera: () => _Mirror(this),
          listenController: listen,
          beforeStart: beforeStart,
        ),
        _Where.stage => StageHomeScreen(
          catalog: V1CourseCatalog([_lesson()]),
          progressFactory: (_) => progress,
          checksFactory: (_) => Checks05f(),
          controllerFactory: rig.factory,
          seed: 1,
          setupStore: MemorySetupProfileStore(),
          listeningOffStore: MemoryListeningOffStore(),
          micStatus: () async => PermissionStatus.denied,
          tunerOpener: (_) async => tuners++,
          cameraLessonsOpen: true,
          mirrorCamera: () => _Mirror(this),
        ),
      };
}

final _card = find.byKey(const Key('practice-mirror-card'));
final _button = find.byKey(const Key('practice-mirror-rehearsal'));
final _play = find.byKey(const Key('practice-start'));
final _back = find.byKey(const Key('mirror-hold-back'));

Future<void> _pump(
  WidgetTester t,
  _World w,
  _Where where, {
  String tag = 'en',
  double scale = 1,
  Size size = const Size(900, 3000),
  bool broken = false,
  Future<bool> Function()? beforeStart,
}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final home = w.home(where, beforeStart: beforeStart);
  await t.pumpWidget(
    MaterialApp(
      theme: ostinatoTheme(),
      locale: localeForLanguageTag(tag),
      supportedLocales: appSupportedLocales,
      localizationsDelegates: appLocalizationsDelegates,
      builder: (c, child) => MediaQuery(
        data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: broken ? _BrokenHost(world: w, child: home) : home,
    ),
  );
  await waitForLocalizedFixture(
    t,
    languageTag: tag,
    anchor: switch (where) {
      _Where.plain => find.byType(PracticeLoopScreen),
      _Where.stage => find.byType(StageHomeScreen),
    },
    reason: '${where.name} $tag',
  );
  await t.pump();
  await t.pump();
}

/// What must never ship: a mirror card that ignores the state of the run.
class _BrokenHost extends StatelessWidget {
  const _BrokenHost({required this.world, required this.child});
  final _World world;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Material(
        child: TextButton(
          key: const Key('practice-mirror-rehearsal'),
          onPressed: () => unawaited(
            openMirrorHold(
              context,
              title: 'broken',
              holdSeconds: 30,
              camera: () => _Mirror(world),
            ),
          ),
          child: const SizedBox(key: Key('practice-mirror-card'), height: 20),
        ),
      ),
      Expanded(child: child),
    ],
  );
}

/// The claim of the row: in this state no camera can be opened. It also tries.
Future<void> _expectNoCamera(WidgetTester t, _World w, String state) async {
  final before = w.opens;
  if (_button.evaluate().isNotEmpty) {
    await t.tap(_button.first, warnIfMissed: false);
    await t.pump();
    await t.pump();
  }
  expect(w.opens, before, reason: '$state: the camera opened');
  expect(find.byType(MirrorHoldScreen), findsNothing, reason: state);
  expect(_card, findsNothing, reason: '$state: the card is shown');
}

/// The claim before and after a run: one card, and it opens the mirror.
Future<void> _expectMirrorWorks(WidgetTester t, _World w, String state) async {
  expect(_card, findsOneWidget, reason: '$state: no card');
  final before = w.opens;
  await t.ensureVisible(_button);
  await t.tap(_button);
  await t.pumpAndSettle();
  expect(w.opens, before + 1, reason: '$state: the mirror did not open');
  await t.tap(_back);
  await t.pumpAndSettle();
  expect(w.live, 0, reason: '$state: the camera stayed open');
}

Future<void> _tapPlay(WidgetTester t) async {
  await t.ensureVisible(_play);
  await t.tap(_play);
  await t.pump();
}

/// Quiet noise until [until] holds (pure silence fails the run).
Future<void> _feed(WidgetTester t, Rig05f rig, bool Function() until) async {
  final c = rig.controller!;
  final noise = math.Random(1);
  for (var i = 0; i < 500 && !until(); i++) {
    final x = Float64List(4800);
    for (var k = 0; k < x.length; k++) {
      x[k] = (noise.nextDouble() * 2 - 1) * .002;
    }
    rig.channel.pushChunk(x, sampleRate: 48000, tNativeUs: rig.local);
    rig.local += 100000;
    await t.pump();
    if (rig.channel.metronome != null && c.timeline == null) {
      rig.channel.pushMetronomeAnchor(rig.local + 200000);
      await t.pump();
    }
    c.tick();
    await t.pump();
  }
  expect(until(), isTrue, reason: 'the awaited run state was not reached');
}

/// Brings the screen to [state] with real taps and a fake microphone.
Future<void> _reach(WidgetTester t, _World w, String state) async {
  final rig = w.rig;
  final c = rig.controller!;
  if (state == 'result pending') w.progress.gate = Completer<void>();
  await _tapPlay(t);
  await t.pump();
  await t.pump(const Duration(milliseconds: 50));
  if (state == 'starting') {
    expect(c.phase, PracticePhase.starting);
    return;
  }
  await _feed(t, rig, () => c.phase == PracticePhase.running);
  if (state == 'count-in') {
    c.tick();
    await t.pump();
    expect(c.displayBeat, lessThan(0));
    return;
  }
  await _feed(t, rig, () => c.displayBeat > 0);
  if (state == 'playing') {
    expect(c.phase, PracticePhase.running);
    return;
  }
  if (state == 'paused') {
    await c.pauseForBackground();
    await t.pump();
    expect(c.phase, PracticePhase.paused);
    return;
  }
  await _feed(t, rig, () => c.phase == PracticePhase.finished);
  await t.pump();
}

Future<void> _end(WidgetTester t, _World w) async {
  w.progress.gate?.complete();
  if (w.closeGate?.isCompleted == false) w.closeGate!.complete();
  await t.pump();
  expect(w.overlap, isFalse, reason: 'a camera opened next to a microphone');
  expect(
    w.rig.channel.isRunning && w.live > 0,
    isFalse,
    reason: 'a microphone started next to a camera',
  );
  await dispose05f(t, w.rig);
}

/// A native capture whose stop is never confirmed.
final class _StuckChannel
    implements AudioCaptureChannel, AudioCaptureCloseControl {
  final _events = StreamController<RawAudioEvent>.broadcast();
  @override
  Stream<RawAudioEvent> get events => _events.stream;
  @override
  Future<void> start({required int sampleRate}) async {}
  @override
  Future<void> stop() async => throw StateError('native stop failed');
  @override
  String? get attemptId => 'stuck-1';
  @override
  Future<AudioCaptureCloseState> readCloseState() async =>
      const AudioCaptureCloseState.clear();
  @override
  Future<void> stopAttempt(String attemptId) => stop();
  @override
  Future<void> retryStopAttempt(String attemptId) => stop();
}

final class _SlowPort implements ReferencePlaybackPort {
  _SlowPort(this.lease);
  final PracticeAudioLease lease;
  final gate = Completer<void>();
  @override
  Future<String?> stage(Float32List samples, int sampleRate) async => 'ref-1';
  @override
  Future<PracticeAudioTicket?> open(String assetId) async =>
      (await lease.acquire(
        PracticeAudioSide.output,
        context: lease.captureContext(),
        assetId: assetId,
      )).ticket;
  @override
  Future<void> release(PracticeAudioTicket ticket) async {
    await gate.future;
    await lease.release(ticket);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    resetAudioCaptureCoordinatorForTest();
    resetCameraSessionForTesting();
  });

  test('the release flag is closed; exactly these five lessons', () {
    expect(ostinatoCameraLessonsOpen, isFalse);
    expect(v1MirrorRehearsals.keys, [
      'gtr-s1-m03-07',
      'gtr-s2-m06-01',
      'gtr-s2-m06-02',
      'gtr-s2-m08-05',
      'gtr-s3-m12-01',
    ]);
  });

  testWidgets('stage and plain practice show the same card and words', (
    t,
  ) async {
    final words = <_Where, List<String>>{};
    for (final where in _Where.values) {
      final w = _World();
      await _pump(t, w, where);
      expect(find.byType(PracticeMirrorCard), findsOneWidget);
      words[where] = [
        for (final x in t.widgetList<Text>(
          find.descendant(of: _card, matching: find.byType(Text)),
        ))
          x.data!,
      ];
      await _end(t, w);
    }
    expect(words[_Where.plain], hasLength(3));
    expect(words[_Where.stage], words[_Where.plain]);
  });

  testWidgets('stage with the real flag: no card', (t) async {
    final rig = Rig05f();
    await boot05f(t, stage05f(rig, V1CourseCatalog([_lesson()])));
    expect(find.byType(PracticeMirrorCard), findsOneWidget);
    expect(_card, findsNothing);
    await dispose05f(t, rig);
  });

  for (final where in _Where.values) {
    group('${where.name}:', () {
      const closed = [
        'starting',
        'count-in',
        'playing',
        'paused',
        'result pending',
      ];
      for (final state in closed) {
        testWidgets('$state: the camera cannot be opened', (t) async {
          final w = _World();
          await _pump(t, w, where);
          await _reach(t, w, state);
          await _expectNoCamera(t, w, state);
          await _end(t, w);
        });
        testWidgets('$state: BROKEN card is caught', (t) async {
          final w = _World();
          await _pump(t, w, where, broken: true);
          await _reach(t, w, state);
          Object? caught;
          try {
            await _expectNoCamera(t, w, state);
          } on TestFailure catch (e) {
            caught = e;
          }
          expect(caught, isNotNull, reason: 'the check must see it');
          w.overlap = false; // the broken card's own fault
          await t.pumpWidget(const SizedBox());
          await _end(t, w);
        });
      }

      testWidgets('idle: the mirror opens and closes; BROKEN (no card) is '
          'caught', (t) async {
        final w = _World();
        await _pump(t, w, where);
        await _expectMirrorWorks(t, w, 'idle');
        expect(w.rig.channel.attemptId, isNull);
        // Broken: the card gone although nothing runs.
        await _reach(t, w, 'playing');
        await expectLater(
          _expectMirrorWorks(t, w, 'idle'),
          throwsA(isA<TestFailure>()),
        );
        await _end(t, w);
      });

      testWidgets('finished: the card is back once the result closed', (
        t,
      ) async {
        final w = _World();
        await _pump(t, w, where);
        await _reach(t, w, 'finished');
        await t.pumpAndSettle();
        expect(find.byType(PracticeResultScreen), findsOneWidget);
        await _expectNoCamera(t, w, 'result open');
        t
            .state<NavigatorState>(find.byType(Navigator).first)
            .pop(const ResultActionRetry());
        await t.pumpAndSettle();
        await _expectMirrorWorks(t, w, 'finished');
        await _end(t, w);
      });

      testWidgets('Play and the mirror tapped in one frame: only one starts', (
        t,
      ) async {
        final w = _World();
        await _pump(t, w, where);
        await t.tap(_play);
        await t.tap(_button, warnIfMissed: false);
        await t.pump();
        await t.pump(const Duration(milliseconds: 50));
        expect(w.opens, 0);
        expect(w.rig.channel.attemptId, isNotNull);
        await _end(t, w);

        final v = _World();
        await _pump(t, v, where);
        // A close under way keeps the opening window open for the second tap.
        final mic = Completer<void>();
        noteAudioClosing(mic.future);
        await t.tap(_button);
        await t.tap(_play, warnIfMissed: false);
        expect(v.rig.controller!.phase, PracticePhase.idle);
        mic.complete();
        await t.pumpAndSettle();
        expect(v.opens, 1);
        expect(v.rig.channel.attemptId, isNull);
        await t.tap(_back);
        await t.pumpAndSettle();
        await _end(t, v);
      });

      testWidgets('back: the camera goes at once and Play waits for it', (
        t,
      ) async {
        final w = _World()..closeGate = Completer<void>();
        await _pump(t, w, where);
        await t.tap(_button);
        await t.pumpAndSettle();
        expect(w.live, 1);
        await t.tap(_back);
        await t.pump();
        expect(w.closes, 1, reason: 'not at the end of the animation');
        expect(find.byKey(const Key('script-preview')), findsNothing);
        await t.pumpAndSettle();
        expect(find.byType(MirrorHoldScreen), findsNothing);
        // The camera is still closing: nothing may start the microphone.
        expect(t.widget<FilledButton>(_play).onPressed, isNull);
        await t.tap(_play, warnIfMissed: false);
        await t.pump();
        expect(w.rig.channel.attemptId, isNull);
        w.closeGate!.complete();
        await t.pump();
        await t.pump();
        expect(w.live, 0);
        expect(w.closes, 1);
        expect(t.widget<FilledButton>(_play).onPressed, isNotNull);
        await _reach(t, w, 'playing');
        await _end(t, w);
      });

      testWidgets('a microphone still closing keeps the camera shut', (
        t,
      ) async {
        final w = _World();
        await _pump(t, w, where);
        final mic = Completer<void>();
        noteAudioClosing(mic.future);
        await t.tap(_button);
        await t.pump();
        await t.pump();
        expect(w.opens, 0);
        expect(find.byType(MirrorHoldScreen), findsNothing);
        mic.complete();
        await t.pumpAndSettle();
        expect(w.opens, 1);
        await t.tap(_back);
        await t.pumpAndSettle();
        await _end(t, w);
      });

      testWidgets('a microphone close that failed: no camera, honest line, '
          'the lesson goes on', (t) async {
        final w = _World();
        await _pump(t, w, where);
        final mic = Completer<void>();
        noteAudioClosing(mic.future);
        await t.tap(_button);
        await t.pump();
        mic.completeError(StateError('close failed'));
        await t.pumpAndSettle();
        expect(w.opens, 0);
        expect(
          find.text(CameraLessonCopy.rehearsalUnavailable.$1),
          findsOneWidget,
        );
        await t.tap(_back);
        await t.pumpAndSettle();
        expect(t.widget<FilledButton>(_play).onPressed, isNotNull);
        await _end(t, w);
      });

      testWidgets('a microphone close the native side never confirmed: no '
          'camera', (t) async {
        final w = _World();
        await _pump(t, w, where);
        await _reach(t, w, 'count-in');
        final stuck = AudioInputController(
          channel: _StuckChannel(),
          requestMicrophonePermission: () async => PermissionStatus.granted,
        );
        // The run is dropped (nothing heard), then another capture's stop is
        // never confirmed by the native side.
        await w.rig.controller!.stopForSetup();
        await t.pump();
        await stuck.start(sampleRate: 48000);
        await expectLater(stuck.stop(), throwsA(anything));
        await t.pump();
        await t.tap(_button);
        await t.pumpAndSettle();
        expect(w.opens, 0);
        expect(
          find.text(CameraLessonCopy.rehearsalUnavailable.$1),
          findsOneWidget,
        );
        await t.tap(_back);
        await t.pumpAndSettle();
        resetAudioCaptureCoordinatorForTest();
        await _end(t, w);
      });

      testWidgets('left while the camera still starts: closed, no error, '
          'Play is back', (t) async {
        final w = _World()
          ..openGate = Completer<void>()
          ..closeGate = Completer<void>();
        await _pump(t, w, where);
        await t.tap(_button);
        await t.pumpAndSettle();
        await t.tap(_back);
        await t.pumpAndSettle();
        expect(w.closes, 1);
        expect(t.widget<FilledButton>(_play).onPressed, isNull);
        w.openGate!.complete();
        await t.pump();
        w.closeGate!.complete();
        await t.pump();
        await t.pump();
        expect(t.takeException(), isNull);
        expect(w.live, 0);
        expect(t.widget<FilledButton>(_play).onPressed, isNotNull);
        await _end(t, w);
      });

      testWidgets('a camera that never lets go: the start fails openly and '
          'can be tried again', (t) async {
        final w = _World();
        await _pump(t, w, where);
        final camera = Completer<void>();
        holdCameraUntil(camera.future, () {});
        await _tapPlay(t);
        await t.pump(const Duration(seconds: 4));
        await t.pump();
        expect(w.rig.channel.attemptId, isNull);
        expect(w.rig.controller!.phase, PracticePhase.failed);
        expect(find.byKey(const Key('practice-failure')), findsWidgets);
        camera.complete();
        await t.pump();
        await _reach(t, w, 'playing');
        await _end(t, w);
      });

      testWidgets('the mirror left with a hung camera: Play comes back', (
        t,
      ) async {
        final w = _World()..closeGate = Completer<void>();
        await _pump(t, w, where);
        await t.tap(_button);
        await t.pumpAndSettle();
        await t.tap(_back);
        await t.pump();
        await t.pump(mirrorCloseWait);
        await t.pumpAndSettle();
        expect(t.widget<FilledButton>(_play).onPressed, isNotNull);
        await _end(t, w);
      });

      testWidgets('Continue after a pause waits for a camera too', (t) async {
        final w = _World();
        await _pump(t, w, where);
        await _reach(t, w, 'paused');
        final before = w.rig.channel.attemptId;
        final camera = Completer<void>();
        holdCameraUntil(camera.future, () {});
        unawaited(w.rig.controller!.resumeAfterBackground());
        await t.pump();
        await t.pump(const Duration(milliseconds: 50));
        expect(w.rig.channel.attemptId, before);
        expect(w.rig.channel.isRunning, isFalse);
        await _expectNoCamera(t, w, 'continuing');
        camera.complete();
        await t.pump();
        await t.pump(const Duration(milliseconds: 50));
        expect(w.rig.channel.isRunning, isTrue);
        await _end(t, w);
      });

      testWidgets('the app left with the mirror open: the camera goes', (
        t,
      ) async {
        final w = _World();
        await _pump(t, w, where);
        await t.tap(_button);
        await t.pumpAndSettle();
        expect(w.live, 1);
        for (final s in const [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
        ]) {
          t.binding.handleAppLifecycleStateChanged(s);
        }
        await t.pump();
        expect(w.live, 0);
        for (final s in const [
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]) {
          t.binding.handleAppLifecycleStateChanged(s);
        }
        await t.pumpAndSettle();
        expect(w.live, 1);
        await t.tap(_back);
        await t.pumpAndSettle();
        expect(w.live, 0);
        await _reach(t, w, 'playing');
        await _end(t, w);
      });

      testWidgets('Play lets go of a camera another screen still closes', (
        t,
      ) async {
        final w = _World();
        await _pump(t, w, where);
        final camera = Completer<void>();
        holdCameraUntil(camera.future, () {});
        await _tapPlay(t);
        await t.pump(const Duration(milliseconds: 50));
        expect(w.rig.channel.attemptId, isNull, reason: 'the camera is open');
        await _expectNoCamera(t, w, 'waiting for the camera');
        camera.complete();
        await t.pump();
        await t.pump();
        await t.pump(const Duration(milliseconds: 50));
        expect(w.rig.channel.attemptId, isNotNull);
        await _end(t, w);
      });

      for (final (name, failure) in <(String, SurfaceState)>[
        ('no camera', const CameraUnavailable('no-camera')),
        ('refused', const PermissionDeniedRetriable()),
        ('refused for good', const PermissionDeniedPermanent()),
      ]) {
        testWidgets('$name: the lesson is still playable', (t) async {
          final w = _World()..failure = failure;
          await _pump(t, w, where);
          await _expectMirrorWorks(t, w, name);
          await _reach(t, w, 'playing');
          await _expectNoCamera(t, w, 'playing');
          await _end(t, w);
        });
      }

      testWidgets('microphone refused: the card is still offered', (t) async {
        final w = _World(mic: PermissionStatus.denied);
        await _pump(t, w, where);
        await _tapPlay(t);
        await t.pump();
        await t.pump(const Duration(milliseconds: 50));
        expect(w.rig.controller!.phase, PracticePhase.failed);
        await _expectMirrorWorks(t, w, 'failed');
        await _end(t, w);
      });

      for (final (tag, scale, size) in <(String, double, Size)>[
        ('en', 2.0, const Size(360, 640)),
        ('en', 2.0, const Size(390, 844)),
        ('de', 1.3, const Size(360, 640)),
        ('ar', 1.0, const Size(390, 844)),
        ('ar', 2.0, const Size(360, 640)),
      ]) {
        testWidgets('$tag at ${scale}x, ${size.width.toInt()} wide: the card '
            'fits and its button works', (t) async {
          final w = _World();
          await _pump(t, w, where, tag: tag, scale: scale, size: size);
          expect(t.takeException(), isNull);
          await t.ensureVisible(_button);
          await t.pumpAndSettle();
          expect(
            Directionality.of(t.element(_button)),
            tag == 'ar' ? TextDirection.rtl : TextDirection.ltr,
          );
          final box = t.getRect(_card);
          expect(box.left, greaterThanOrEqualTo(0));
          expect(box.right, lessThanOrEqualTo(size.width));
          final icon = t.getCenter(
            find.descendant(of: _button, matching: find.byType(Icon)),
          );
          final label = t.getCenter(
            find.descendant(of: _button, matching: find.byType(Text)),
          );
          expect(icon.dx > label.dx, tag == 'ar', reason: 'icon side');
          expect(t.getSize(_button).height, greaterThanOrEqualTo(48));
          // The part of the button inside the scrolling body: the stage's body
          // is only a strip on a 360x640 phone at 2x (an older limit, OST-158).
          final body = t.getRect(
            find
                .ancestor(
                  of: _card,
                  matching: find.byType(SingleChildScrollView),
                )
                .first,
          );
          await t.tapAt(t.getRect(_button).intersect(body).center);
          await t.pumpAndSettle();
          expect(w.opens, 1);
          await t.scrollUntilVisible(
            _back,
            100,
            scrollable: find.descendant(
              of: find.byType(MirrorHoldScreen),
              matching: find.byType(Scrollable),
            ),
          );
          await t.pumpAndSettle();
          await t.tap(_back);
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);
          await _end(t, w);
        });
      }
    });
  }

  testWidgets('plain: while the start check is asked the camera is shut; a '
      'refusal brings the card back', (t) async {
    final w = _World();
    final answer = Completer<bool>();
    await _pump(t, w, _Where.plain, beforeStart: () => answer.future);
    await _tapPlay(t);
    await _expectNoCamera(t, w, 'start check');
    answer.complete(false);
    await t.pump();
    await t.pump();
    expect(w.rig.channel.attemptId, isNull);
    await _expectMirrorWorks(t, w, 'refused start');
    await _end(t, w);
  });

  testWidgets('plain: a run begun while the reference still stops', (t) async {
    final port = _SlowPort(PracticeAudioLease(port: FakePracticeAudioPort()));
    final w = _World()..listen = ReferenceListenController();
    await _pump(t, w, _Where.plain);
    await t.runAsync(
      () => w.listen!.playClip(
        port,
        () async => (samples: Float32List(44100 * 20), sampleRate: 44100),
      ),
    );
    await _tapPlay(t);
    expect(w.rig.controller!.phase, PracticePhase.idle);
    await _expectNoCamera(t, w, 'reference stopping before the run');
    expect(w.rig.channel.attemptId, isNull);
    port.gate.complete();
    await t.pump();
    await t.pump();
    await t.pump(const Duration(milliseconds: 50));
    expect(w.rig.channel.attemptId, isNotNull, reason: 'the run then starts');
    await _end(t, w);
  });

  testWidgets('a start stopped while it waits for a camera does not kill the '
      'next start', (t) async {
    final rig = Rig05f();
    final camera = Completer<void>();
    holdCameraUntil(camera.future, () {});
    unawaited(rig.audio.start(sampleRate: 48000));
    await t.pump(const Duration(seconds: 1));
    await rig.audio.stop();
    unawaited(rig.audio.start(sampleRate: 48000));
    await t.pump(const Duration(milliseconds: 2500)); // the first times out
    expect(rig.channel.isRunning, isFalse);
    camera.complete();
    await t.pump();
    await t.pump();
    expect(rig.channel.isRunning, isTrue, reason: 'the second start goes on');
    await dispose05f(t, rig);
  });

  group('stage lock:', () {
    final handles = find.byKey(const Key('stage-handles'));

    testWidgets('no handle, shelf or layer while the camera opens or closes', (
      t,
    ) async {
      final w = _World()..closeGate = Completer<void>();
      await _pump(t, w, _Where.stage);
      final mic = Completer<void>();
      noteAudioClosing(mic.future);
      expect(handles, findsOneWidget);
      await t.tap(_button);
      await t.pump();
      expect(handles, findsNothing, reason: 'opening');
      mic.complete();
      await t.pumpAndSettle();
      await t.tap(_back);
      await t.pumpAndSettle();
      expect(handles, findsNothing, reason: 'the camera is closing');
      w.closeGate!.complete();
      await t.pump();
      await t.pump();
      expect(handles, findsOneWidget);
      await t.tap(find.byKey(const Key('stage-handle-setup')));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('stage-device-layer')), findsOneWidget);
      await _end(t, w);
    });

    testWidgets('back while the mirror opens: no mirror, stage usable', (
      t,
    ) async {
      final w = _World();
      await _pump(t, w, _Where.stage);
      final mic = Completer<void>();
      noteAudioClosing(mic.future);
      await t.tap(_button);
      await t.pump();
      await t.binding.handlePopRoute();
      await t.pump();
      mic.complete();
      await t.pumpAndSettle();
      expect(w.opens, 0);
      expect(handles, findsOneWidget);
      expect(t.widget<FilledButton>(_play).onPressed, isNotNull);
      await _expectMirrorWorks(t, w, 'after back');
      await _end(t, w);
    });

    testWidgets('listening off: its tuner is shut while the camera closes', (
      t,
    ) async {
      final w = _World(mic: PermissionStatus.denied)
        ..closeGate = Completer<void>();
      await _pump(t, w, _Where.stage);
      await _tapPlay(t);
      await t.pump();
      await t.pump(const Duration(milliseconds: 50));
      final tune = find.descendant(
        of: find.byWidgetPredicate(
          (x) => x.key == null && x is SingleChildScrollView,
        ),
        matching: find.byKey(const Key('session-tuning-gate-tune')),
      );
      expect(tune, findsWidgets);
      await t.ensureVisible(_button);
      await t.tap(_button);
      await t.pumpAndSettle();
      await t.tap(_back);
      await t.pumpAndSettle();
      expect(t.widget<FilledButton>(tune.first).onPressed, isNull);
      w.closeGate!.complete();
      await t.pump();
      await t.pump();
      expect(t.widget<FilledButton>(tune.first).onPressed, isNotNull);
      await _end(t, w);
    });
  });
}
