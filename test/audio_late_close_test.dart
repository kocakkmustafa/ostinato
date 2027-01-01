// ORD-OSTINATO-045: a close or an opening that is only late is not one that
// failed. The account deletion's proof waits for it, and a late native reply
// does not block the app for good.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motion_account/motion_account.dart';
import 'package:ostinato/app/account_connection.dart';
import 'package:ostinato/app/audio/practice_audio_lease.dart';
import 'package:ostinato/app/audio/practice_audio_root.dart';

import 'support/fake_practice_audio_port.dart';

const _ms10 = Duration(milliseconds: 10);
Future<void> _pause(int ms) => Future<void>.delayed(Duration(milliseconds: ms));

/// Keeps the audio's drain as the account's registry does.
final class _Registry extends ValueNotifier<bool>
    implements AccountResourceDrainRegistry {
  _Registry() : super(true);
  final records = <_Record>[];

  @override
  AccountResourceDrainRegistration registerResource({
    required AccountResourceDrain resource,
  }) {
    final record = _Record(resource);
    records.add(record);
    return record;
  }
}

final class _Record implements AccountResourceDrainRegistration {
  _Record(this.resource);
  final AccountResourceDrain resource;
  Future<void>? _drain;
  bool done = false;
  Object? error;

  @override
  Future<void> retireAndDrain() {
    final existing = _drain;
    if (existing != null) return existing;
    resource.retire();
    final drain = _drain = resource.waitForClosed();
    drain.then<void>(
      (_) => done = true,
      onError: (Object e, StackTrace _) => error = e,
    );
    return drain;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Waits for what is awaited, not for a time: a stalled machine takes longer.
/// A thing that never comes runs into the test's own time limit.
Future<void> _until(bool Function() done) async {
  while (!done()) {
    await _pause(10);
  }
}

bool _settled(_Record record) => record.done || record.error != null;

/// A root owner whose first fence meets a close that native still works on.
({
  _Registry registry,
  PracticeAudioLease lease,
  FakePracticeAudioPort port,
  void Function(bool) finish,
})
_lateOwner() {
  var closing = true, clear = true;
  final port = FakePracticeAudioPort()..closingInFlight = () => closing;
  port.clear = () async => clear;
  final lease = PracticeAudioLease(
    port: port,
    closeSettle: const Duration(milliseconds: 30),
    closeSettlePoll: _ms10,
    lateClosePoll: _ms10,
  );
  final user = ValueNotifier<String?>('A');
  final phase = ValueNotifier(MotionIdentityPhase.verified);
  final registry = _Registry();
  final owner = PracticeAudioRootOwner(
    userId: user,
    phase: phase,
    resourceAdmission: registry,
    lease: lease,
    initialLifecycleState: AppLifecycleState.resumed,
    allowDetachedRouteEventsForTest: true,
  );
  addTearDown(() async {
    closing = false;
    clear = true;
    owner.dispose();
    await _pause(50);
    if (lease.phase != PracticeAudioLeasePhase.idle) await lease.recover();
  });
  owner.attachNavigator(PracticeAudioRouteObserver(owner));
  return (
    registry: registry,
    lease: lease,
    port: port,
    finish: (bool released) {
      clear = released;
      closing = false;
    },
  );
}

void main() {
  test('the made-up port answers for one moment', () async {
    var closing = true, clear = true;
    final port = FakePracticeAudioPort()..closingInFlight = () => closing;
    port.clear = () async => clear;
    final reading = port.readAllAudioState();
    // The close ends and its release fails while the reply is on its way.
    closing = false;
    clear = false;
    final state = await reading;
    expect(state.allClear, isFalse);
    expect(state.inputPhase, 'closing');
  });

  test('the drain of a late close waits and then succeeds', () async {
    final it = _lateOwner();
    await _until(() => it.lease.closingLate);
    final record = it.registry.records.single;
    await _pause(100);
    expect(record.done, isFalse);
    expect(record.error, isNull, reason: 'the close is only late');
    it.finish(true);
    await _until(() => _settled(record));
    expect(record.done, isTrue);
    expect(record.error, isNull);
  });

  test('the drain of a late close that fails after all fails', () async {
    final it = _lateOwner();
    await _until(() => it.lease.closingLate);
    it.finish(false);
    final record = it.registry.records.single;
    await _until(() => _settled(record));
    expect(record.done, isFalse);
    expect(record.error, isA<StateError>());
  });

  test('a retry still at work is no proof yet', () async {
    final it = _lateOwner();
    await _until(() => it.lease.closingLate);
    it.finish(false);
    it.port.clear = () async {
      await _pause(60);
      return false;
    };
    final retry = it.lease.recover();
    await _pause(100);
    final record = it.registry.records.single;
    expect(record.done, isFalse);
    await retry;
    await _until(() => _settled(record));
    expect(record.done, isFalse);
    expect(record.error, isA<StateError>());
    // The block is shared by the isolate: the next test starts without it.
    it.port.clear = () async => true;
    expect(
      await it.lease.recover(),
      PracticeAudioReleaseStatus.confirmedClosed,
    );
  });

  for (final (name, slowOpen) in [('an opening', true), ('a close', false)]) {
    test('a native reply to $name that is only late does not block', () async {
      final port = FakePracticeAudioPort();
      if (slowOpen) {
        port.start = (_) => _pause(60);
      } else {
        port.stop = () => _pause(60);
      }
      final lease = PracticeAudioLease(
        port: port,
        operationTimeout: const Duration(milliseconds: 20),
        replyTimeout: const Duration(milliseconds: 500),
      );
      addTearDown(() async {
        await _pause(80);
        if (lease.phase != PracticeAudioLeasePhase.idle) await lease.recover();
      });
      final opened = await lease.acquire(
        PracticeAudioSide.input,
        context: lease.captureContext(),
      );
      expect(opened.status, PracticeAudioAcquireStatus.acquired);
      expect(
        await lease.release(opened.ticket!),
        PracticeAudioReleaseStatus.confirmedClosed,
      );
      expect(lease.phase, PracticeAudioLeasePhase.idle);
    });
  }

  test('the lease the app builds is given the patience for a device', () {
    final root = File(
      'lib/app/audio/practice_audio_root.dart',
    ).readAsStringSync();
    expect(
      root,
      contains('replyTimeout: PracticeAudioLease.deviceReplyTimeout,'),
    );
    expect(
      PracticeAudioLease.deviceReplyTimeout,
      greaterThan(const Duration(seconds: 3)),
    );
  });
}
