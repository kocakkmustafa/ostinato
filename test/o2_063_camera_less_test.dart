// O2-063 (OST-019): a device without a camera, or with the camera permission
// refused, keeps every camera lesson usable. The mirror and the sitting hint
// explain what is missing and the lesson goes on with its checklist; on a
// device with no camera the mirror does not even ask for the permission.
//
// Nothing here runs a real camera: a scripted CameraPlatform (no lenses, or
// one) and a scripted PoseSource stand in for the device. The claim is "the
// camera-less and refused paths run as written", not "the camera works on a
// phone". The microphone side (no capture while the mirror route is open) is
// pinned in test/ost_074_mirror_rehearsal_test.dart, group 4.
import 'dart:async';

import 'package:camera_platform_interface/camera_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/camera_session.dart';
import 'package:ostinato/app/drill/drill_screen.dart';
import 'package:ostinato/app/practice/camera/camera_hold_screen.dart';
import 'package:ostinato/app/practice/camera/camera_lesson_copy.dart';
import 'package:ostinato/app/practice/camera/mirror_camera.dart';
import 'package:ostinato/app/practice/camera/mirror_hold_screen.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_lesson_reader_screen.dart';
import 'package:ostinato_posture/ostinato_posture.dart';
import 'package:permission_handler/permission_handler.dart';

import 'support/practice_host.dart';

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
      at: at ?? DateTime.utc(2026, 12, 21),
    );
    saved.add(c);
    return c;
  }
}

/// A camera platform with the lenses the test gives it; it logs creates.
final class _LensPlatform extends CameraPlatform {
  _LensPlatform(this.lenses);

  final List<CameraDescription> lenses;
  final log = <String>[];
  final _initialized = StreamController<CameraInitializedEvent>.broadcast();
  final _errors = StreamController<CameraErrorEvent>.broadcast();

  @override
  Future<List<CameraDescription>> availableCameras() async {
    log.add('list');
    return lenses;
  }

  @override
  Future<int> createCameraWithSettings(
    CameraDescription cameraDescription,
    MediaSettings mediaSettings,
  ) async {
    log.add(
      'create ${cameraDescription.name} audio=${mediaSettings.enableAudio}',
    );
    return 3;
  }

  @override
  Stream<CameraInitializedEvent> onCameraInitialized(int cameraId) =>
      _initialized.stream;

  @override
  Stream<CameraErrorEvent> onCameraError(int cameraId) => _errors.stream;

  @override
  Stream<DeviceOrientationChangedEvent> onDeviceOrientationChanged() =>
      const Stream<DeviceOrientationChangedEvent>.empty();

  @override
  Future<void> initializeCamera(
    int cameraId, {
    ImageFormatGroup imageFormatGroup = ImageFormatGroup.unknown,
  }) async {
    scheduleMicrotask(
      () => _initialized.add(
        const CameraInitializedEvent(
          3,
          640,
          480,
          ExposureMode.auto,
          true,
          FocusMode.auto,
          true,
        ),
      ),
    );
  }

  @override
  Widget buildPreview(int cameraId) => const SizedBox();

  @override
  Future<void> dispose(int cameraId) async => log.add('dispose');
}

/// One scripted mirror per opening.
final class _ScriptMirror implements MirrorCamera {
  _ScriptMirror(this.log, this.result);

  final List<String> log;
  final SurfaceState? result;

  @override
  Future<SurfaceState?> open() async {
    log.add('open');
    return result;
  }

  @override
  Widget preview() => const SizedBox(key: Key('script-preview'), height: 40);

  @override
  Future<void> close() async => log.add('close');
}

/// A pose source that only reports a camera state and never a frame.
final class _StateSource implements PoseSource {
  _StateSource(this.state);

  final SurfaceState state;
  final _status = StreamController<SurfaceState>.broadcast(sync: true);
  int starts = 0;
  int stops = 0;

  @override
  Stream<PoseFrame> get frames => const Stream<PoseFrame>.empty();
  @override
  Stream<SurfaceState> get status => _status.stream;
  @override
  Future<void> start() async {
    starts++;
    scheduleMicrotask(() => _status.add(state));
  }

  @override
  Future<void> stop() async => stops++;
}

const _sitting = 'gtr-s1-m01-02';
const _hand = 'gtr-s1-m01-03';

const _back = CameraDescription(
  name: 'back',
  lensDirection: CameraLensDirection.back,
  sensorOrientation: 90,
);

void _tall(WidgetTester tester) {
  tester.view.physicalSize = const Size(900, 4000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// Ticks the checklist, passes the question part when the lesson has one,
/// and marks the lesson done.
Future<void> _finishWithChecklist(
  WidgetTester tester,
  V1CourseLesson lesson,
) async {
  for (var i = 0; i < lesson.lesson.selfCheck.length; i++) {
    final box = find.byKey(Key('v1-reader-check-$i'));
    await tester.ensureVisible(box);
    await tester.tap(box);
  }
  await tester.pump();
  if (find.byKey(const Key('v1-reader-drill')).evaluate().isNotEmpty) {
    await tester.ensureVisible(find.byKey(const Key('v1-reader-drill')));
    await tester.tap(find.byKey(const Key('v1-reader-drill')));
    await tester.pumpAndSettle();
    final session = tester
        .state<DrillScreenState>(find.byType(DrillScreen))
        .session;
    while (!session.finished) {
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
  }
  final done = find.byKey(const Key('v1-reader-mark-done'));
  await tester.ensureVisible(done);
  expect(tester.widget<FilledButton>(done).onPressed, isNotNull);
  await tester.tap(done);
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DeviceMirrorCamera on a device without a camera', () {
    late CameraPlatform previous;
    late List<String> asks;
    late PermissionStatus answer;

    setUp(() {
      resetCameraSessionForTesting();
      previous = CameraPlatform.instance;
      asks = [];
      answer = PermissionStatus.granted;
    });
    tearDown(() {
      CameraPlatform.instance = previous;
      resetCameraSessionForTesting();
    });

    DeviceMirrorCamera mirror() => DeviceMirrorCamera(
      requestPermission: () async {
        asks.add('permission');
        return answer;
      },
    );

    test('no lens: says no camera, asks nothing, opens nothing', () async {
      final platform = _LensPlatform(const []);
      CameraPlatform.instance = platform;
      final m = mirror();
      expect(await m.open(), const CameraUnavailable('no-camera'));
      expect(asks, isEmpty, reason: 'no permission prompt without a camera');
      expect(platform.log, ['list'], reason: 'no camera created');
      expect(cameraClosingPending, isFalse, reason: 'the camera was not held');
      await m.close();
      expect(platform.log, ['list']);
    });

    test('leaving while the lenses are listed: no prompt, no camera', () async {
      final listing = Completer<List<CameraDescription>>();
      final m = DeviceMirrorCamera(
        requestPermission: () async {
          asks.add('permission');
          return answer;
        },
        cameras: () => listing.future,
      );
      final opened = m.open();
      await m.close();
      listing.complete(const [_back]);
      expect(await opened, const CameraUnavailable('camera-busy'));
      expect(asks, isEmpty);
      expect(cameraClosingPending, isFalse);
    });

    test('lens listing fails: setup failed, no prompt, nothing held', () async {
      final m = DeviceMirrorCamera(
        requestPermission: () async {
          asks.add('permission');
          return answer;
        },
        cameras: () async => throw StateError('no camera service'),
      );
      expect(await m.open(), const SetupFailed('mirror-start-failed'));
      expect(asks, isEmpty);
      expect(cameraClosingPending, isFalse);
    });

    for (final (status, expected) in [
      (PermissionStatus.denied, const PermissionDeniedRetriable()),
      (PermissionStatus.permanentlyDenied, const PermissionDeniedPermanent()),
      (PermissionStatus.restricted, const PermissionDeniedPermanent()),
    ]) {
      test('a camera but permission $status: no camera is created', () async {
        final platform = _LensPlatform(const [_back]);
        CameraPlatform.instance = platform;
        answer = status;
        final m = mirror();
        expect(await m.open(), permissionState(status));
        expect(permissionState(status), expected);
        expect(asks, ['permission']);
        expect(platform.log, ['list']);
        expect(cameraClosingPending, isFalse);
      });
    }

    test('only a back lens: the mirror uses it, without audio', () async {
      final platform = _LensPlatform(const [_back]);
      CameraPlatform.instance = platform;
      final m = mirror();
      expect(await m.open(), isNull);
      expect(platform.log, ['list', 'create back audio=false']);
      await m.close();
      expect(platform.log.last, 'dispose');
    });
  });

  group('mirror screen without a camera', () {
    testWidgets('explains, shows no preview and no Settings, time waits', (
      tester,
    ) async {
      final log = <String>[];
      await tester.pumpWidget(
        practiceHost(
          MirrorHoldScreen(
            title: 'Pick and fretting hand',
            holdSeconds: 30,
            camera: () =>
                _ScriptMirror(log, const CameraUnavailable('no-camera')),
          ),
        ),
      );
      await tester.pump();
      expect(find.text(CameraLessonCopy.unavailable.$1), findsOneWidget);
      expect(find.byKey(const Key('mirror-preview')), findsNothing);
      expect(find.byKey(const Key('mirror-hold-settings')), findsNothing);
      expect(log, ['open', 'close']);
      await tester.pump(const Duration(seconds: 40));
      expect(find.text('30 s left'), findsOneWidget, reason: 'no mirror');
      // Coming back from the background does not open a camera that is not
      // there more than once per return.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(log, ['open', 'close', 'open', 'close']);
      expect(find.text(CameraLessonCopy.unavailable.$1), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('flag open: the lesson goes on without the camera', () {
    late V1CourseCatalog gtr;
    setUpAll(() async {
      gtr = await V1CourseCatalog.load();
    });
    // The posture contract is read through rootBundle; a copy cached by an
    // earlier test never completes in the next test's fake clock.
    setUp(() => rootBundle.evict('assets/config/posture-contract.json'));

    for (final (label, state, line) in [
      (
        'no camera',
        const CameraUnavailable('no-camera') as SurfaceState,
        CameraLessonCopy.unavailable,
      ),
      (
        'permission refused',
        const PermissionDeniedPermanent() as SurfaceState,
        CameraLessonCopy.denied,
      ),
    ]) {
      testWidgets('hand lesson, $label: mirror explains, checklist completes', (
        tester,
      ) async {
        _tall(tester);
        final checks = _MemoryChecks();
        final log = <String>[];
        final lesson = gtr.lesson(_hand)!;
        await tester.pumpWidget(
          practiceHost(
            V1LessonReaderScreen(
              lesson: lesson,
              checks: checks,
              cameraLessonsOpen: true,
              mirrorCamera: () => _ScriptMirror(log, state),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('v1-reader-mirror')));
        await tester.pumpAndSettle();
        expect(find.byType(MirrorHoldScreen), findsOneWidget);
        expect(find.text(line.$1), findsOneWidget);
        expect(find.byKey(const Key('mirror-preview')), findsNothing);
        await tester.tap(find.byKey(const Key('mirror-hold-back')));
        await tester.pumpAndSettle();
        expect(find.byType(MirrorHoldScreen), findsNothing);
        expect(log, ['open', 'close']);

        await _finishWithChecklist(tester, lesson);
        expect(checks.saved.single.lessonId, _hand);
        expect(checks.saved.single.evidence, V1CheckEvidence.selfReport);
      });

      testWidgets(
        'sitting lesson, $label: hint explains, checklist completes',
        (tester) async {
          _tall(tester);
          final checks = _MemoryChecks();
          final source = _StateSource(state);
          final lesson = gtr.lesson(_sitting)!;
          await tester.pumpWidget(
            practiceHost(
              V1LessonReaderScreen(
                lesson: lesson,
                checks: checks,
                cameraLessonsOpen: true,
                cameraSource: () => source,
              ),
            ),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const Key('v1-reader-camera')));
          await tester.pumpAndSettle();
          expect(find.byType(CameraHoldScreen), findsOneWidget);
          expect(find.text(line.$1), findsOneWidget);
          expect(find.byKey(const Key('camera-hold-hint')), findsNothing);
          await tester.tap(find.byKey(const Key('camera-hold-back')));
          await tester.pumpAndSettle();
          expect(find.byType(CameraHoldScreen), findsNothing);
          expect(source.starts, 1);
          expect(source.stops, greaterThanOrEqualTo(1), reason: 'released');

          await _finishWithChecklist(tester, lesson);
          expect(checks.saved.single.lessonId, _sitting);
        },
      );
    }

    testWidgets('the checklist alone completes a camera lesson, no camera '
        'opened', (tester) async {
      _tall(tester);
      final checks = _MemoryChecks();
      final log = <String>[];
      final source = _StateSource(const CameraUnavailable('no-camera'));
      for (final id in [_sitting, _hand]) {
        final lesson = gtr.lesson(id)!;
        await tester.pumpWidget(
          practiceHost(
            V1LessonReaderScreen(
              key: ValueKey(id),
              lesson: lesson,
              checks: checks,
              cameraLessonsOpen: true,
              cameraSource: () => source,
              mirrorCamera: () => _ScriptMirror(log, null),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await _finishWithChecklist(tester, lesson);
      }
      expect(checks.saved.map((c) => c.lessonId), [_sitting, _hand]);
      expect(log, isEmpty, reason: 'the mirror is optional');
      expect(source.starts, 0, reason: 'the hint is optional');
    });
  });
}
