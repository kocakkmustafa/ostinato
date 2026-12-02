import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/audio/practice_audio_lease.dart';
import 'package:ostinato/app/audio/practice_video_session_owner.dart';

import 'support/fake_practice_audio_port.dart';

final class _Player implements PracticeVideoPlayerPort {
  @override
  Future<void> initialize(NativeAudioPermit permit) async {}

  @override
  Future<void> dispose() async {}
}

void main() {
  test('seen exact ACK plus late native release closes on two reads', () async {
    final port = FakePracticeAudioPort()..waitForNativeVideoRelease = true;
    final owner = PracticeVideoSessionOwner(
      port: port,
      operationTimeout: const Duration(milliseconds: 30),
    );
    expect(
      await owner.open(_Player(), isCurrent: () => true),
      PracticeVideoOpenStatus.ready,
    );

    expect(await owner.close(), isFalse);
    expect(port.videoDisposeConfirmations, [true]);
    expect(owner.blocked, isTrue);
    port.releaseNativeVideoForTest();
    expect(await owner.recover(), PracticeVideoRecoveryStatus.confirmedClosed);
    expect(port.videoDisposeCalls, 1);
    expect((await port.readAllAudioState()).allClear, isTrue);
  });

  // OST-147: the 30 ms tests in practice_video_session_owner_test poll until a
  // real-time deadline, and whether that ends as "deadline already spent"
  // (`fresh == null`, practice_video_session_owner.dart) or as a read that
  // times out (the catch) depends on the clock, so a full coverage run
  // flipped the `fresh == null` line between runs. This test reaches that
  // line WITHOUT any clock: the acknowledged receipt already names a
  // replaced engine, so the poll must not even start.
  test(
    'an ACK receipt from a replaced engine is not polled: blocked at once',
    () async {
      final port = FakePracticeAudioPort()..waitForNativeVideoRelease = true;
      port.onVideoDisposeAcknowledged = port.replaceEngineForTest;
      final owner = PracticeVideoSessionOwner(
        port: port,
        // Far past what a test may take: a poll would run to this deadline.
        operationTimeout: const Duration(seconds: 30),
      );
      expect(
        await owner.open(_Player(), isCurrent: () => true),
        PracticeVideoOpenStatus.ready,
      );

      final watch = Stopwatch()..start();
      expect(await owner.close(), isFalse);
      expect(
        watch.elapsed,
        lessThan(const Duration(seconds: 10)),
        reason: 'no poll against the 30 s deadline',
      );
      expect(owner.blocked, isTrue);
      expect(port.videoDisposeCalls, 1);
      expect(port.videoDisposeConfirmations, [true]);
      expect((await port.readAllAudioState()).allClear, isFalse);
    },
  );
}
