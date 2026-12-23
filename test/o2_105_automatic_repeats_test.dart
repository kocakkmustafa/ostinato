// O2-105: what the app repeats by itself, and what it never does. The rules:
// docs/sync/O2-088-D-phone-sync.md, "Repeats without a limit".
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:motion_entitlements/motion_entitlements.dart';
import 'package:ostinato/app/membership_purchase_hub.dart';
import 'package:ostinato/app/sync/progress_sync.dart';

import 'support/o2_059_rig.dart';
import 'support/progress_sync_rig.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('progress', () {
    setUpAll(loadRustForSync);

    List<Map<String, dynamic>> pushed(FakeProgressService service) => [
      for (final r in service.requests)
        if (r.request['action'] == 'push')
          ...(r.request['operations'] as List).cast<Map<String, dynamic>>(),
    ];

    test('stored, but the answer is lost: the repeat reads first and sends '
        'nothing again', () async {
      final service = FakeProgressService();
      final a = Phone(service);
      await a.sync.setOn(true);
      await a.play(lesson1);
      service.after = (request, answer) => request['action'] == 'push'
          ? throw const SocketException('cut')
          : answer;
      await a.sync.sync();
      expect(a.sync.status.phase, ProgressSyncPhase.waiting);
      expect(service.pushes, 1);
      final stored = service.of(anna)[lesson1]!['versionTag'];

      a.timer!.fire();
      await a.sync.sync();
      expect(service.pushes, 1, reason: 'the account already has it');
      expect(service.of(anna)[lesson1]!['versionTag'], stored);
      expect(service.runs(anna, lesson1), 1);
      expect(a.sync.status.phase, ProgressSyncPhase.upToDate);
      expect(a.timer, isNull);
    });

    test('never stored: every repeat names the state it was built on, and it '
        'counts once', () async {
      final service = FakeProgressService();
      final a = Phone(service);
      await a.sync.setOn(true);
      await a.play(lesson1);
      await a.sync.sync();
      final base = service.of(anna)[lesson1]!['versionTag'];
      await a.play(lesson1);
      service.before = (_, request) => request['action'] == 'push'
          ? throw const SocketException('cut')
          : null;
      for (var i = 0; i < 5; i++) {
        a.timer?.fire();
        await a.sync.sync();
      }
      service.before = null;
      a.timer!.fire();
      await a.sync.sync();
      final sent = pushed(service).skip(1).toList();
      expect(sent.length, greaterThanOrEqualTo(6));
      expect({for (final op in sent) op['baseTag']}, {base});
      expect(service.runs(anna, lesson1), 2);

      expect({
        for (final op in sent) op['operationId'],
      }, hasLength(sent.length));

      // The last request once more: known by its id. An earlier one, late: it
      // was built on an older state. Neither writes anything.
      final stored = service.of(anna)[lesson1]!['versionTag'];
      expect(service.store(anna, sent.last)['outcome'], 'applied');
      expect(service.store(anna, sent.first)['outcome'], 'conflict');
      expect(service.of(anna)[lesson1]!['versionTag'], stored);
      expect(service.runs(anna, lesson1), 2);
    });
  });

  test('a payment is never repeated by the app; only its proof is sent '
      'again', () async {
    final client = await clientFor(alice);
    final store = FakeStore();
    final server = FakeServer()..answer = Answer.offline;
    final hub = MembershipPurchaseHub(
      account: FakeAccount(client),
      store: store,
      server: server,
      asksStoreForUnfinished: true,
    )..start();
    addTearDown(() async {
      hub.dispose();
      await client.dispose();
      await store.controller.close();
    });
    store.controller.add(event(StorePurchaseKind.purchased));
    await pumpEventQueue();
    for (var i = 0; i < 20; i++) {
      await hub.catchUp(force: true);
      await pumpEventQueue();
    }
    expect(store.bought, isEmpty);
    expect(hub.hasUnsettled, isTrue);
    expect(server.asked.length, greaterThan(1));
    expect({for (final e in server.asked) e.transactionId}, {'purchase-1'});

    server.answer = Answer.active;
    await hub.catchUp(force: true);
    await pumpEventQueue();
    expect(store.bought, isEmpty);
    expect(store.completed, ['local-1']);
    expect(hub.hasUnsettled, isFalse);
  });
}
