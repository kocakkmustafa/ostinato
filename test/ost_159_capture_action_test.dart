// OST-159: "Continue" and "Start over" hand the controller a one-shot capture
// action minted by the tap. When the controller ignores the call (the run is
// not paused any more, e.g. the learner left or it was already restarted) the
// action must be retired, never left valid for a later capture. Real
// PracticeAudioRootOwner over a mocked native arbiter (same harness shape as
// test/legacy_capture_context_test.dart).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motion_account/motion_account.dart';
import 'package:ostinato/app/audio/audio_capture_channel.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/audio/native_audio_arbiter_channel.dart';
import 'package:ostinato/app/audio/practice_audio_lease.dart';
import 'package:ostinato/app/audio/practice_audio_root.dart';
import 'package:ostinato/app/practice/loop/practice_judge.dart';
import 'package:ostinato/app/practice/loop/practice_marks.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';
import 'package:ostinato/app/practice/loop/practice_session_controller.dart';
import 'package:ostinato/app/practice/loop/practice_transport.dart';
import 'package:permission_handler/permission_handler.dart';

const _arbiterMethod = MethodChannel('test/ost_159_capture_action_arbiter');
const _ownerToken = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';

Map<String, Object?> _snapshot(int context, int revision) => <String, Object?>{
  'schemaVersion': 1,
  'ownerToken': _ownerToken,
  'engineGeneration': 1,
  'contextGeneration': context,
  'stateRevision': revision,
  'activeSide': null,
  'activeLeaseGeneration': null,
  'inputPhase': 'clear',
  'outputPhase': 'clear',
  'inputReleased': true,
  'outputReleased': true,
  'sessionReleased': true,
  'nativeOperationInFlight': false,
  'requiresExplicitRetry': false,
  'allClear': true,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUp(() {
    resetAudioCaptureCoordinatorForTest();
    var context = 0;
    var revision = 0;
    messenger.setMockMethodCallHandler(_arbiterMethod, (call) async {
      switch (call.method) {
        case 'bind':
          return <String, Object?>{
            'schemaVersion': 1,
            'ownerToken': _ownerToken,
            'engineGeneration': 1,
            'contextGeneration': 0,
            'stateRevision': 0,
          };
        case 'readAllAudioState':
          return _snapshot(context, revision);
        case 'fenceContext':
          ++context;
          ++revision;
          return <String, Object?>{
            'status': 'closed',
            'contextGeneration': context,
            'stateRevision': revision,
            'snapshot': _snapshot(context, revision),
          };
      }
      throw PlatformException(code: 'unexpected_${call.method}');
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(_arbiterMethod, null));

  for (final restart in const [false, true]) {
    test('${restart ? 'start over' : 'continue'} outside the paused phase '
        'retires the one-shot capture action', () async {
      final arbiter = NativeAudioArbiterChannel(channel: _arbiterMethod);
      final user = ValueNotifier<String?>('A');
      final phase = ValueNotifier(MotionIdentityPhase.verified);
      final owner = PracticeAudioRootOwner(
        userId: user,
        phase: phase,
        lease: PracticeAudioLease(port: arbiter),
        captureArbiter: arbiter,
        initialLifecycleState: AppLifecycleState.resumed,
        allowDetachedRouteEventsForTest: true,
        allowAcquisition: false,
      );
      final observer = PracticeAudioRouteObserver(owner);
      final route = MaterialPageRoute<void>(builder: (_) => const SizedBox());
      owner.attachNavigator(observer);
      observer.didPush(route, null);
      await owner.lastFenceForTest;

      final action = owner.captureActionFor(route)!;
      expect(action.isCurrent, isTrue);

      final capture = FakeAudioCaptureChannel();
      final audio = AudioInputController(
        channel: capture,
        requestMicrophonePermission: () async => PermissionStatus.granted,
      );
      final c = PracticeSessionController(
        score: PracticeScore.parse('E2 F2 G2 F2'),
        tempo: PracticeTempo(openBpm: 60, targetBpm: 60),
        audio: audio,
        analyzer: (r) async => const NoteJudgement(PracticeMark.correct),
        localClockUs: () => 0,
      )..metronomeSound = false;

      // Idle: nothing is paused, so the call is ignored.
      if (restart) {
        await c.restartAfterBackground(captureAction: action);
      } else {
        await c.resumeAfterBackground(captureAction: action);
      }

      expect(c.phase, PracticePhase.idle);
      expect(action.isCurrent, isFalse, reason: 'the action is retired');
      expect(capture.isRunning, isFalse);

      c.dispose();
      await audio.dispose();
      await capture.dispose();
      owner.dispose();
      await owner.lastFenceForTest;
      user.dispose();
      phase.dispose();
    });
  }
}
