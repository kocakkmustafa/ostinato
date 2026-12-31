// ORD-OSTINATO-043: a native change that lands inside a fence is not a sound
// that failed to close.
//
// iOS moves its audio context on every route change it hears of, also with
// nothing open. A change between two steps of the app's fence blocked the whole
// app on the "shutdown could not be confirmed" page.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/audio/native_audio_arbiter_channel.dart';
import 'package:ostinato/app/audio/practice_audio_lease.dart';

const _method = MethodChannel('com.yulalab.ostinato/practice_audio_v1');

/// The idle native owner of ios/Runner/PracticeAudioArbiter.swift.
final class _Native {
  _Native() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_method, _answer);
    addTearDown(() async {
      held = false;
      routeChanges = 0;
      if (lease.phase != PracticeAudioLeasePhase.idle) await lease.recover();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_method, null);
    });
  }

  int context = 0, revision = 0, fences = 0;

  /// Route changes still to come, one before each fence that arrives.
  int routeChanges = 0;

  /// One route change right after the next fence's answer.
  bool changeAfterFence = false;

  /// Something is still held: never all clear.
  bool held = false;

  late final lease = PracticeAudioLease(port: NativeAudioArbiterChannel());

  void routeChange() {
    ++context;
    ++revision;
  }

  Map<String, Object?> get _state => {
    'schemaVersion': 1,
    'ownerToken': 'a' * 32,
    'engineGeneration': 1,
    'contextGeneration': context,
    'stateRevision': revision,
    'activeSide': null,
    'activeLeaseGeneration': null,
    'inputPhase': 'clear',
    'outputPhase': 'clear',
    'inputReleased': true,
    'outputReleased': true,
    'sessionReleased': !held,
    'nativeOperationInFlight': false,
    'requiresExplicitRetry': held,
    'allClear': !held,
  };

  Future<Object?> _answer(MethodCall call) async {
    switch (call.method) {
      case 'bind':
        return {
          for (final k in [
            'schemaVersion',
            'ownerToken',
            'engineGeneration',
            'contextGeneration',
            'stateRevision',
          ])
            k: _state[k],
        };
      case 'readAllAudioState':
        return _state;
      case 'recoverAll':
        ++revision;
        return {'status': held ? 'blocked' : 'closed', 'snapshot': _state};
      case 'fenceContext':
        ++fences;
        if (routeChanges > 0) {
          --routeChanges;
          routeChange();
        }
        if ((call.arguments as Map)['contextGeneration'] != context) {
          throw PlatformException(code: 'stale_audio_context');
        }
        ++context;
        ++revision;
        final answer = {
          'status': held ? 'blocked' : 'closed',
          'contextGeneration': context,
          'stateRevision': revision,
          'snapshot': _state,
        };
        if (changeAfterFence) {
          changeAfterFence = false;
          routeChange();
        }
        return answer;
    }
    throw StateError('Unexpected ${call.method}');
  }

  Future<PracticeAudioReleaseStatus> fence() =>
      lease.invalidateAndFence(PracticeAudioInvalidationReason.accountChange);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a route change after the answer of a fence does not block', () async {
    final native = _Native()..changeAfterFence = true;
    expect(await native.fence(), PracticeAudioReleaseStatus.confirmedClosed);
    expect(native.lease.phase, PracticeAudioLeasePhase.idle);
    expect(await native.fence(), PracticeAudioReleaseStatus.confirmedClosed);
  });

  test('two route changes in a row before a fence do not block', () async {
    final native = _Native();
    expect(await native.fence(), PracticeAudioReleaseStatus.confirmedClosed);
    native.routeChanges = 2;
    expect(await native.fence(), PracticeAudioReleaseStatus.confirmedClosed);
    expect(native.lease.phase, PracticeAudioLeasePhase.idle);
  });

  test('a context that never stands still blocks', () async {
    final native = _Native();
    expect(await native.fence(), PracticeAudioReleaseStatus.confirmedClosed);
    native.routeChanges = 100;
    expect(await native.fence(), PracticeAudioReleaseStatus.blockedUnconfirmed);
    expect(native.fences, lessThan(6), reason: 'bounded');
    expect(native.lease.phase, PracticeAudioLeasePhase.blockedUnconfirmed);
  });

  test('a held resource stays blocked, also with a route change', () async {
    final native = _Native()
      ..held = true
      ..changeAfterFence = true;
    expect(await native.fence(), PracticeAudioReleaseStatus.blockedUnconfirmed);
    expect(native.lease.phase, PracticeAudioLeasePhase.blockedUnconfirmed);
  });
}
