// OST-074 camera step A: a mirror rehearsal card on the practice screen of
// the three strumming lessons and (O2-076) of m08-05 and m12-01. The release flag
// `ostinatoCameraLessonsOpen` stays false; these tests inject
// `cameraLessonsOpen: true` with a scripted mirror camera, so the claim is
// "the path works end to end", never "the camera works".
//
// Reused rigs: `Rig05f` (test/support/ux_05f_rig.dart: a real
// PracticeSessionController over FakeAudioCaptureChannel) for the microphone
// side, `FakePracticeAudioPort` for the reference audio.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_message_ids.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/audio/practice_audio_lease.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/ostinato_release_policy.dart';
import 'package:ostinato/app/tuner/tuner_screen.dart' show TunerScreen;
import 'package:ostinato/app/practice/camera/camera_lesson_copy.dart';
import 'package:ostinato/app/practice/camera/mirror_camera.dart';
import 'package:ostinato/app/practice/camera/mirror_hold_screen.dart';
import 'package:ostinato/app/practice/loop/practice_loop_screen.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/practice_result_screen.dart';
import 'package:ostinato/app/practice/loop/practice_session_controller.dart';
import 'package:ostinato/app/practice/loop/reference_listen.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';
import 'package:ostinato/app/practice/setup/setup_wizard_screen.dart'
    show SetupStep;
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato_posture/ostinato_posture.dart';

import 'support/fake_practice_audio_port.dart';
import 'support/l10n_union.dart';
import 'support/practice_host.dart';
import 'support/ux_05f_rig.dart';

const _strumming = ['gtr-s1-m03-07', 'gtr-s2-m06-01', 'gtr-s2-m06-02'];
const _fretting = 'gtr-s2-m08-05';
const _plucking = 'gtr-s3-m12-01';
const _lessons = [..._strumming, _fretting, _plucking];
const _notInMap = 'gtr-s1-m02-02';

const _intro =
    'Before you play, you can open the camera mirror for 30 seconds and '
    'watch your strumming hand: it stays loose and keeps moving down and up. '
    'The camera asks for permission when you open it. The mirror gives no '
    'hint and no score. The image is processed on this device.';
const _live = 'Mirror on · watch your strumming hand.';
const _introTail =
    ' The camera asks for permission when you open it. The mirror gives no '
    'hint and no score. The image is processed on this device.';
const _introFretting =
    'Before you play, you can open the camera mirror for 30 seconds, try '
    '1-2-3-4 slowly and watch your fretting hand: unused fingertips stay '
    'close to the strings.$_introTail';
const _introPlucking =
    'Before you play, you can open the camera mirror for 30 seconds and '
    'watch your plucking hand: the thumb rests on its bass string before it '
    'plucks, and the hand stays still.$_introTail';
const _liveFretting = 'Mirror on · watch your fretting hand.';
const _livePlucking = 'Mirror on · watch your plucking hand.';

/// Each lesson's own card text and live line.
(String, String) _words(String id) => switch (id) {
  _fretting => (_introFretting, _liveFretting),
  _plucking => (_introPlucking, _livePlucking),
  _ => (_intro, _live),
};

V1Lesson _lesson(String id) => V1Lesson.fromJson(
  jsonDecode(File('content/v1/gtr/$id.json').readAsStringSync()),
);

final class _ScriptMirror implements MirrorCamera {
  _ScriptMirror({this.result});
  final SurfaceState? result;
  int opens = 0;
  int closes = 0;
  @override
  Future<SurfaceState?> open() async {
    opens++;
    return result;
  }

  @override
  Widget preview() => const SizedBox(key: Key('script-preview'), height: 40);
  @override
  Future<void> close() async => closes++;
}

/// Counts what a finished run would have written.
final class _CountingProgress implements V1PracticeProgress {
  int records = 0;
  @override
  Future<Map<String, V1PracticeRecord>> load() async => {};
  @override
  Future<V1PracticeRecord> recordRun(
    String id,
    PracticeRunSummary s, {
    DateTime? at,
  }) {
    records++;
    return Future.value(V1PracticeRecord(lessonId: id));
  }
}

final class _Port implements ReferencePlaybackPort {
  _Port(this.lease);
  final PracticeAudioLease lease;
  int released = 0;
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
    released++;
    await lease.release(ticket);
  }
}

/// A reference port whose release waits for the test (a slow native release).
final class _SlowPort extends _Port {
  _SlowPort(super.lease);
  final gate = Completer<void>();
  @override
  Future<void> release(PracticeAudioTicket ticket) async {
    await gate.future;
    await super.release(ticket);
  }
}

/// A reference port whose release throws.
final class _ThrowPort extends _Port {
  _ThrowPort(super.lease);
  @override
  Future<void> release(PracticeAudioTicket ticket) async =>
      throw StateError('release failed');
}

List<String> _watchChannels() {
  final calls = <String>[];
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  for (final name in const [
    'motion_camera/control',
    'flutter.baseflow.com/permissions/methods',
    'plugins.flutter.io/camera',
  ]) {
    messenger.setMockMethodCallHandler(MethodChannel(name), (call) async {
      calls.add('$name ${call.method}');
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(MethodChannel(name), null),
    );
  }
  return calls;
}

void _tall(WidgetTester tester) {
  tester.view.physicalSize = const Size(900, 4000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

final _card = find.byKey(const Key('practice-mirror-card'));
final _button = find.byKey(const Key('practice-mirror-rehearsal'));
final _play = find.byKey(const Key('practice-start'));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(resetAudioCaptureCoordinatorForTest);

  late Rig05f rig;
  late _CountingProgress progress;
  late int finished;

  Widget screen(
    String id, {
    bool? open,
    _ScriptMirror? mirror,
    bool stage = false,
    ReferenceListenController? listen,
    Future<void> Function(BuildContext, SetupStep)? setup,
  }) {
    rig = Rig05f();
    return practiceHost(
      PracticeLoopScreen(
        lesson: _lesson(id),
        progress: progress,
        seed: 1,
        stageMode: stage,
        listenController: listen,
        openSetup: setup,
        setupStore: MemorySetupProfileStore(),
        controllerFactory: rig.factory,
        onSessionFinished: (_) => finished++,
        // `open == null` leaves the real default (the closed release flag).
        cameraLessonsOpen: open ?? ostinatoCameraLessonsOpen,
        mirrorCamera: mirror == null ? null : () => mirror,
      ),
    );
  }

  setUp(() {
    progress = _CountingProgress();
    finished = 0;
  });

  group('1. release flag closed (the real default)', () {
    test('the real flag is false', () {
      expect(ostinatoCameraLessonsOpen, isFalse);
    });
    for (final id in _lessons) {
      testWidgets('$id: no card, no camera channel call', (tester) async {
        _tall(tester);
        final calls = _watchChannels();
        final mirror = _ScriptMirror();
        await tester.pumpWidget(screen(id, mirror: mirror));
        await tester.pump();
        await tester.pump();
        expect(_card, findsNothing);
        expect(_button, findsNothing);
        expect(find.text('Camera mirror'), findsNothing);
        expect(mirror.opens, 0);
        expect(calls, isEmpty);
        await dispose05f(tester, rig);
      });
    }
  });

  group('2. flag open: card and Play', () {
    for (final id in _lessons) {
      testWidgets('$id: card with the intro and the button, Play enabled', (
        tester,
      ) async {
        _tall(tester);
        await tester.pumpWidget(screen(id, open: true));
        await tester.pump();
        await tester.pump();
        expect(_card, findsOneWidget);
        expect(find.text('Camera mirror'), findsOneWidget);
        expect(find.text(_words(id).$1), findsOneWidget);
        expect(find.text('Open the mirror'), findsOneWidget);
        expect(_button, findsOneWidget);
        final play = tester.widget<FilledButton>(_play);
        expect(play.onPressed, isNotNull);
        await dispose05f(tester, rig);
      });
    }
  });

  group('3. opening the mirror', () {
    for (final byBack in [false, true]) {
      testWidgets(
        byBack
            ? 'back: camera closed once, nothing recorded, Play enabled'
            : 'time runs out: camera closed once, nothing recorded',
        (tester) async {
          _tall(tester);
          final mirror = _ScriptMirror();
          await tester.pumpWidget(
            screen(_lessons.first, open: true, mirror: mirror),
          );
          await tester.pump();
          await tester.tap(_button);
          await tester.pumpAndSettle();
          expect(find.byType(MirrorHoldScreen), findsOneWidget);
          expect(mirror.opens, 1);
          expect(find.text(_live), findsOneWidget);
          expect(find.textContaining('checklist'), findsNothing);
          if (byBack) {
            await tester.tap(find.byKey(const Key('mirror-hold-back')));
            await tester.pumpAndSettle();
            expect(find.byType(MirrorHoldScreen), findsNothing);
          } else {
            await tester.pump(const Duration(seconds: 30));
            await tester.pump();
            expect(mirror.closes, 1);
            await tester.tap(find.byKey(const Key('mirror-hold-back')));
            await tester.pumpAndSettle();
          }
          expect(mirror.closes, 1);
          expect(find.byType(PracticeResultScreen), findsNothing);
          expect(progress.records, 0);
          expect(finished, 0);
          expect(rig.controller!.summary, isNull);
          expect(tester.widget<FilledButton>(_play).onPressed, isNotNull);
          await dispose05f(tester, rig);
        },
      );
    }
  });

  group('3b. every lesson: own live line, back to the practice', () {
    for (final id in _lessons) {
      testWidgets(id, (tester) async {
        _tall(tester);
        final mirror = _ScriptMirror();
        await tester.pumpWidget(screen(id, open: true, mirror: mirror));
        await tester.pump();
        await tester.tap(_button);
        await tester.pumpAndSettle();
        expect(find.text('30 s left'), findsOneWidget);
        expect(find.text(_words(id).$2), findsOneWidget);
        expect(find.textContaining('checklist'), findsNothing);
        expect(rig.channel.attemptId, isNull, reason: 'no microphone');
        await tester.tap(find.byKey(const Key('mirror-hold-back')));
        await tester.pumpAndSettle();
        expect((mirror.opens, mirror.closes), (1, 1));
        expect((progress.records, finished), (0, 0));
        expect(tester.widget<FilledButton>(_play).onPressed, isNotNull);
        await dispose05f(tester, rig);
      });
    }
  });

  group('4. no microphone while the mirror route is open', () {
    testWidgets('no capture start until the route is closed; Play then works', (
      tester,
    ) async {
      _tall(tester);
      final mirror = _ScriptMirror();
      await tester.pumpWidget(
        screen(_lessons.first, open: true, mirror: mirror),
      );
      await tester.pump();
      void noCapture() {
        expect(rig.channel.attemptId, isNull, reason: 'capture never started');
        expect(rig.channel.isRunning, isFalse);
        expect(rig.controller!.phase, PracticePhase.idle);
        expect(rig.permissionCalls, 0);
      }

      noCapture();
      await tester.tap(_button);
      await tester.pumpAndSettle();
      expect(find.byType(MirrorHoldScreen), findsOneWidget);
      noCapture();
      // Review 4: Play is off while the route is open, and a tap on it
      // starts nothing.
      final under = find.byKey(
        const Key('practice-start'),
        skipOffstage: false,
      );
      expect(tester.widget<FilledButton>(under).onPressed, isNull);
      await tester.tap(under, warnIfMissed: false);
      await tester.pump();
      noCapture();
      await tester.pump(const Duration(seconds: 30));
      await tester.pump();
      noCapture(); // the hold ran out, the route is still open
      await tester.tap(find.byKey(const Key('mirror-hold-back')));
      await tester.pumpAndSettle();
      noCapture(); // closed, the learner has not tapped Play

      await tester.ensureVisible(_play);
      await tester.tap(_play);
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(rig.channel.attemptId, isNotNull, reason: 'Play starts capture');
      await dispose05f(tester, rig);
    });
  });

  group('5. the card is absent while a run runs or is paused', () {
    Future<PracticeSessionController> running(WidgetTester tester) async {
      _tall(tester);
      await tester.pumpWidget(screen(_lessons.first, open: true));
      await tester.pump();
      expect(_card, findsOneWidget);
      await tester.ensureVisible(_play);
      await tester.tap(_play);
      await tester.pump();
      await listen05f(tester, rig);
      final c = rig.controller!;
      expect(c.phase, PracticePhase.running);
      expect(_card, findsNothing);
      return c;
    }

    testWidgets('paused in the background: gone', (tester) async {
      final c = await running(tester);
      await c.pauseForBackground();
      await tester.pump();
      expect(c.phase, PracticePhase.paused);
      expect(_card, findsNothing);
      await dispose05f(tester, rig);
    });

    testWidgets('after a really finished run (with a summary): back', (
      tester,
    ) async {
      final c = await running(tester);
      final noise = math.Random(1);
      var ts = rig.local;
      for (var i = 0; i < 400 && c.phase != PracticePhase.finished; i++) {
        // Quiet noise, as the resilience tests: pure silence fails the run.
        final x = Float64List(4800);
        for (var k = 0; k < x.length; k++) {
          x[k] = (noise.nextDouble() * 2 - 1) * .002;
        }
        rig.channel.pushChunk(x, sampleRate: 48000, tNativeUs: ts);
        ts += 100000;
        rig.local = ts;
        await tester.pump();
        if (rig.channel.metronome != null && c.timeline == null) {
          rig.channel.pushMetronomeAnchor(ts + 200000);
          await tester.pump();
        }
        c.tick();
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(c.phase, PracticePhase.finished);
      expect(c.summary, isNotNull, reason: 'a finished run has a summary');
      if (find.byType(PracticeResultScreen).evaluate().isNotEmpty) {
        tester
            .state<NavigatorState>(find.byType(Navigator))
            .pop(const ResultActionRetry());
        await tester.pumpAndSettle();
      }
      expect(c.canEditSettings, isTrue);
      expect(_card, findsOneWidget);
      await dispose05f(tester, rig);
    });
  });

  group('6. other cases without a card', () {
    testWidgets('a measured lesson not in the map: no card', (tester) async {
      _tall(tester);
      await tester.pumpWidget(screen(_notInMap, open: true));
      await tester.pump();
      expect(_card, findsNothing);
      await dispose05f(tester, rig);
    });
    // O2-064: the stage shows the card too (test/o2_064_mirror_same_card_test).
    testWidgets('stageMode: the same card', (tester) async {
      _tall(tester);
      await tester.pumpWidget(screen(_lessons.first, open: true, stage: true));
      await tester.pump();
      expect(_card, findsOneWidget);
      await dispose05f(tester, rig);
    });
  });

  group('7. one route only', () {
    testWidgets('a second tap does not open a second mirror route', (
      tester,
    ) async {
      _tall(tester);
      final mirror = _ScriptMirror();
      await tester.pumpWidget(
        screen(_lessons.first, open: true, mirror: mirror),
      );
      await tester.pump();
      await tester.tap(_button);
      await tester.tap(_button, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.byType(MirrorHoldScreen), findsOneWidget);
      expect(mirror.opens, 1);
      await tester.tap(find.byKey(const Key('mirror-hold-back')));
      await tester.pumpAndSettle();
      expect(find.byType(MirrorHoldScreen), findsNothing);
      expect(_card, findsOneWidget);
      await dispose05f(tester, rig);
    });
  });

  group('8. the reference audio stops before the mirror opens', () {
    testWidgets('a playing reference is released by the button', (
      tester,
    ) async {
      _tall(tester);
      final port = _Port(PracticeAudioLease(port: FakePracticeAudioPort()));
      final listen = ReferenceListenController();
      final mirror = _ScriptMirror();
      await tester.pumpWidget(
        screen(_lessons.first, open: true, mirror: mirror, listen: listen),
      );
      await tester.pump();
      await tester.runAsync(
        () => listen.playClip(
          port,
          () async => (samples: Float32List(44100 * 20), sampleRate: 44100),
        ),
      );
      expect(listen.busy, isTrue);
      await tester.ensureVisible(_button);
      await tester.tap(_button);
      await tester.pumpAndSettle();
      expect(listen.busy, isFalse);
      expect(port.released, 1);
      expect(find.byType(MirrorHoldScreen), findsOneWidget);
      await tester.tap(find.byKey(const Key('mirror-hold-back')));
      await tester.pumpAndSettle();
      await dispose05f(tester, rig);
    });
  });

  group('11. the opening window (slow reference release)', () {
    testWidgets('Play, setup entry and reference bar are off; no capture '
        'under the mirror', (tester) async {
      _tall(tester);
      final port = _SlowPort(PracticeAudioLease(port: FakePracticeAudioPort()));
      final listen = ReferenceListenController();
      final mirror = _ScriptMirror();
      var setups = 0;
      await tester.pumpWidget(
        screen(
          _lessons.first,
          open: true,
          mirror: mirror,
          listen: listen,
          setup: (_, _) async => setups++,
        ),
      );
      await tester.pump();
      await tester.runAsync(
        () => listen.playClip(
          port,
          () async => (samples: Float32List(44100 * 20), sampleRate: 44100),
        ),
      );
      expect(listen.busy, isTrue);
      await tester.ensureVisible(_button);
      await tester.tap(_button);
      await tester.pump();
      await tester.pump();
      // The window: the release has not returned, the mirror is not open.
      expect(find.byType(MirrorHoldScreen), findsNothing);
      expect(port.released, 0);
      expect(tester.widget<FilledButton>(_play).onPressed, isNull);
      final bars = find.byWidgetPredicate(
        (w) =>
            w is OutlinedButton &&
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith('reference-listen-'),
      );
      expect(bars, findsWidgets);
      for (final b in tester.widgetList<OutlinedButton>(bars)) {
        expect(b.onPressed, isNull, reason: 'reference bar is off');
      }
      await tester.tap(_play, warnIfMissed: false);
      await tester.tap(find.text('Calibrate for timing'), warnIfMissed: false);
      await tester.pump();
      expect(setups, 0, reason: 'the setup wizard did not open');
      // The release returns; the mirror opens; capture never started.
      port.gate.complete();
      await tester.pumpAndSettle();
      expect(find.byType(MirrorHoldScreen), findsOneWidget);
      expect(rig.channel.attemptId, isNull);
      expect(rig.controller!.phase, PracticePhase.idle);
      await tester.tap(find.byKey(const Key('mirror-hold-back')));
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(_play).onPressed, isNotNull);
      await dispose05f(tester, rig);
    });
  });

  group('11b. tuner entry and other routes in the opening window', () {
    Future<(_SlowPort, ReferenceListenController)> playing(
      WidgetTester tester,
      _ScriptMirror mirror,
    ) async {
      _tall(tester);
      final port = _SlowPort(PracticeAudioLease(port: FakePracticeAudioPort()));
      final listen = ReferenceListenController();
      await tester.pumpWidget(
        screen(_lessons.first, open: true, mirror: mirror, listen: listen),
      );
      await tester.pump();
      await tester.runAsync(
        () => listen.playClip(
          port,
          () async => (samples: Float32List(44100 * 20), sampleRate: 44100),
        ),
      );
      await tester.ensureVisible(_button);
      await tester.tap(_button);
      await tester.pump();
      await tester.pump();
      return (port, listen);
    }

    final tune = find.byKey(const Key('session-tuning-gate-tune'));

    testWidgets('the tuner entry is off in the window and back after', (
      tester,
    ) async {
      final mirror = _ScriptMirror();
      final (port, _) = await playing(tester, mirror);
      expect(find.byType(MirrorHoldScreen), findsNothing);
      expect(tune, findsOneWidget, reason: 'disabled, not hidden');
      expect(tester.widget<FilledButton>(tune).onPressed, isNull);
      await tester.tap(tune, warnIfMissed: false);
      await tester.pump();
      expect(find.byType(TunerScreen), findsNothing);
      expect(rig.channel.attemptId, isNull);
      port.gate.complete();
      await tester.pumpAndSettle();
      expect(find.byType(MirrorHoldScreen), findsOneWidget);
      await tester.tap(find.byKey(const Key('mirror-hold-back')));
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(tune).onPressed, isNotNull);
      await dispose05f(tester, rig);
    });

    testWidgets('another route on top when the release returns: no mirror, '
        'flag cleared', (tester) async {
      final mirror = _ScriptMirror();
      final (port, _) = await playing(tester, mirror);
      final nav = tester.state<NavigatorState>(find.byType(Navigator));
      unawaited(
        nav.push<void>(
          MaterialPageRoute(
            builder: (_) => const Scaffold(body: Text('other-route')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      port.gate.complete();
      await tester.pumpAndSettle();
      expect(find.byType(MirrorHoldScreen), findsNothing);
      expect(mirror.opens, 0);
      nav.pop();
      await tester.pumpAndSettle();
      expect(find.text('other-route'), findsNothing);
      expect(tester.widget<FilledButton>(_play).onPressed, isNotNull);
      expect(tester.widget<FilledButton>(tune).onPressed, isNotNull);
      await dispose05f(tester, rig);
    });

    testWidgets('a release that throws clears the opening flag', (
      tester,
    ) async {
      _tall(tester);
      final port = _ThrowPort(
        PracticeAudioLease(port: FakePracticeAudioPort()),
      );
      final listen = ReferenceListenController();
      final mirror = _ScriptMirror();
      await tester.pumpWidget(
        screen(_lessons.first, open: true, mirror: mirror, listen: listen),
      );
      await tester.pump();
      await tester.runAsync(
        () => listen.playClip(
          port,
          () async => (samples: Float32List(44100 * 20), sampleRate: 44100),
        ),
      );
      await tester.ensureVisible(_button);
      await tester.tap(_button);
      await tester.pumpAndSettle();
      expect(find.byType(MirrorHoldScreen), findsOneWidget);
      await tester.tap(find.byKey(const Key('mirror-hold-back')));
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(_play).onPressed, isNotNull);
      await dispose05f(tester, rig);
    });
  });

  group('12. rehearsal lines (no checklist words)', () {
    const timeUp = 'Time is up. Go back and start your practice.';
    const denied =
        'Camera access is off. You can turn it on in Settings, or go back '
        'and practise without the mirror.';
    const unavailable =
        'The camera could not start. You can go back and practise without '
        'the mirror.';
    void noChecklist() {
      expect(find.textContaining('checklist'), findsNothing);
      expect(find.textContaining('tick'), findsNothing);
    }

    Future<void> openWith(WidgetTester tester, _ScriptMirror mirror) async {
      _tall(tester);
      await tester.pumpWidget(
        screen(_lessons.first, open: true, mirror: mirror),
      );
      await tester.pump();
      await tester.tap(_button);
      await tester.pumpAndSettle();
    }

    Future<void> close(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('mirror-hold-back')));
      await tester.pumpAndSettle();
      await dispose05f(tester, rig);
    }

    testWidgets('time is up', (tester) async {
      await openWith(tester, _ScriptMirror());
      await tester.pump(const Duration(seconds: 30));
      await tester.pump();
      expect(find.text(timeUp), findsOneWidget);
      noChecklist();
      await close(tester);
    });
    testWidgets('camera denied', (tester) async {
      await openWith(
        tester,
        _ScriptMirror(result: const PermissionDeniedRetriable()),
      );
      expect(find.text(denied), findsOneWidget);
      noChecklist();
      await close(tester);
    });
    testWidgets('camera unavailable', (tester) async {
      await openWith(
        tester,
        _ScriptMirror(result: const CameraUnavailable('camera-busy')),
      );
      expect(find.text(unavailable), findsOneWidget);
      noChecklist();
      await close(tester);
    });
    test('the three lines exist in all 14 catalogs', () {
      for (final line in [timeUp, denied, unavailable]) {
        final e = appMessageIds.entries.firstWhere((e) => e.key.$1 == line);
        for (final tag in const [
          'ar', 'de', 'en', 'es-419', 'fr', 'hi', 'id', //
          'it', 'ja', 'ko', 'pl', 'pt-BR', 'tr', 'zh-Hans',
        ]) {
          final m =
              (jsonDecode(File('assets/l10n/$tag.json').readAsStringSync())
                      as Map<String, dynamic>)['messages']
                  as Map<String, dynamic>;
          expect(m[e.value], isNotEmpty, reason: '$tag $line');
        }
      }
    });
  });

  test('which mapped lessons reach the practice screen', () async {
    final gtr = await V1CourseCatalog.load();
    // The card lives on the practice screen, which only measured lessons open.
    // m06-01 is a self-check lesson, so its card is not reachable yet.
    expect(
      {for (final id in _lessons) id: gtr.lesson(id)!.availability},
      {
        'gtr-s1-m03-07': V1LessonAvailability.measured,
        'gtr-s2-m06-01': V1LessonAvailability.selfCheck,
        'gtr-s2-m06-02': V1LessonAvailability.measured,
        _fretting: V1LessonAvailability.measured,
        _plucking: V1LessonAvailability.measured,
      },
    );
  });

  group('10. catalogs', () {
    // O2-076: the camera mirror is offered there, so the lesson no longer says
    // that the camera is not used.
    test('m08-05 does not deny the camera, in 14 languages', () {
      final line = _lesson(_fretting).explanation[2].en;
      expect(
        line,
        'Use a mirror to see the fretting hand from the side. You check '
        'yourself.',
      );
      final id = appMessageIds.entries.firstWhere((e) => e.key.$1 == line);
      for (final tag in supportedLanguageTags) {
        final messages = l10nMessages(tag);
        expect(messages[id.value], isNotEmpty, reason: tag);
        expect(messages.containsKey('421a0f88deb25147'), isFalse, reason: tag);
      }
    });

    for (final lesson in [_strumming.first, _fretting, _plucking]) {
      test('$lesson: both sentences in all 14 catalogs, {v0} intact', () {
        final slot = _words(lesson).$1.replaceFirst('30', '{v0}');
        final intro = appMessageIds.entries.firstWhere((e) => e.key.$1 == slot);
        final live = appMessageIds.entries.firstWhere(
          (e) => e.key.$1 == _words(lesson).$2,
        );
        for (final tag in const [
          'ar', 'de', 'en', 'es-419', 'fr', 'hi', 'id', //
          'it', 'ja', 'ko', 'pl', 'pt-BR', 'tr', 'zh-Hans',
        ]) {
          final messages =
              (jsonDecode(File('assets/l10n/$tag.json').readAsStringSync())
                      as Map<String, dynamic>)['messages']
                  as Map<String, dynamic>;
          expect(messages[intro.value], contains('{v0}'), reason: tag);
          expect(messages[live.value], isNotEmpty, reason: tag);
        }
        expect(CameraLessonCopy.all, contains(intro.key));
      });
    }
  });
}
