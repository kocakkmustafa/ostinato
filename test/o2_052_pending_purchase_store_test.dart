// O2-052 (P2-27): a purchase that waits for approval still waits after the app
// was closed, per account, and it never waits for ever.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:motion_entitlements/motion_entitlements.dart';
import 'package:ostinato/app/account_data_directory.dart';
import 'package:ostinato/app/account_data_operations.dart';
import 'package:ostinato/app/membership_purchase_hub.dart';
import 'package:ostinato/app/pending_purchase_store.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import 'support/o2_059_rig.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late DateTime now;
  final ends = <Future<void> Function()>[];

  setUp(() {
    root = Directory.systemTemp.createTempSync('pending');
    now = DateTime.utc(2026, 12, 26, 12);
  });
  tearDown(() async {
    for (final end in ends) {
      await end();
    }
    ends.clear();
    root.deleteSync(recursive: true);
  });

  File mark(String user) => File(
    '${accountDataDirectory(root, user).path}/'
    '${PendingPurchaseStore.fileName}',
  );
  PendingPurchaseStore kept() => PendingPurchaseStore(root, now: () => now);

  /// One start of the app.
  Future<(MembershipPurchaseHub, FakeStore, FakeServer, SupabaseClient)> start({
    String user = alice,
    bool android = false,
  }) async {
    final client = await clientFor(user);
    final store = FakeStore();
    final server = FakeServer();
    final hub = MembershipPurchaseHub(
      account: FakeAccount(client),
      store: store,
      server: server,
      asksStoreForUnfinished: android,
      pendingStore: kept(),
      now: () => now,
    )..start();
    ends.add(() async {
      hub.dispose();
      await client.dispose();
      await store.controller.close();
    });
    return (hub, store, server, client);
  }

  Future<void> tell(FakeStore store, StorePurchaseKind kind) async {
    store.controller.add(event(kind));
    await pumpEventQueue();
  }

  /// Everything asked of the disk so far is done.
  Future<void> settled(String user) => AccountDataOperations(
    () async => accountDataDirectory(root, user),
  ).run((_) async {});

  Future<bool> waitsAtNextStart({String user = alice}) async {
    await settled(user);
    final (hub, _, _, _) = await start(user: user);
    await hub.recallPending();
    return hub.purchasePending;
  }

  test('it waits after the end of the app, for its own account only; the file '
      'holds a day and nothing else', () async {
    final (hub, store, _, _) = await start();
    await tell(store, StorePurchaseKind.pending);
    expect(hub.purchasePending, isTrue);
    expect(await waitsAtNextStart(), isTrue);
    expect(await waitsAtNextStart(user: bob), isFalse);
    expect(jsonDecode(mark(alice).readAsStringSync()), {
      'schemaVersion': 1,
      'since': '2026-12-26T12:00:00.000Z',
    });
    expect(accountDataDirectory(root, bob).existsSync(), isFalse);
  });

  for (final answer in [Answer.active, Answer.ageRequired]) {
    test('the server answers ($answer): it is gone', () async {
      final (_, store, server, _) = await start();
      await tell(store, StorePurchaseKind.pending);
      server.answer = answer;
      await tell(store, StorePurchaseKind.purchased);
      expect(await waitsAtNextStart(), isFalse);
    });
  }

  test('approved at the next start before the mark was read: gone', () async {
    await kept().note(alice);
    final (hub, store, _, _) = await start();
    await tell(store, StorePurchaseKind.purchased);
    await hub.recallPending();
    expect(hub.purchasePending, isFalse);
    expect(await waitsAtNextStart(), isFalse);
  });

  // A refusal does not say that it was the waiting one: the store also hands
  // over renewals and purchases of another account. A second payment would be
  // worse than a mark that ends by itself.
  test('no answer from the server, an older purchase that is over, or one that '
      'is refused: it stays', () async {
    final (_, store, server, _) = await start();
    await tell(store, StorePurchaseKind.pending);
    for (final answer in [
      Answer.offline,
      Answer.ended,
      Answer.refused,
      Answer.conflict,
    ]) {
      server.answer = answer;
      await tell(store, StorePurchaseKind.purchased);
      expect(await waitsAtNextStart(), isTrue, reason: '$answer');
    }
  });

  for (final kind in [StorePurchaseKind.canceled, StorePurchaseKind.failed]) {
    test('the store says ${kind.name} about the one that waited: gone; about '
        'a newer choice: it stays', () async {
      final (hub, store, _, _) = await start();
      await tell(store, StorePurchaseKind.pending);
      await hub.startPurchase(store.plans.first);
      await tell(store, kind);
      expect(hub.purchasePending, isTrue);
      expect(await waitsAtNextStart(), isTrue);
      await tell(store, kind);
      expect(hub.purchasePending, isFalse);
      expect(await waitsAtNextStart(), isFalse);
    });
  }

  test('the purchase of another account is offered to the next person: theirs '
      'still waits', () async {
    await kept().note(bob);
    final (hub, store, server, client) = await start();
    server.answer = Answer.conflict;
    await tell(store, StorePurchaseKind.purchased);
    await client.auth.setInitialSession(sessionOf(bob));
    await hub.recallPending();
    await hub.catchUp(force: true);
    await pumpEventQueue();
    expect(server.asked, hasLength(2), reason: 'asked for bob too');
    expect(hub.purchasePending, isTrue);
    expect(await waitsAtNextStart(user: bob), isTrue);
  });

  test('the choice of the person before is canceled: the one of this person '
      'still waits', () async {
    await kept().note(bob);
    final (hub, store, _, client) = await start();
    await hub.startPurchase(store.plans.first);
    await client.auth.setInitialSession(sessionOf(bob));
    await hub.recallPending();
    await tell(store, StorePurchaseKind.canceled);
    expect(hub.purchasePending, isTrue);
    expect(await waitsAtNextStart(user: bob), isTrue);
  });

  test('Google Play is asked at the start: named again it stays, not named it '
      'is gone', () async {
    await kept().note(alice);
    final (hub, store, _, _) = await start(android: true);
    store.held = [event(StorePurchaseKind.pending)];
    await hub.catchUp(force: true);
    expect(hub.purchasePending, isTrue);
    store.held = [];
    await hub.catchUp(force: true);
    expect(hub.purchasePending, isFalse);
    expect(await waitsAtNextStart(), isFalse);
  });

  test('the App Store never tells a refusal: it ends by itself', () async {
    await kept().note(alice);
    now = now.add(PendingPurchaseStore.longest - const Duration(minutes: 1));
    expect(await waitsAtNextStart(), isTrue);
    now = now.add(const Duration(minutes: 1));
    expect(await waitsAtNextStart(), isFalse);
    expect(mark(alice).existsSync(), isFalse);
  });

  for (final (name, text) in [
    ('not JSON', '{"since'),
    ('no day', '{"schemaVersion":1}'),
    ('a list', '[]'),
    ('a day to come', '{"schemaVersion":1,"since":"2099-01-01T00:00:00Z"}'),
  ]) {
    test('a mark that cannot be read ($name) waits, and ends too', () async {
      mark(alice)
        ..createSync(recursive: true)
        ..writeAsStringSync(text);
      expect(await waitsAtNextStart(), isTrue);
      now = now.add(PendingPurchaseStore.longest);
      expect(await waitsAtNextStart(), isFalse);
    });
  }

  test(
    'a phone that cannot write: it waits in this run, nothing breaks',
    () async {
      File('${root.path}/accounts').writeAsStringSync('in the way');
      final (hub, store, _, _) = await start();
      await tell(store, StorePurchaseKind.pending);
      await settled(alice);
      expect(hub.purchasePending, isTrue);
    },
  );

  test('it leaves with the data of the account', () async {
    final (_, store, _, _) = await start();
    await tell(store, StorePurchaseKind.pending);
    await settled(alice);
    await AccountDataOperations.delete(accountDataDirectory(root, alice));
    expect(mark(alice).existsSync(), isFalse);
    await tell(store, StorePurchaseKind.pending);
    await settled(alice);
    expect(mark(alice).existsSync(), isFalse, reason: 'and stays away');
  });
}
