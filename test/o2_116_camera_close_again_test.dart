// O2-116: a camera close whose answer got lost no longer keeps the microphone
// shut until the app is restarted. The next microphone start asks the device
// again and opens only when the device says the camera is closed. No camera
// opens again after such a close; that rule is unchanged.
//
// Scripted camera and microphone: the claim is the order of the calls, never
// that a camera works on a phone.
import 'dart:async';

import 'package:camera_platform_interface/camera_platform_interface.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/audio/audio_capture_channel.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/camera_pose_source.dart';
import 'package:ostinato/app/camera_session.dart';
import 'package:ostinato/app/practice/camera/mirror_camera.dart';
import 'package:ostinato_audio/ostinato_audio.dart';
import 'package:ostinato_posture/ostinato_posture.dart';
import 'package:permission_handler/permission_handler.dart';

import 'fixtures/owned_camera_native_fixture.dart';

/// A mirror camera whose next [failures] closes give an error.
final class _Platform extends CameraPlatform {
  int failures = 0, disposed = 0, created = 0;
  bool failInitialize = false;

  /// Android after a close that stopped half way.
  bool refusesRepeat = false;
  Completer<void>? disposeGate;
  final _initialized = StreamController<CameraInitializedEvent>.broadcast();
  final _errors = StreamController<CameraErrorEvent>.broadcast();

  @override
  Future<List<CameraDescription>> availableCameras() async => const [
    CameraDescription(
      name: 'front',
      lensDirection: CameraLensDirection.front,
      sensorOrientation: 270,
    ),
  ];

  @override
  Future<int> createCameraWithSettings(
    CameraDescription cameraDescription,
    MediaSettings mediaSettings,
  ) async {
    created++;
    return 7;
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
    if (failInitialize) throw CameraException('in-use', 'taken');
    scheduleMicrotask(
      () => _initialized.add(
        const CameraInitializedEvent(
          7,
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
  Future<void> dispose(int cameraId) async {
    expect(cameraId, 7, reason: 'only the camera that was opened');
    disposed++;
    await disposeGate?.future;
    if (refusesRepeat && disposed > 1) throw StateError('released already');
    if (failures > 0) {
      failures--;
      throw StateError('no answer from the camera');
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeAudioCaptureChannel channel;
  late AudioInputController mic;
  late AudioSurfaceState last;
  late StreamSubscription<AudioSurfaceState> states;

  setUp(() {
    resetCameraSessionForTesting();
    channel = FakeAudioCaptureChannel();
    mic = AudioInputController(
      channel: channel,
      requestMicrophonePermission: () async => PermissionStatus.granted,
      nativeCallTimeout: const Duration(milliseconds: 300),
      pcmDeliveryTimeout: const Duration(minutes: 5),
    );
    states = mic.status.listen((s) => last = s);
  });
  tearDown(() async {
    await mic.stop();
    await states.cancel();
    resetCameraSessionForTesting();
  });

  Future<void> expectMicShut() async {
    await mic.start(sampleRate: 48000);
    await flushCameraCallbacks();
    expect(channel.isRunning, isFalse);
    expect(
      last,
      isA<AudioSetupFailed>().having(
        (s) => s.reason,
        'reason',
        'camera_close_unconfirmed',
      ),
    );
  }

  Future<void> expectMicOpens() async {
    await mic.start(sampleRate: 48000);
    await flushCameraCallbacks();
    expect(channel.isRunning, isTrue);
  }

  group('the hand mirror', () {
    late CameraPlatform previous;
    late _Platform camera;

    setUp(() {
      previous = CameraPlatform.instance;
      CameraPlatform.instance = camera = _Platform();
    });
    tearDown(() => CameraPlatform.instance = previous);

    DeviceMirrorCamera mirror() => DeviceMirrorCamera(
      requestPermission: () async => PermissionStatus.granted,
    );

    Future<void> closeBadly() async {
      final m = mirror();
      expect(await m.open(), isNull);
      await expectLater(m.close(), throwsStateError);
    }

    test('one lost answer: the next microphone start opens', () async {
      camera.failures = 1;
      await closeBadly();
      await expectMicOpens();
      expect(camera.disposed, 2, reason: 'the device was asked again');
    });

    test('still no answer: shut, and asked again at every start', () async {
      camera.failures = 3;
      await closeBadly();
      await expectMicShut();
      await expectMicShut();
      expect(camera.disposed, 3);
      await expectMicOpens();
      expect(camera.disposed, 4);
    });

    test('a second question that hangs does not open the microphone', () async {
      camera.failures = 1;
      await closeBadly();
      camera.disposeGate = Completer<void>();
      await expectMicShut();
      camera.disposeGate!.complete();
      await flushCameraCallbacks();
      await expectMicOpens();
    });

    test('answered once is enough, and no camera opens again', () async {
      camera.failures = 1;
      await closeBadly();
      await expectMicOpens();
      await mic.stop();
      await expectMicOpens();
      expect(camera.disposed, 2);
      expect(await mirror().open(), const SetupFailed('mirror-start-failed'));
      expect(camera.created, 1);
    });

    test('a platform that refuses to be asked twice: shut', () async {
      camera
        ..failures = 1
        ..refusesRepeat = true;
      await closeBadly();
      await expectMicShut();
      await expectMicShut();
    });

    test('a start that failed and then closed badly', () async {
      camera
        ..failInitialize = true
        ..failures = 1;
      expect(await _failsToOpen(mirror()), isTrue);
      expect(camera.disposed, 1);
      await expectMicOpens();
      expect(camera.disposed, 2, reason: 'the device was asked again');
    });
  });

  group('the camera of the sitting lesson', () {
    late OwnedCameraNativeFixture native;
    late CameraPoseSource source;

    setUp(() {
      native = OwnedCameraNativeFixture();
      source = CameraPoseSource(
        controller: native.controller,
        resolveModelPath: () async => '/synthetic/current.task',
        requestPermission: () async => PermissionStatus.granted,
      );
    });
    tearDown(() async {
      native.releaseGates();
      await source.dispose().catchError((Object _) {});
      native.dispose();
    });

    test('one unclear answer: the next microphone start opens', () async {
      await source.start();
      native.receiptFault = 'capture';
      await expectLater(source.stop(), throwsA(isA<Object>()));
      native.receiptFault = null;
      await expectMicOpens();
      expect(native.activeOwner, isNull);
      expect(native.calls('stopOwned').map(native.ownerOf).toSet(), {
        source.captureLease.ownerId,
      }, reason: 'only the camera that was opened');
    });

    for (final fault in [
      'owner',
      'generation',
      'capture',
      'model',
      'state',
      'nonce',
      'sequence',
    ]) {
      test('an answer that proves nothing ($fault): shut', () async {
        await source.start();
        native.receiptFault = fault;
        await expectLater(source.stop(), throwsA(isA<Object>()));
        await expectMicShut();
        native.receiptFault = null;
        await expectMicOpens();
      });
    }

    test('a start the device has not answered: shut until it has', () async {
      native.startGate = Completer<void>();
      final starting = source.start();
      await flushCameraCallbacks();
      native.receiptFault = 'capture';
      final stopping = source.stop();
      observeCameraWork(stopping);
      await flushCameraCallbacks();
      native.receiptFault = null;
      await expectMicShut();
      native.startGate!.complete();
      await starting;
      await expectMicOpens();
      expect(native.activeOwner, isNull, reason: 'the late start was closed');
    });
  });

  test('confirmed, but another camera is open: shut until it closes', () async {
    final native = OwnedCameraNativeFixture();
    final source = CameraPoseSource(
      controller: native.controller,
      resolveModelPath: () async => '/synthetic/current.task',
      requestPermission: () async => PermissionStatus.granted,
    );
    addTearDown(native.dispose);
    await source.start();
    expect(native.activeOwner, isNotNull);
    holdCameraUntil(
      Future<void>.error(StateError('lost')),
      () {},
      closeAgain: () async {},
    );
    await flushCameraCallbacks();
    await expectMicShut();
    await source.stop();
    await expectMicOpens();
    expect(native.activeOwner, isNull);
    await source.dispose();
  });

  test('a close nobody can ask about keeps the microphone shut', () async {
    noteClosing(Future<void>.error(StateError('unknown')));
    await flushCameraCallbacks();
    await expectMicShut();
    await expectMicShut();
  });
}

Future<bool> _failsToOpen(MirrorCamera m) async {
  try {
    return await m.open() != null;
  } on Object {
    return true;
  }
}
