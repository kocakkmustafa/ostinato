// The permission trial (`.github/workflows/permission-trial.yml`): the app
// itself asks the system, and integration_test/permission/host.py answers the
// system's own window with "allow" or "don't allow". One start per case on a
// fresh install, without the made-up microphone of the screen tests. Not named
// `*_test.dart`, as screen_journeys.dart is not.
//
// What a simulator or emulator cannot show stays for a real phone: what the
// microphone hears, a real camera picture, a Bluetooth keyboard.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:ostinato/app/practice/camera/camera_hold_screen.dart';
import 'package:ostinato/app/practice/camera/mirror_hold_screen.dart';
import 'package:ostinato/app/screens/onboarding_screen.dart';
import 'package:ostinato/app/stage/stage_home_screen.dart';
import 'package:ostinato/app/tuner/tuner_controller.dart';
import 'package:ostinato/app/tuner/tuner_screen.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

import 'permission/support.dart';
import 'support/journey.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('permission trial', (tester) async {
    final host = PermissionHost(
      tester,
      await getApplicationDocumentsDirectory(),
    );
    final j = Journey(tester);
    await host.run((name, allow) async {
      switch (name) {
        case 'firstminutes':
          await _firstMinutes(j, host, allow);
        case 'tuner':
          await _tuner(j, host, allow);
        case 'lesson':
          await _lesson(j, host, allow);
        case 'mirror':
          await _mirror(j, host, allow);
        case 'posture':
          await _posture(j, host, allow);
        default:
          fail('unknown case $name');
      }
    });
  }, timeout: const Timeout(Duration(minutes: 6)));
}

bool _there(Finder finder) => finder.evaluate().isNotEmpty;

/// The first minutes after the welcome page, the voice way.
Future<void> _firstMinutes(Journey j, PermissionHost host, bool allow) async {
  await j.start();
  await j.until(find.byType(OnboardingScreen), 'the welcome page');
  await j.tap(find.byKey(const Key('onboarding-primary')), 'welcome button');
  await j.tap(find.byKey(const Key('fm-choice-voice')), 'the voice way');
  await host.answerWindows(
    allow: allow,
    trigger: () => j.tap(find.byKey(const Key('fm-voice-allow')), 'allow'),
    what: 'the page says what the answer was',
    done: () => _there(find.byKey(const Key('fm-voice-result'))),
  );
  expect((await Permission.microphone.status).isGranted, allow);
  if (allow) {
    expect(find.byKey(const Key('fm-voice-library')), findsOneWidget);
    expect(find.byKey(const Key('fm-voice-fallback')), findsNothing);
  } else {
    // The way on without a microphone stays.
    expect(find.byKey(const Key('fm-voice-fallback')), findsOneWidget);
  }
}

Future<void> _stage(Journey j) async {
  await j.start(welcomed: true);
  await j.until(find.byType(StageHomeScreen), 'the stage');
}

Future<void> _push(Journey j, Widget screen) async {
  Navigator.of(j.tester.element(find.byType(StageHomeScreen))).push<void>(
    MaterialPageRoute<void>(builder: (_) => screen),
  );
  await j.settle(20);
}

Future<void> _tuner(Journey j, PermissionHost host, bool allow) async {
  await _stage(j);
  final controller = TunerController();
  await _push(j, TunerScreen(controller: controller));
  bool refused() =>
      controller.phase == TunerPhase.permissionDenied ||
      controller.phase == TunerPhase.permissionDeniedPermanent;
  await host.answerWindows(
    allow: allow,
    trigger: () => j.tap(find.byKey(const Key('tuner-start-stop')), 'start'),
    what: allow ? 'the tuner listens' : 'the tuner says it was refused',
    done: () => allow
        ? controller.phase == TunerPhase.listening ||
              controller.phase == TunerPhase.calibrating
        : refused(),
  );
  expect((await Permission.microphone.status).isGranted, allow);
  debugPrint('RESULT phase=${controller.phase}');
  if (allow) {
    await j.tap(find.byKey(const Key('tuner-start-stop')), 'stop');
    await j.settle(20);
  }
}

Future<void> _lesson(Journey j, PermissionHost host, bool allow) async {
  await _stage(j);
  final start = find.byKey(const Key('practice-start'));
  await j.until(start, 'the stage offers a lesson');
  final stop = find.byKey(const Key('practice-stop'));
  final off = find.byKey(const Key('stage-listening-off'));
  final failure = find.byKey(const Key('practice-failure'));
  await host.answerWindows(
    allow: allow,
    trigger: () => j.tap(start, 'play'),
    what: allow ? 'the lesson runs' : 'the app says it does not listen',
    done: () => allow ? _there(stop) : _there(off) || _there(failure),
  );
  expect((await Permission.microphone.status).isGranted, allow);
  if (allow) {
    expect(off, findsNothing);
    await host.picture('lesson-running');
    await j.tap(stop, 'stop');
    await j.settle(40);
  }
}

Future<void> _mirror(Journey j, PermissionHost host, bool allow) async {
  await _stage(j);
  final preview = find.byKey(const Key('mirror-preview'));
  final status = find.byKey(const Key('mirror-hold-status'));
  await host.answerWindows(
    allow: allow,
    trigger: () =>
        _push(j, const MirrorHoldScreen(title: 'Trial', holdSeconds: 60)),
    what: allow ? 'the mirror shows' : 'the page says it was refused',
    done: () => allow ? _there(preview) : _there(status),
  );
  expect((await Permission.camera.status).isGranted, allow);
  if (!allow) expect(preview, findsNothing);
  await host.picture('mirror-page-${allow ? 'allow' : 'deny'}');
  await j.tap(find.byKey(const Key('mirror-hold-back')), 'back');
  await j.settle(20);
  expect(find.byType(StageHomeScreen), findsOneWidget);
}

Future<void> _posture(Journey j, PermissionHost host, bool allow) async {
  await _stage(j);
  final status = find.byKey(const Key('camera-hold-status'));
  final time = find.byKey(const Key('camera-hold-time'));
  await host.answerWindows(
    allow: allow,
    trigger: () => _push(
      j,
      const CameraHoldScreen(
        title: 'Trial',
        holdSeconds: 60,
        lessonId: 'trial',
      ),
    ),
    what: 'the page says what it does',
    done: () => _there(status) || _there(time),
  );
  await j.settle(40);
  expect((await Permission.camera.status).isGranted, allow);
  await host.picture('posture-page-${allow ? 'allow' : 'deny'}');
  await j.tap(find.byKey(const Key('camera-hold-back')), 'back');
  await j.settle(20);
  expect(find.byType(StageHomeScreen), findsOneWidget);
}
