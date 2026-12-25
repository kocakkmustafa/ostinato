// O2-063-T1: the sitting lesson looks for a camera before it asks for the
// permission. A device without a camera gets the no-camera state, no
// permission prompt, no native start and no pointer to Settings. A scripted
// lens list stands in for the device; no real camera runs.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/camera_pose_source.dart';
import 'package:ostinato/app/camera_session.dart';
import 'package:ostinato/app/practice/camera/camera_hold_screen.dart';
import 'package:ostinato/app/practice/camera/camera_lesson_copy.dart';
import 'package:ostinato_posture/ostinato_posture.dart';
import 'package:permission_handler/permission_handler.dart';

import 'fixtures/owned_camera_native_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late OwnedCameraNativeFixture native;
  late List<CameraPoseSource> sources;
  late int asked;

  CameraPoseSource source(CameraPresence hasCamera, PermissionStatus answer) {
    final CameraPoseSource result = CameraPoseSource(
      controller: native.controller,
      resolveModelPath: () async => '/synthetic/current.task',
      requestPermission: () async {
        asked++;
        return answer;
      },
      hasCamera: hasCamera,
    );
    sources.add(result);
    return result;
  }

  setUp(() {
    resetCameraSessionForTesting();
    native = OwnedCameraNativeFixture();
    sources = <CameraPoseSource>[];
    asked = 0;
  });

  tearDown(() async {
    native.releaseGates();
    for (final CameraPoseSource s in sources) {
      await s.dispose().catchError((Object _) {});
    }
    native.dispose();
    resetCameraSessionForTesting();
  });

  test(
    'no camera: no permission prompt, no native start, no-camera state',
    () async {
      final CameraPoseSource s = source(
        () async => false,
        PermissionStatus.permanentlyDenied,
      );
      final List<SurfaceState> states = <SurfaceState>[];
      final StreamSubscription<SurfaceState> sub = s.status.listen(states.add);
      await s.start();
      await flushCameraCallbacks();
      expect(asked, 0, reason: 'the permission is not asked on this device');
      expect(native.startCalls, isEmpty);
      expect(states, <SurfaceState>[const CameraUnavailable('no-camera')]);
      expect(
        states.single,
        isNot(isA<PermissionDeniedPermanent>()),
        reason: 'no pointer to Settings',
      );
      await sub.cancel();
    },
  );

  test('a camera is there: the permission is asked as before', () async {
    final CameraPoseSource s = source(
      () async => true,
      PermissionStatus.permanentlyDenied,
    );
    final List<SurfaceState> states = <SurfaceState>[];
    final StreamSubscription<SurfaceState> sub = s.status.listen(states.add);
    await s.start();
    await flushCameraCallbacks();
    expect(asked, 1);
    expect(states, <SurfaceState>[const PermissionDeniedPermanent()]);
    await sub.cancel();
  });

  test(
    'the no-camera state shows the unavailable line, not the denied one',
    () {
      expect(
        cameraHoldStatusCopy(const CameraUnavailable('no-camera')),
        CameraLessonCopy.unavailable,
      );
      expect(
        cameraHoldStatusCopy(const CameraUnavailable('no-camera')),
        isNot(CameraLessonCopy.denied),
      );
    },
  );
}
