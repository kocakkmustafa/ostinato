// ORD-OSTINATO-043: a native change that lands inside a fence is not a sound
// that failed to close.
//
// iOS moves its audio context on every route change it hears of, also with
// nothing open. A change between two steps of the app's fence blocked the whole
// app on the "shutdown could not be confirmed" page.
import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/audio/native_audio_arbiter_channel.dart';
import 'package:ostinato/app/audio/practice_audio_lease.dart';

import 'support/fake_practice_audio_port.dart';

const _method = MethodChannel('com.yulalab.ostinato/practice_audio_v1');

/// The idle native owner of ios/Runner/PracticeAudioArbiter.swift.
final class _Native {
  _Native() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_method, _answer);
    addTearDown(() async {
      held = broken = staleOwner = false;
      routeChanges = 0;
      ++revision; // what was held or lost is over: a new state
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

  /// Every call after the bind fails.
  bool broken = false;

  /// The Activity behind the channel was replaced.
  bool staleOwner = false;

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
    if (broken && call.method != 'bind') {
      throw PlatformException(code: 'lost', message: 'not for the log');
    }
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
        if (staleOwner) throw PlatformException(code: 'stale_audio_owner');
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

/// The fake port with one answer that does not fit.
final class _Odd implements PracticeAudioLeasePort {
  final fake = FakePracticeAudioPort();

  /// The output starts without moving the native state on.
  bool silentOutput = false;

  /// The close answers with the state from before the reservation.
  NativeAllAudioState? oldReceipt;

  /// From this read of the state on, something is held again.
  int? heldAfter;

  late final lease = PracticeAudioLease(port: this);

  Future<NativeAllAudioState> _judged(
    Future<NativeAllAudioState> Function() answer,
  ) {
    final left = heldAfter;
    if (left != null) {
      heldAfter = left - 1;
      fake.clear = () async => left > 0;
    }
    return answer();
  }

  @override
  Future<NativeAllAudioState> readAllAudioState() =>
      _judged(() => fake.readAllAudioState());
  @override
  Future<NativeAudioPermit> reserve(PracticeAudioSide side, String leaseId) =>
      fake.reserve(side, leaseId);
  @override
  Future<NativeAudioPermit> startOutput(
    NativeAudioPermit permit,
    String assetId,
  ) async => silentOutput ? permit : await fake.startOutput(permit, assetId);
  @override
  Future<NativeAllAudioState> closeAll(
    NativeAudioPermit permit,
    NativeAudioCloseReason reason,
  ) async => oldReceipt ?? await _judged(() => fake.closeAll(permit, reason));
  @override
  Future<NativeAllAudioState> fenceContext(NativeAudioContextReason reason) =>
      _judged(() => fake.fenceContext(reason));
  @override
  Future<NativeAllAudioState> recoverAll(int expectedStateRevision) =>
      fake.recoverAll(expectedStateRevision);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// What [run] writes to the log.
Future<List<String>> _log(Future<void> Function() run) async {
  final lines = <String>[];
  await runZoned(
    run,
    zoneSpecification: ZoneSpecification(
      print: (_, _, _, line) => lines.add(line),
    ),
  );
  return lines;
}

Future<PracticeAudioAcquireResult> _open(PracticeAudioLease lease) =>
    lease.acquire(PracticeAudioSide.input, context: lease.captureContext());

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a block while audio opens says why, once', () async {
    final native = _Native()..broken = true;
    final lines = await _log(() async {
      expect(
        (await _open(native.lease)).status,
        PracticeAudioAcquireStatus.blockedUnconfirmed,
      );
      expect(
        (await _open(native.lease)).status,
        PracticeAudioAcquireStatus.blockedUnconfirmed,
      );
    });
    expect(lines, [
      'practice audio: blocked: open: the first read failed, platform lost',
    ]);
  });

  test('a block from a held resource says why, once', () async {
    final native = _Native()..held = true;
    final lines = await _log(() async {
      await _open(native.lease);
      await native.fence();
    });
    expect(lines, ['practice audio: blocked: open: not all clear before it']);
  });

  test('a fence that blocks says every cause in one line', () async {
    final native = _Native()..held = true;
    final lines = await _log(native.fence);
    expect(lines, [
      'practice audio: blocked: fence unconfirmed: '
          'a fence left something held',
    ]);
  });

  test('a replaced audio owner behind a fence says why', () async {
    final native = _Native();
    expect(await native.fence(), PracticeAudioReleaseStatus.confirmedClosed);
    native.staleOwner = true;
    final lines = await _log(native.fence);
    expect(lines, [
      'practice audio: blocked: the fence failed, platform stale_audio_owner',
    ]);
    native.staleOwner = false;
  });

  test('an output receipt that does not fit says why', () async {
    final odd = _Odd()..silentOutput = true;
    final lines = await _log(
      () => odd.lease.acquire(
        PracticeAudioSide.output,
        context: odd.lease.captureContext(),
        assetId: 'clip',
      ),
    );
    expect(lines, [
      'practice audio: blocked: open: the output receipt does not match',
    ]);
    odd.silentOutput = false;
    await odd.lease.recover();
    expect(odd.lease.phase, PracticeAudioLeasePhase.idle);
  });

  for (final (name, spoil, line)
      in <(String, void Function(_Odd, NativeAllAudioState), String)>[
        (
          'an old close receipt',
          (odd, before) => odd.oldReceipt = before,
          'close: the receipt does not match',
        ),
        (
          'something held after the close',
          (odd, _) => odd.heldAfter = 1,
          'close: the last read is not all clear',
        ),
      ]) {
    test('$name says why', () async {
      final odd = _Odd();
      // The receipt to repeat is read before the input is opened.
      final before = await odd.fake.readAllAudioState();
      final ticket = (await _open(odd.lease)).ticket!;
      spoil(odd, before);
      final lines = await _log(() => odd.lease.release(ticket));
      expect(lines, ['practice audio: blocked: $line']);
      odd
        ..oldReceipt = null
        ..heldAfter = null
        ..fake.clear = null;
      await odd.lease.recover();
      expect(odd.lease.phase, PracticeAudioLeasePhase.idle);
    });
  }

  test('something held after a clean fence says why', () async {
    final odd = _Odd()..heldAfter = 1;
    final lines = await _log(
      () => odd.lease.invalidateAndFence(
        PracticeAudioInvalidationReason.routeChange,
      ),
    );
    expect(lines, [
      'practice audio: blocked: fence unconfirmed: '
          'the state read after a fence is not all clear',
    ]);
    odd
      ..heldAfter = null
      ..fake.clear = null;
    await odd.lease.recover();
  });

  // The second red run of the screen tests: "the fence failed,
  // TimeoutException", and every later screen was the retry page.
  for (final (name, slow) in [
    ('the answer of a fence', true),
    ('the read after a fence', false),
  ]) {
    test('$name that is only late does not block', () async {
      final fake = FakePracticeAudioPort();
      Future<void> late() =>
          Future<void>.delayed(const Duration(milliseconds: 60));
      var fenced = false;
      if (slow) {
        fake.onFence = (_) => late();
      } else {
        fake.onFence = (_) async => fenced = true;
        fake.clear = () async {
          if (fenced) await late();
          fenced = false;
          return true;
        };
      }
      final lease = PracticeAudioLease(
        port: fake,
        operationTimeout: const Duration(milliseconds: 20),
      );
      // A block here must not reach the next test.
      addTearDown(() async {
        fake.onFence = null;
        fake.clear = null;
        await Future<void>.delayed(const Duration(milliseconds: 100));
        await lease.recover();
      });
      final lines = await _log(
        () async => expect(
          await lease.invalidateAndFence(
            PracticeAudioInvalidationReason.accountChange,
          ),
          PracticeAudioReleaseStatus.confirmedClosed,
        ),
      );
      expect(lines, isEmpty);
      expect(lease.phase, PracticeAudioLeasePhase.idle);
    });
  }

  // A new place that blocks goes through `_block`, which takes a reason.
  test('nothing sets the blocked state past the logging helpers', () {
    int sets(String file, String phase) => RegExp(
      '_phase\\s*=\\s*$phase\\.blockedUnconfirmed',
    ).allMatches(File('lib/app/audio/$file').readAsStringSync()).length;
    // _block and _blockLate
    expect(sets('practice_audio_lease.dart', 'PracticeAudioLeasePhase'), 2);
    // _block
    expect(
      sets('practice_video_session_owner.dart', 'PracticeVideoSessionPhase'),
      1,
    );
  });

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
