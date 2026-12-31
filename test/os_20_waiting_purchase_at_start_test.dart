// OS-20: what the store says about a waiting purchase while the app starts and
// what the disk still holds are put together the same way in every order.
import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:motion_entitlements/motion_entitlements.dart';
import 'package:ostinato/app/account_data_directory.dart';
import 'package:ostinato/app/account_data_operations.dart';
import 'package:ostinato/app/membership_purchase_hub.dart';
import 'package:ostinato/app/pending_purchase_store.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import 'support/o2_059_rig.dart';

/// One start of the app on a phone that asks the store.
class _Run {
  _Run(this.hub, this.store, this.server, this.client, this.disk);

  final MembershipPurchaseHub hub;
  final FakeStore store;
  final FakeServer server;
  final SupabaseClient client;
  final _Disk disk;
  final said = <MembershipPurchaseOutcome>[];

  Future<void> tell(StorePurchaseKind kind, {String handle = 'local-1'}) async {
    store.controller.add(event(kind, handle: handle));
    await pumpEventQueue();
  }
}

/// The real files; while [gate] is set, what was read arrives after it.
class _Disk extends PendingPurchaseStore {
  _Disk(super.supportRoot, {super.now});

  Completer<void>? gate;
  final _read = Completer<void>();

  /// The first read has its answer from the file.
  Future<void> get read => _read.future;

  @override
  Future<bool> waits(String accountUserId) async {
    final answer = await super.waits(accountUserId);
    if (!_read.isCompleted) _read.complete();
    await gate?.future;
    return answer;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  final now = DateTime.utc(2026, 12, 31, 12);
  final ends = <Future<void> Function()>[];

  setUp(() => root = Directory.systemTemp.createTempSync('at_start'));
  tearDown(() async {
    for (final end in ends) {
      await end();
    }
    ends.clear();
    root.deleteSync(recursive: true);
  });

  _Disk disk() => _Disk(root, now: () => now);

  Future<_Run> start() async {
    final client = await clientFor(alice);
    final store = FakeStore();
    final server = FakeServer();
    final kept = disk();
    final hub = MembershipPurchaseHub(
      account: FakeAccount(client),
      store: store,
      server: server,
      asksStoreForUnfinished: true,
      pendingStore: kept,
      now: () => now,
    )..start();
    final run = _Run(hub, store, server, client, kept);
    hub.outcomes.listen(run.said.add);
    ends.add(() async {
      hub.dispose();
      await client.dispose();
      await store.controller.close();
    });
    return run;
  }

  /// What the disk holds once everything asked of it is done.
  Future<bool> onDisk([String user = alice]) async {
    await AccountDataOperations(
      () async => accountDataDirectory(root, user),
    ).run((_) async {});
    return disk().waits(user);
  }

  for (final marked in [false, true]) {
    final before = marked ? 'a mark of an earlier run' : 'an empty disk';

    test('$before, named while the disk is read: it waits, here and at the '
        'next start; not named at the next question it is gone', () async {
      if (marked) await disk().note(alice);
      final run = await start();
      final gate = run.disk.gate = Completer<void>();
      final asking = run.hub.catchUp(force: true);
      await run.disk.read;
      await run.tell(StorePurchaseKind.pending);
      expect(run.store.restores, 0, reason: 'the question comes after it');
      gate.complete();
      await asking;
      expect(run.store.restores, 1);
      expect(run.hub.purchasePending, isTrue);
      expect(await onDisk(), isTrue);

      await run.hub.catchUp();
      expect(run.store.restores, 2, reason: 'a waiting one is always asked');
      expect(run.hub.purchasePending, isFalse);
      expect(await onDisk(), isFalse);
    });

    test('$before, named while the store answers: it waits', () async {
      if (marked) await disk().note(alice);
      final run = await start();
      final gate = run.store.restoreGate = Completer<void>();
      final asking = run.hub.catchUp(force: true);
      while (run.store.restores == 0) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
      await run.tell(StorePurchaseKind.pending);
      gate.complete();
      await asking;
      expect(run.hub.purchasePending, isTrue);
      expect(await onDisk(), isTrue);
    });
  }

  test('named while an unsettled purchase is sent at the start: it '
      'waits', () async {
    final run = await start();
    run.server.answer = Answer.offline;
    await run.tell(StorePurchaseKind.purchased);
    final gate = run.server.gate = Completer<void>();
    final asking = run.hub.catchUp(force: true);
    await pumpEventQueue();
    expect(run.server.asked, hasLength(2));
    await run.tell(StorePurchaseKind.pending);
    gate.complete();
    await asking;
    expect(run.store.restores, 1);
    expect(run.hub.purchasePending, isTrue);
    expect(await onDisk(), isTrue);
  });

  test('named after the answer: it waits', () async {
    final run = await start();
    await run.hub.catchUp(force: true);
    await run.tell(StorePurchaseKind.pending);
    expect(run.hub.purchasePending, isTrue);
    expect(await onDisk(), isTrue);
  });

  test('named once by itself and once in the answer: it waits, and nobody '
      'hears that it is over', () async {
    final run = await start();
    run.store.held = [event(StorePurchaseKind.pending, handle: 'local-2')];
    final gate = run.disk.gate = Completer<void>();
    final asking = run.hub.catchUp(force: true);
    await run.disk.read;
    await run.tell(StorePurchaseKind.pending);
    await run.tell(StorePurchaseKind.pending);
    gate.complete();
    await asking;
    await pumpEventQueue();
    expect(run.hub.purchasePending, isTrue);
    expect(await onDisk(), isTrue);
    expect(
      [for (final o in run.said) o.update.localHandle],
      ['local-1', 'local-1', 'local-2'],
    );
  });

  test('a second question joins the one that runs: named before it, it '
      'waits', () async {
    final run = await start();
    final gate = run.store.restoreGate = Completer<void>();
    final first = run.hub.catchUp(force: true);
    while (run.store.restores == 0) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    await run.tell(StorePurchaseKind.pending);
    await run.hub.catchUp(force: true);
    gate.complete();
    await first;
    expect(run.store.restores, 2);
    expect(run.hub.purchasePending, isTrue);
    expect(await onDisk(), isTrue);
  });

  test('approved while the disk is read: the mark is gone, the membership '
      'opens once', () async {
    await disk().note(alice);
    final run = await start();
    final gate = run.disk.gate = Completer<void>();
    final asking = run.hub.catchUp(force: true);
    await run.disk.read;
    await run.tell(StorePurchaseKind.pending);
    await run.tell(StorePurchaseKind.purchased);
    gate.complete();
    await asking;
    expect(run.hub.purchasePending, isFalse);
    expect(run.hub.hasUnsettled, isFalse);
    expect(run.store.completed, ['local-1']);
    expect(await onDisk(), isFalse);
  });

  test('the app ends before the mark is written: the next start asks and '
      'knows it', () async {
    // The store named it, nothing reached the disk.
    expect(await onDisk(), isFalse);
    final run = await start();
    run.store.held = [event(StorePurchaseKind.pending)];
    await run.hub.catchUp(force: true);
    expect(run.hub.purchasePending, isTrue);
    expect(await onDisk(), isTrue);
  });

  test('the app ends while the store answers: the mark stays', () async {
    await disk().note(alice);
    final run = await start();
    final gate = run.store.restoreGate = Completer<void>();
    final asking = run.hub.catchUp(force: true);
    while (run.store.restores == 0) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    run.hub.dispose();
    run.store.held = [event(StorePurchaseKind.pending)];
    gate.complete();
    await asking;
    expect(await onDisk(), isTrue);
  });

  test('another person signs in while the store answers: the mark of the first '
      'one stays until their own question', () async {
    await disk().note(alice);
    final run = await start();
    final gate = run.store.restoreGate = Completer<void>();
    final asking = run.hub.catchUp(force: true);
    while (run.store.restores == 0) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    await run.client.auth.setInitialSession(sessionOf(bob));
    gate.complete();
    await asking;
    expect(run.hub.purchasePending, isFalse, reason: 'not of this person');
    expect(await onDisk(), isTrue);

    await run.client.auth.setInitialSession(sessionOf(alice));
    expect(run.hub.purchasePending, isTrue);
    await run.hub.catchUp(force: true);
    expect(run.hub.purchasePending, isFalse);
    expect(await onDisk(), isFalse);
  });

  test('another person signs in while the disk is read: only the one the store '
      'named waits', () async {
    final run = await start();
    final gate = run.disk.gate = Completer<void>();
    final asking = run.hub.catchUp(force: true);
    await run.disk.read;
    await run.tell(StorePurchaseKind.pending);
    await run.client.auth.setInitialSession(sessionOf(bob));
    gate.complete();
    await asking;
    expect(run.hub.purchasePending, isFalse);
    expect(await onDisk(bob), isFalse);
    expect(await onDisk(), isTrue);
  });
}
