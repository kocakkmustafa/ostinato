// K8 camera posture lessons (founder 2026-11-01; scope approved 2026-11-04:
// opens in 1.0.3, the sitting lesson gets a trunk-tilt hint, no score,
// only a seven-field summary of counts is saved, never a frame). The camera itself is not exercised here: every widget
// test runs the live chain with a scripted pose source, so the claim is
// "the hint path ran with a fake source", never "the camera works".
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motion_account/motion_account.dart'
    show motionCameraCoachingAvailable;
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/drill/drill_generator.dart';
import 'package:ostinato/app/drill/drill_hand.dart';
import 'package:ostinato/app/drill/drill_screen.dart';
import 'package:ostinato/app/practice/camera/camera_hold_screen.dart';
import 'package:ostinato/app/practice/camera/camera_lesson.dart';
import 'package:ostinato/app/practice/camera/camera_lesson_copy.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_lesson_reader_screen.dart';
import 'package:ostinato/app/practice/loop/v1_practice_list_screen.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';
import 'package:ostinato/app/screens/review_screen.dart';
import 'package:ostinato/app/session_store.dart';
import 'package:ostinato/app/tuner/tuner_copy.dart';
import 'package:ostinato_posture/ostinato_posture.dart';
import 'package:permission_handler/permission_handler.dart';

import 'support/practice_host.dart';
import 'support/pump_until.dart';

final class _MemoryChecks implements V1LessonChecks {
  final saved = <V1LessonCheck>[];

  @override
  Future<Map<String, V1LessonCheck>> load() async => {
    for (final c in saved) c.lessonId: c,
  };

  @override
  Future<V1LessonCheck> record(
    String lessonId,
    V1CheckEvidence evidence, {
    DateTime? at,
  }) async {
    final c = V1LessonCheck(
      lessonId: lessonId,
      evidence: evidence,
      at: at ?? DateTime.utc(2026, 11, 4),
    );
    saved.add(c);
    return c;
  }
}

final class _NoProgress implements V1PracticeProgress {
  @override
  Future<Map<String, V1PracticeRecord>> load() async => const {};
  @override
  Future<V1PracticeRecord> recordRun(
    String lessonId,
    PracticeRunSummary summary, {
    DateTime? at,
  }) => throw UnimplementedError();
}

/// A pose source the test drives frame by frame (no timer, synchronous
/// delivery so each pump shows the frame just pushed), counting starts and
/// stops.
final class _ScriptSource implements PoseSource {
  final _frames = StreamController<PoseFrame>.broadcast(sync: true);
  final _status = StreamController<SurfaceState>.broadcast(sync: true);
  int starts = 0;
  int stops = 0;
  int _tUs = 0;

  @override
  Stream<PoseFrame> get frames => _frames.stream;
  @override
  Stream<SurfaceState> get status => _status.stream;
  @override
  Future<void> start() async => starts++;
  @override
  Future<void> stop() async => stops++;

  /// One frame 100 ms after the previous; `null` = nobody visible.
  void push(double? tiltDeg, {double visibility = 0.95, double hipX = 0.9}) {
    _tUs += 100000;
    _frames.add(
      PoseFrame(
        tUs: _tUs,
        trunkTiltDeg: tiltDeg,
        torso: TorsoView(
          minVisibility: visibility,
          hipX: hipX,
          hipY: 0.7,
          length: 0.4,
        ),
      ),
    );
  }

  /// The same frame for [seconds], 10 a second.
  void hold(double? tiltDeg, double seconds) {
    for (var i = 0; i < (seconds * 10).round(); i++) {
      push(tiltDeg);
    }
  }

  void emit(SurfaceState s) => _status.add(s);

  /// [seconds] pass, with a picture in each of them.
  Future<void> run(WidgetTester tester, int seconds) async {
    for (var i = 0; i < seconds; i++) {
      push(3);
      await tester.pump(const Duration(seconds: 1));
    }
  }
}

void _tall(WidgetTester tester) {
  tester.view.physicalSize = const Size(900, 4000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void _life(WidgetTester tester, AppLifecycleState state) =>
    tester.binding.handleAppLifecycleStateChanged(state);

void _toBackground(WidgetTester tester) {
  for (final s in const [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(s);
  }
}

void _toForeground(WidgetTester tester) {
  for (final s in const [
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(s);
  }
}

final class _UnreadableSessions extends SessionStore {
  final saved = <PersistedSession>[];
  @override
  Future<PersistedSession?> lastSession() async => throw StateError('disk');
  @override
  Future<void> save(PersistedSession session) async => saved.add(session);
}

/// Every call on the camera and permission channels; a closed flag means
/// none at all, not "none that succeeded".
List<String> _watchCameraChannels() {
  final calls = <String>[];
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  for (final name in const [
    'motion_camera/control',
    'flutter.baseflow.com/permissions/methods',
    // The `camera` package's default platform (the hand lesson's mirror).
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

/// Camera lessons in the guitar course: the sitting lesson has the hint;
/// the hand lesson has no teacher data, so it gets the mirror (no hint;
/// test/k8_mirror_test.dart).
const _sitting = 'gtr-s1-m01-02';
const _hand = 'gtr-s1-m01-03';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late V1CourseCatalog gtr;
  late PostureContract guitar;
  setUpAll(() async {
    gtr = await V1CourseCatalog.load();
    guitar = PostureContract.fromJson(
      File('assets/config/posture-contract.json').readAsStringSync(),
      'guitar',
    );
  });

  Widget hold(PoseSource source, {int seconds = 60, Directory? dir}) =>
      practiceHost(
        CameraHoldScreen(
          title: 'A comfortable sitting position',
          holdSeconds: seconds,
          lessonId: 'gtr-s1-m01-02',
          source: () => source,
          contract: Future.value(guitar),
          // A hold that runs out saves its summary (OST-074): never into the
          // real store from a test.
          sessionStore: dir == null
              ? null
              : (account) => SessionStore(
                  directoryProvider: () async => dir,
                  accountUserId: account,
                ),
        ),
      );

  group('the camera lessons', () {
    test('the live practice gate of Core stays closed', () {
      expect(motionCameraCoachingAvailable, isFalse, reason: 'Core pin');
    });

    test('exactly two camera lessons, both with a checklist', () {
      final camera = [
        for (final l in gtr.lessons)
          if (l.availability == V1LessonAvailability.camera) l.id,
      ];
      expect(camera, [_sitting, _hand]);
      for (final id in camera) {
        final l = gtr.lesson(id)!;
        expect(l.reason, V1PendingReason.camera, reason: id);
        expect(l.lesson.practice.engineSteps, ['A7'], reason: id);
        expect(l.lesson.selfCheck, isNotEmpty, reason: id);
      }
    });

    testWidgets('the channel watch sees a permission request', (tester) async {
      // Proves the guard below can fail: an empty list is not a blind spot.
      final calls = _watchCameraChannels();
      try {
        await Permission.camera.request();
      } on TypeError {
        // The watch answers null; the plugin wants a map. The call landed.
      }
      expect(calls, isNotEmpty);
    });

    for (final id in const [_sitting, _hand]) {
      testWidgets(
        'reader $id: the checklist stands alone, camera never asked',
        (tester) async {
          _tall(tester);
          final calls = _watchCameraChannels();
          final checks = _MemoryChecks();
          final l = gtr.lesson(id)!;
          await tester.pumpWidget(
            practiceHost(V1LessonReaderScreen(lesson: l, checks: checks)),
          );
          await tester.pumpAndSettle();

          final part = id == _sitting ? 'v1-reader-camera' : 'v1-reader-mirror';
          expect(find.byKey(Key(part)), findsOneWidget);
          for (final item in l.lesson.selfCheck) {
            expect(find.text(item.en), findsOneWidget);
          }

          for (var i = 0; i < l.lesson.selfCheck.length; i++) {
            await tester.tap(find.byKey(Key('v1-reader-check-$i')));
          }
          await tester.pump();
          if (id == _hand) {
            // Its finger questions come first; the test of that part ends it.
            expect(find.text(CameraLessonCopy.drillFirst.$1), findsOneWidget);
            expect(calls, isEmpty, reason: 'no camera or permission call');
            return;
          }
          await tester.tap(find.byKey(const Key('v1-reader-mark-done')));
          await tester.pumpAndSettle();

          expect(checks.saved.single.lessonId, id);
          expect(checks.saved.single.evidence, V1CheckEvidence.selfReport);
          expect(calls, isEmpty, reason: 'no camera or permission call');
        },
      );
    }
  });

  group('flag open (1.0.3)', () {
    test('the camera table: sitting hint 60 s, hand mirror 30 s', () {
      expect(v1CameraLessons.keys, [_sitting, _hand]);
      expect(v1CameraLessons[_sitting]!.part, CameraPart.trunkHint);
      expect(v1CameraLessons[_sitting]!.holdSeconds, 60);
      expect(
        gtr.lesson(_sitting)!.lesson.practice.task.en,
        contains('60 seconds'),
      );
      expect(v1CameraLessons[_hand]!.part, CameraPart.mirror);
      expect(v1CameraLessons[_hand]!.holdSeconds, 30);
      expect(
        gtr.lesson(_hand)!.lesson.practice.task.en,
        contains('30 seconds'),
      );
    });

    // Until O2-077 this pinned the observation about the recorded teachers; the
    // hint now compares with the learner's own position, so it has no number.
    test('the hint is the one sentence, without a number or a verdict', () {
      expect(CameraLessonCopy.hintSitUp, (
        'Try to sit up a little.',
        'Biraz doğrulmayı dene.',
      ));
      for (final c in CameraLessonCopy.all) {
        expect(c.$1, isNot(contains('teachers we recorded')));
      }
    });

    testWidgets('course list: chips say camera hint and camera mirror', (
      tester,
    ) async {
      _tall(tester);
      await tester.pumpWidget(
        practiceHost(
          V1PracticeListScreen(
            catalog: Future.value(gtr),
            progressFactory: (_) => _NoProgress(),
            checksFactory: (_) => _MemoryChecks(),
            setupStore: MemorySetupProfileStore(),
            paidFeaturesAvailable: false,
          ),
        ),
      );
      await tester.pumpAndSettle();
      String chip(String id) =>
          tester.widget<Text>(find.byKey(Key('v1-course-chip-$id'))).data!;
      expect(chip(_sitting), CameraLessonCopy.chipHint.$1);
      expect(chip(_hand), CameraLessonCopy.mirrorChip.$1);
    });

    testWidgets('reader: entry on the sitting lesson; no permission yet', (
      tester,
    ) async {
      _tall(tester);
      final calls = _watchCameraChannels();
      final source = _ScriptSource();
      await tester.pumpWidget(
        practiceHost(
          V1LessonReaderScreen(
            lesson: gtr.lesson(_sitting)!,
            checks: _MemoryChecks(),
            cameraSource: () => source,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(CameraLessonCopy.bannerHint.$1), findsOneWidget);
      expect(find.text(CameraLessonCopy.intro.$1), findsOneWidget);
      expect(find.byKey(const Key('v1-reader-camera')), findsOneWidget);
      expect(source.starts, 0);
      expect(calls, isEmpty, reason: 'permission waits for the tap');

      await tester.tap(find.byKey(const Key('v1-reader-camera')));
      await tester.pumpAndSettle();
      expect(find.byType(CameraHoldScreen), findsOneWidget);
      expect(source.starts, 1);
    });

    testWidgets('reader: the hand lesson has the mirror, not the hint', (
      tester,
    ) async {
      _tall(tester);
      await tester.pumpWidget(
        practiceHost(
          V1LessonReaderScreen(
            lesson: gtr.lesson(_hand)!,
            checks: _MemoryChecks(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('v1-reader-camera')), findsNothing);
      expect(find.byKey(const Key('v1-reader-mirror')), findsOneWidget);
      expect(find.text(CameraLessonCopy.mirrorBanner.$1), findsOneWidget);
      expect(find.text(CameraLessonCopy.mirrorIntro.$1), findsOneWidget);
    });

    final hint = find.byKey(const Key('camera-hold-hint'));

    testWidgets('first the own position is taken, then it is quiet', (
      tester,
    ) async {
      final source = _ScriptSource();
      await tester.pumpWidget(hold(source));
      await tester.pumpAndSettle();
      expect(find.text(CameraLessonCopy.starting.$1), findsOneWidget);
      source.push(3);
      await tester.pump();
      expect(find.text(CameraLessonCopy.takingReference.$1), findsOneWidget);
      source.hold(3, 3);
      await tester.pump();
      expect(find.text(CameraLessonCopy.watching.$1), findsOneWidget);
      for (final deg in [2.0, 3.5, 5.0, 9.0, 12.0]) {
        source.hold(deg, 3);
        await tester.pump();
      }
      expect(find.text(CameraLessonCopy.watching.$1), findsOneWidget);
      expect(hint, findsNothing);
    });

    testWidgets('a 2 s lean gives one hint; it is not repeated', (
      tester,
    ) async {
      final source = _ScriptSource();
      await tester.pumpWidget(hold(source));
      await tester.pumpAndSettle();
      source
        ..hold(3, 3.1)
        ..hold(20, 2);
      await tester.pump();
      expect(hint, findsNothing);
      source.hold(20, 2.1);
      await tester.pump();
      expect(hint, findsOneWidget);
      expect(find.text(CameraLessonCopy.hintSitUp.$1), findsOneWidget);
      expect(find.byKey(const Key('camera-hold-status')), findsNothing);
      expect(find.textContaining('%'), findsNothing, reason: 'no score');
      expect(find.textContaining('°'), findsNothing, reason: 'no number');

      // Out of view: the hint goes at once and does not come back.
      source.push(null);
      await tester.pump();
      expect(hint, findsNothing);
      expect(find.text(CameraLessonCopy.notVisible.$1), findsOneWidget);
      source.hold(20, 10);
      await tester.pump();
      expect(hint, findsNothing);
      expect(find.text(CameraLessonCopy.quietAfterHint.$1), findsOneWidget);
      expect(find.text(CameraLessonCopy.watching.$1), findsNothing);
      // Back upright, then a new lean: that is a new hint.
      source
        ..push(3)
        ..hold(20, 2.1);
      await tester.pump();
      expect(hint, findsOneWidget);
    });

    testWidgets('a torso that is not clear: no hint, says what to do', (
      tester,
    ) async {
      final source = _ScriptSource();
      await tester.pumpWidget(hold(source));
      await tester.pumpAndSettle();
      source.hold(3, 3.1);
      for (var i = 0; i < 50; i++) {
        source.push(25, visibility: 0.79);
      }
      await tester.pump();
      expect(hint, findsNothing);
      expect(find.text(CameraLessonCopy.notVisible.$1), findsOneWidget);
    });

    testWidgets('the phone moved: no hint, the position is taken anew', (
      tester,
    ) async {
      final source = _ScriptSource();
      await tester.pumpWidget(hold(source));
      await tester.pumpAndSettle();
      source.hold(3, 3.1);
      for (var i = 0; i < 10; i++) {
        source.push(25, hipX: 1.1);
      }
      await tester.pump();
      expect(hint, findsNothing);
      expect(find.text(CameraLessonCopy.takingReference.$1), findsOneWidget);
    });

    testWidgets('no frames for a second: the hint goes', (tester) async {
      final source = _ScriptSource();
      await tester.pumpWidget(hold(source));
      await tester.pumpAndSettle();
      source
        ..hold(3, 3.1)
        ..hold(20, 2.1);
      await tester.pump(const Duration(seconds: 1));
      expect(hint, findsOneWidget, reason: 'frames came in this second');
      await tester.pump(const Duration(seconds: 1));
      expect(hint, findsNothing);
      expect(find.text(CameraLessonCopy.quietAfterHint.$1), findsOneWidget);
    });

    testWidgets('a camera interruption clears the hint', (tester) async {
      final source = _ScriptSource();
      await tester.pumpWidget(hold(source));
      await tester.pumpAndSettle();
      source
        ..hold(3, 3.1)
        ..hold(20, 2.1);
      await tester.pump();
      expect(hint, findsOneWidget);
      source.emit(const CameraUnavailable('interrupted'));
      await tester.pump();
      expect(hint, findsNothing);
      expect(find.text(CameraLessonCopy.unavailable.$1), findsOneWidget);
    });

    testWidgets('nobody visible: says so, no hint, no verdict', (tester) async {
      final source = _ScriptSource();
      await tester.pumpWidget(hold(source));
      await tester.pumpAndSettle();
      for (var i = 0; i < 5; i++) {
        source.push(null);
      }
      await tester.pump();
      expect(find.text(CameraLessonCopy.notVisible.$1), findsOneWidget);
      expect(find.byKey(const Key('camera-hold-hint')), findsNothing);
      expect(find.text(CameraLessonCopy.watching.$1), findsNothing);
    });

    testWidgets('permission denied: says so and offers Settings', (
      tester,
    ) async {
      final source = _ScriptSource();
      await tester.pumpWidget(hold(source));
      await tester.pumpAndSettle();
      source.emit(const PermissionDeniedPermanent());
      await tester.pump();
      expect(find.text(CameraLessonCopy.denied.$1), findsOneWidget);
      expect(find.text(TunerCopy.openSettings.$1), findsOneWidget);
      expect(find.byKey(const Key('camera-hold-hint')), findsNothing);
    });

    testWidgets('the hold ends after its seconds, stops the camera once', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(900, 4000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final dir = Directory.systemTemp.createTempSync('k8-hold-');
      addTearDown(() => dir.deleteSync(recursive: true));
      final source = _ScriptSource();
      await tester.pumpWidget(hold(source, seconds: 3, dir: dir));
      await tester.pumpAndSettle();
      // The own position, and a lean one frame short of the hint.
      source
        ..hold(4, 3.1)
        ..hold(25, 2);
      await tester.pump();
      expect(find.text('3 s left'), findsOneWidget);
      expect(hint, findsNothing);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('2 s left'), findsOneWidget);
      await source.run(tester, 2);
      expect(find.text(CameraLessonCopy.timeUp.$1), findsOneWidget);
      expect(source.stops, 1);
      // Frames after the end change nothing.
      for (var i = 0; i < 4; i++) {
        source.push(25);
      }
      await tester.pump();
      expect(find.byKey(const Key('camera-hold-hint')), findsNothing);
      // OST-074: the hold no longer waits for "back"; the review replaces it
      // and exactly one summary line lands in the injected store.
      final summaries = File('${dir.path}/camera_summaries/local.jsonl');
      await pumpUntilTrue(
        tester,
        () =>
            summaries.existsSync() &&
            summaries.readAsStringSync().trimRight().endsWith('}'),
        'the summary line is written',
      );
      await pumpUntilTrue(
        tester,
        () => find.byType(ReviewScreenRoute).evaluate().isNotEmpty,
        'the review opens',
      );
      // No limit for the write: time in which a second line would be seen.
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(find.byType(ReviewScreenRoute), findsOneWidget);
      expect(find.byType(CameraHoldScreen), findsNothing);
      expect(source.stops, 1);
      final lines = summaries.readAsLinesSync().where(
        (l) => l.trim().isNotEmpty,
      );
      expect(lines, hasLength(1));
      expect(lines.single, contains('"sampleCount":53'));
      // The review speaks of the own position, not of the teachers' band.
      expect(find.text(CameraLessonCopy.reviewOwn.$1), findsOneWidget);
      expect(find.byKey(const Key('review-verdict')), findsNothing);
      expect(find.textContaining('band'), findsNothing);
    });

    testWidgets('a first refusal: says so, not asked again on return', (
      tester,
    ) async {
      final source = _ScriptSource();
      await tester.pumpWidget(hold(source));
      await tester.pumpAndSettle();
      source.emit(const PermissionDeniedRetriable());
      await tester.pump();
      expect(find.text(CameraLessonCopy.denied.$1), findsOneWidget);
      expect(find.byKey(const Key('camera-hold-settings')), findsNothing);
      _toBackground(tester);
      _toForeground(tester);
      await tester.pumpAndSettle();
      expect(find.text(CameraLessonCopy.denied.$1), findsOneWidget);
      expect(source.starts, 1);
    });

    testWidgets('in the background the camera is let go and time stands still; '
        'back in the app it opens again', (tester) async {
      final made = <_ScriptSource>[];
      await tester.pumpWidget(
        practiceHost(
          CameraHoldScreen(
            title: 'Sitting',
            holdSeconds: 60,
            lessonId: _sitting,
            source: () {
              made.add(_ScriptSource());
              return made.last;
            },
            contract: Future.value(guitar),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await made.single.run(tester, 10);
      expect(find.text('50 s left'), findsOneWidget);

      _toBackground(tester);
      await tester.pump(const Duration(seconds: 90));
      expect(made.single.stops, 1);
      expect(find.byType(CameraHoldScreen), findsOneWidget);

      _toForeground(tester);
      await tester.pumpAndSettle();
      expect(made, hasLength(2), reason: 'a new camera');
      expect(made.last.starts, 1);
      expect(find.text('50 s left'), findsOneWidget);
      expect(find.text(CameraLessonCopy.starting.$1), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      expect(
        find.text('50 s left'),
        findsOneWidget,
        reason: 'no picture yet, so no time either',
      );
      made.first.push(3); // a late frame of the closed camera
      await tester.pump();
      expect(find.text(CameraLessonCopy.starting.$1), findsOneWidget);
      made.last.push(3);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('49 s left'), findsOneWidget);
      expect(made.first.stops, 1);
      expect(made.last.stops, 0);
    });

    testWidgets(
      'no picture, no time: Control Center or a failed camera does not '
      'end the lesson',
      (tester) async {
        final source = _ScriptSource();
        await tester.pumpWidget(hold(source, seconds: 5));
        await tester.pumpAndSettle();
        await source.run(tester, 2);
        expect(find.text('3 s left'), findsOneWidget);

        // Inactive only: the camera stays, but no picture comes.
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        await tester.pump(const Duration(seconds: 30));
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        expect(find.text('3 s left'), findsOneWidget);
        expect(source.starts, 1);
        expect(source.stops, 0);

        source.emit(const CameraUnavailable('stream'));
        await tester.pump(const Duration(seconds: 30));
        expect(find.text('3 s left'), findsOneWidget);
        expect(find.text(CameraLessonCopy.unavailable.$1), findsOneWidget);
        expect(find.byType(ReviewScreenRoute), findsNothing);

        await source.run(tester, 1); // pictures again: it goes on
        expect(find.text('2 s left'), findsOneWidget);
      },
    );

    testWidgets('O2-078: not in front, the time stops at once, also right '
        'after a reading', (tester) async {
      final source = _ScriptSource();
      await tester.pumpWidget(hold(source, seconds: 5));
      await tester.pumpAndSettle();
      await source.run(tester, 2);
      source.push(3);
      _life(tester, AppLifecycleState.inactive);
      addTearDown(() => _life(tester, AppLifecycleState.resumed));
      await tester.pump(const Duration(seconds: 30));
      expect(find.text('3 s left'), findsOneWidget);
      _life(tester, AppLifecycleState.resumed);
      await source.run(tester, 1);
      expect(find.text('2 s left'), findsOneWidget);
      expect((source.starts, source.stops), (1, 0));
    });

    testWidgets('going back as the time ends does not open a summary', (
      tester,
    ) async {
      final source = _ScriptSource();
      await tester.pumpWidget(practiceHost(const Text('lesson page')));
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      unawaited(
        navigator.push<void>(
          MaterialPageRoute(
            builder: (_) => CameraHoldScreen(
              title: 'Sitting',
              holdSeconds: 2,
              lessonId: _sitting,
              source: () => source,
              contract: Future.value(guitar),
              sessionStore: (_) => throw StateError('nothing may be saved'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await source.run(tester, 1);
      source.push(3);
      await tester.pump(const Duration(milliseconds: 950));
      await tester.tap(find.byKey(const Key('camera-hold-back')));
      await tester.pump(); // the page starts to slide away
      expect(find.byType(CameraHoldScreen), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 100)); // time is up
      await tester.pumpAndSettle();
      expect(find.byType(CameraHoldScreen), findsNothing);
      expect(find.byType(ReviewScreenRoute), findsNothing);
      expect(find.text('lesson page'), findsOneWidget);
      expect(source.stops, 1);
    });

    testWidgets('an unreadable earlier summary does not stop the new one', (
      tester,
    ) async {
      final store = _UnreadableSessions();
      final source = _ScriptSource();
      await tester.pumpWidget(
        practiceHost(
          CameraHoldScreen(
            title: 'Sitting',
            holdSeconds: 1,
            lessonId: _sitting,
            source: () => source,
            contract: Future.value(guitar),
            sessionStore: (_) => store,
          ),
        ),
      );
      await tester.pumpAndSettle();
      source.push(3);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(store.saved.single.lessonId, _sitting);
      expect(find.byType(ReviewScreenRoute), findsOneWidget);
      expect(
        find.byKey(const Key('review-last-session-error')),
        findsOneWidget,
      );
    });

    testWidgets('leaving mid-hold stops the camera', (tester) async {
      final source = _ScriptSource();
      await tester.pumpWidget(
        practiceHost(
          Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => CameraHoldScreen(
                    title: 'Sitting',
                    holdSeconds: 60,
                    lessonId: 'gtr-s1-m01-02',
                    source: () => source,
                    contract: Future.value(guitar),
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      source.push(3);
      await tester.pump();
      await tester.tap(find.byKey(const Key('camera-hold-back')));
      await tester.pumpAndSettle();
      expect(find.byType(CameraHoldScreen), findsNothing);
      expect(source.stops, 1);
    });
  });

  group('hand lesson: finger-number questions', () {
    V1Drill handDrill() => gtr.lesson(_hand)!.lesson.practice.anyDrill!;

    test('the set runs with the hand diagram only', () {
      final d = handDrill();
      expect(d.params['set'], 'fretting_finger_numbers');
      expect(supportsDrill(d), isTrue);
      // The camera lesson's availability keeps it out of drillReady.
      expect(gtr.lesson(_hand)!.drillReady, isFalse);
      V1Drill drillWith(Map<String, Object?> params) => V1Drill.fromJson({
        'type': 'diagram_match',
        'count': 6,
        'params': params,
      });
      expect(
        supportsDrill(drillWith({'set': 'fretting_finger_numbers'})),
        isFalse,
        reason: 'needs the hand diagram',
      );
      expect(
        supportsDrill(
          drillWith({'set': 'piano_finger_numbers', 'diagram': 'hand'}),
        ),
        isFalse,
        reason: 'piano numbers (thumb = 1) name their fingers and hands',
      );
    });

    test('six questions, the marked finger is the answer, no repeats', () {
      for (final seed in [1, 2, 3, 4, 5]) {
        final qs = generateDrill(handDrill(), seed: seed);
        expect(qs, hasLength(6));
        for (var i = 0; i < qs.length; i++) {
          final q = qs[i];
          expect(q.kind, DrillPromptKind.fingerNumber);
          expect(q.options, ['1', '2', '3', '4']);
          expect(q.expected, '${q.finger}');
          if (i > 0) expect(q.expected, isNot(qs[i - 1].expected));
        }
      }
    });

    testWidgets('flag open: questions, then the checklist completes it', (
      tester,
    ) async {
      _tall(tester);
      final calls = _watchCameraChannels();
      final checks = _MemoryChecks();
      final l = gtr.lesson(_hand)!;
      await tester.pumpWidget(
        practiceHost(V1LessonReaderScreen(lesson: l, checks: checks)),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('v1-reader-camera')), findsNothing);
      for (var i = 0; i < l.lesson.selfCheck.length; i++) {
        await tester.tap(find.byKey(Key('v1-reader-check-$i')));
      }
      await tester.pump();
      FilledButton mark() => tester.widget<FilledButton>(
        find.byKey(const Key('v1-reader-mark-done')),
      );
      expect(mark().onPressed, isNull, reason: 'questions not passed yet');
      expect(find.text(CameraLessonCopy.drillFirst.$1), findsOneWidget);

      await tester.tap(find.byKey(const Key('v1-reader-drill')));
      await tester.pumpAndSettle();
      final session = tester
          .state<DrillScreenState>(find.byType(DrillScreen))
          .session;
      while (!session.finished) {
        final painter =
            tester
                    .widget<CustomPaint>(find.byKey(const Key('drill-hand')))
                    .painter!
                as DrillHandPainter;
        expect('${painter.marked}', session.current.expected);
        final key = Key('drill-option-${session.current.answer}');
        await tester.ensureVisible(find.byKey(key));
        await tester.tap(find.byKey(key));
        await tester.pump();
        await tester.ensureVisible(find.byKey(const Key('drill-next')));
        await tester.tap(find.byKey(const Key('drill-next')));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.byKey(const Key('drill-back')));
      await tester.pumpAndSettle();

      // Passing the questions alone saves nothing.
      expect(checks.saved, isEmpty);
      expect(find.text(CameraLessonCopy.drillFirst.$1), findsNothing);
      await tester.tap(find.byKey(const Key('v1-reader-mark-done')));
      await tester.pumpAndSettle();
      expect(checks.saved.single.evidence, V1CheckEvidence.selfReport);
      expect(calls, isEmpty, reason: 'no camera or permission call');
    });
  });
}
