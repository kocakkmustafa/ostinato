// O2-059: a purchase that was paid for is never lost and never bought twice:
// refused because the age is missing, approved much later, finished while the
// app was closed, refunded.
import 'dart:async';
import 'dart:io' show Directory;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motion_account/motion_account.dart';
import 'package:motion_entitlements/motion_entitlements.dart';
import 'package:ostinato/app/account_connection.dart';
import 'package:ostinato/app/membership_offers.dart';
import 'package:ostinato/app/membership_purchase_hub.dart';
import 'package:ostinato/app/motion_account_bootstrap.dart';
import 'package:ostinato/app/ostinato_membership_page.dart';
import 'package:ostinato/app/pending_purchase_store.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'support/account_delete_fixture.dart';
import 'support/o2_059_rig.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SupabaseClient client;
  late FakeAccount account;
  late FakeStore store;
  late FakeServer server;
  late MembershipPurchaseHub hub;
  late List<MembershipPurchaseOutcome> seen;
  late DateTime now;
  var opened = 0;

  Future<void> make({String? user = alice, bool android = false}) async {
    client = await clientFor(user);
    account = FakeAccount(client);
    store = FakeStore();
    server = FakeServer();
    now = DateTime.utc(2026, 12, 23, 12);
    opened = 0;
    hub = MembershipPurchaseHub(
      account: account,
      store: store,
      server: server,
      asksStoreForUnfinished: android,
      onOpened: () => opened++,
      now: () => now,
    )..start();
    seen = [];
    hub.outcomes.listen(seen.add);
  }

  tearDown(() {
    // Not awaited: a widget test made them in its own (stopped) time.
    hub.dispose();
    unawaited(client.dispose());
    unawaited(store.controller.close());
  });

  Future<void> deliver(StorePurchaseUpdate update) async {
    store.controller.add(update);
    await pumpEventQueue();
  }

  group('the age is missing', () {
    test('kept, sent again after the age is stated, finished once', () async {
      await make();
      server.answer = Answer.ageRequired;
      await deliver(event(StorePurchaseKind.purchased));
      expect(seen.single.ageRequired, isTrue);
      expect(seen.single.verified, isNull);
      expect(seen.single.failed, isNot(true));
      expect(hub.ageRequired, isTrue);
      expect(hub.hasUnsettled, isTrue);
      expect(store.completed, isEmpty, reason: 'the store still holds it');
      expect(opened, 0);

      server.answer = Answer.active;
      await hub.sendKept();
      await pumpEventQueue();
      expect(seen.last.verified, isNotNull);
      expect(store.completed, ['local-1']);
      expect(store.bought, isEmpty, reason: 'nothing is paid again');
      expect(hub.ageRequired, isFalse);
      expect(hub.hasUnsettled, isFalse);
      expect(opened, 1);

      await hub.sendKept();
      expect(server.asked, hasLength(2), reason: 'settled: not sent again');
      expect(
        [for (final e in server.asked) e.restoreRequested],
        [false, false],
        reason: 'sending again is not "Restore purchases"',
      );
    });

    test('still no age: refused again and still kept', () async {
      await make();
      server.answer = Answer.ageRequired;
      await deliver(event(StorePurchaseKind.purchased));
      await hub.sendKept();
      expect(hub.ageRequired, isTrue);
      expect(store.completed, isEmpty);
    });

    test('no connection while it is sent again: kept', () async {
      await make();
      server.answer = Answer.ageRequired;
      await deliver(event(StorePurchaseKind.purchased));
      server.answer = Answer.offline;
      await hub.sendKept();
      await pumpEventQueue();
      expect(seen.last.failed, isTrue);
      expect(hub.hasUnsettled, isTrue);
      server.answer = Answer.active;
      await hub.sendKept();
      expect(store.completed, ['local-1']);
    });

    test('the store hands the same purchase over again: one purchase, the '
        'newest event is finished', () async {
      await make();
      server.answer = Answer.ageRequired;
      await deliver(event(StorePurchaseKind.purchased));
      await deliver(event(StorePurchaseKind.purchased, handle: 'local-2'));
      server.answer = Answer.active;
      await hub.sendKept();
      expect(server.asked, hasLength(3));
      expect(store.completed, ['local-2']);
    });

    test('"Restore purchases" settles it without an age', () async {
      await make();
      server.answer = Answer.ageRequired;
      await deliver(event(StorePurchaseKind.purchased));
      store.held = [event(StorePurchaseKind.restored, handle: 'local-2')];
      await hub.restore();
      await pumpEventQueue();
      expect(store.completed, ['local-2']);
      expect(hub.hasUnsettled, isFalse);
    });

    test('another account never sends it', () async {
      await make();
      server.answer = Answer.ageRequired;
      await deliver(event(StorePurchaseKind.purchased));
      await client.auth.setInitialSession(sessionOf(bob));
      expect(hub.ageRequired, isFalse);
      await hub.sendKept();
      expect(server.asked, hasLength(1));
      await client.auth.setInitialSession(sessionOf(alice));
      expect(hub.ageRequired, isTrue);
    });

    test('two askers at once send it once', () async {
      await make();
      server.answer = Answer.ageRequired;
      await deliver(event(StorePurchaseKind.purchased));
      server
        ..answer = Answer.active
        ..gate = Completer<void>();
      final both = Future.wait([hub.sendKept(), hub.sendKept()]);
      await pumpEventQueue();
      server.gate!.complete();
      await both;
      expect(server.asked, hasLength(2));
    });
  });

  group('no last word from the server', () {
    test('an outage keeps the purchase, a refusal does not', () async {
      await make();
      server.answer = Answer.offline;
      await deliver(event(StorePurchaseKind.purchased));
      expect(hub.hasUnsettled, isTrue);
      server.answer = Answer.refused;
      await hub.sendKept();
      await pumpEventQueue();
      expect(seen.last.failed, isTrue);
      expect(hub.hasUnsettled, isFalse);
    });

    testWidgets('a server that never answers: kept after the limit, a late '
        'answer finishes nothing', (t) async {
      await make();
      server.gate = Completer<void>();
      store.controller.add(event(StorePurchaseKind.purchased));
      await t.pump(const Duration(seconds: 29));
      expect(seen, isEmpty);
      await t.pump(const Duration(seconds: 2));
      expect(seen.single.failed, isTrue);
      expect(hub.hasUnsettled, isTrue);
      server.gate!.complete();
      await t.pump();
      expect(store.completed, isEmpty);

      server.gate = null;
      unawaited(hub.sendKept());
      await t.pump();
      expect(store.completed, ['local-1']);
    });
  });

  group('the check that is running', () {
    test('counts as unsettled from the first moment', () async {
      await make();
      server.gate = Completer<void>();
      store.controller.add(event(StorePurchaseKind.purchased));
      await pumpEventQueue();
      expect(hub.hasUnsettled, isTrue);
      final waits = hub.sendKept();
      server.gate!.complete();
      await waits;
      expect(server.asked, hasLength(1), reason: 'joined, not sent twice');
      expect(hub.hasUnsettled, isFalse);
    });

    test('the age is stated while it runs: sent again', () async {
      await make();
      server
        ..answer = Answer.ageRequired
        ..gate = Completer<void>();
      store.controller.add(event(StorePurchaseKind.purchased));
      await pumpEventQueue();
      final joined = hub.sendKept();
      server.answer = Answer.active;
      final stated = hub.sendKept(again: true);
      server.gate!.complete();
      await joined;
      await stated;
      expect(hub.ageRequired, isFalse);
      expect(store.completed, ['local-1']);
      expect(opened, 1);
    });

    test('the purchase of another account is offered once to the next '
        'account that signs in', () async {
      await make();
      await client.auth.setInitialSession(sessionOf(bob));
      server.answer = Answer.conflict;
      await deliver(event(StorePurchaseKind.purchased));
      expect(seen.single.conflict, isTrue);
      expect(hub.hasUnsettled, isFalse);
      await hub.catchUp();
      expect(server.asked, hasLength(1), reason: 'bob has heard it');
      await client.auth.setInitialSession(sessionOf(alice));
      server.answer = Answer.active;
      await hub.catchUp(force: true);
      expect(server.asked, hasLength(2));
      expect(store.completed, ['local-1']);
      expect(opened, 1);
    });

    test('an older purchase that is over leaves the waiting one', () async {
      await make();
      await deliver(event(StorePurchaseKind.pending));
      server.answer = Answer.ended;
      await deliver(event(StorePurchaseKind.restored));
      await deliver(event(StorePurchaseKind.purchased, purchase: 'purchase-2'));
      expect(hub.purchasePending, isTrue);
    });

    test('the same purchase twice at once: one check after the other, the '
        'last answer stands', () async {
      await make();
      server
        ..answer = Answer.ageRequired
        ..gate = Completer<void>();
      store.controller.add(event(StorePurchaseKind.purchased));
      await pumpEventQueue();
      store.controller.add(
        event(StorePurchaseKind.purchased, handle: 'local-2'),
      );
      await pumpEventQueue();
      expect(server.asked, hasLength(1));
      server.answer = Answer.active;
      server.gate!.complete();
      await pumpEventQueue();
      expect(server.asked, hasLength(2));
      expect(hub.ageRequired, isFalse);
      expect(hub.hasUnsettled, isFalse);
    });

    test('Google Play is slow: a waiting purchase stays named until the '
        'answer, then a refused one is gone and the page hears it', () async {
      await make(android: true);
      await deliver(event(StorePurchaseKind.pending));
      final gate = store.restoreGate = Completer<void>();
      final asking = hub.catchUp();
      await pumpEventQueue();
      expect(hub.purchasePending, isTrue);
      seen.clear();
      gate.complete();
      await asking;
      await pumpEventQueue();
      expect(hub.purchasePending, isFalse);
      expect(seen, hasLength(1));
    });
  });

  group('the store does not take the "finished"', () {
    testWidgets('it hangs: nobody waits for ever, the app asks the server, '
        'the store is told again on the return', (t) async {
      await make();
      store.completeGate = Completer<void>();
      store.controller.add(event(StorePurchaseKind.purchased));
      await t.pump(const Duration(seconds: 31));
      await t.pump();
      expect(hub.hasUnsettled, isFalse);
      expect(seen.single.ended, isTrue);
      expect(opened, 1);
      store.completeGate = null;
      unawaited(hub.catchUp());
      await t.pump();
      expect(store.completed, ['local-1']);
      unawaited(hub.catchUp());
      await t.pump();
      expect(store.completed, hasLength(1));
    });

    test('it says that it was finished before: not told again', () async {
      await make();
      store.completeError = StateError('no longer available');
      await deliver(event(StorePurchaseKind.purchased));
      expect(hub.hasUnsettled, isFalse);
      expect(opened, 1);
      await hub.catchUp();
      expect(server.asked, hasLength(1));
    });
  });

  group('refund and end', () {
    test('the clock of the phone is behind: settled and finished, the app is '
        'told to ask the server', () async {
      await make();
      server.verifiedAt = now.add(const Duration(seconds: 3));
      await deliver(event(StorePurchaseKind.purchased));
      expect(store.completed, ['local-1']);
      expect(hub.hasUnsettled, isFalse, reason: 'never sent for ever');
      expect(seen.single.verified, isNull);
      expect(seen.single.ended, isTrue);
      expect(opened, 1);
    });

    test('the account changes while the server answers: nothing is '
        'finished', () async {
      await make();
      server.gate = Completer<void>();
      store.controller.add(event(StorePurchaseKind.purchased));
      await pumpEventQueue();
      await client.auth.setInitialSession(sessionOf(bob));
      server.gate!.complete();
      await pumpEventQueue();
      expect(store.completed, isEmpty);
      expect(seen, isEmpty, reason: 'nothing to say to bob');
      expect(opened, 0);
      expect(hub.hasUnsettled, isFalse, reason: 'not the purchase of bob');
      await client.auth.setInitialSession(sessionOf(alice));
      expect(hub.hasUnsettled, isTrue);
    });

    test('a purchase that is over: said as such, finished, opens '
        'nothing', () async {
      await make();
      server.answer = Answer.ended;
      await deliver(event(StorePurchaseKind.purchased));
      expect(seen.single.ended, isTrue);
      expect(seen.single.verified, isNull);
      expect(store.completed, ['local-1']);
      expect(hub.hasUnsettled, isFalse);
      expect(opened, 0);
    });
  });

  group('approval', () {
    test('pending, then approved later', () async {
      await make();
      await deliver(event(StorePurchaseKind.pending));
      expect(hub.purchasePending, isTrue);
      expect(server.asked, isEmpty);
      await deliver(event(StorePurchaseKind.purchased));
      expect(hub.purchasePending, isFalse);
      expect(opened, 1);
      expect(store.completed, ['local-1']);
    });

    test('approved while the app was closed, App Store: handed over at launch, '
        'the store is not asked', () async {
      await make();
      await hub.catchUp(force: true);
      expect(store.restores, 0);
      await deliver(event(StorePurchaseKind.purchased));
      expect(opened, 1);
    });

    test('approved while the app was closed, Google Play: the app asks at '
        'launch, and this is not "Restore purchases"', () async {
      await make(android: true);
      store.held = [event(StorePurchaseKind.restored)];
      await hub.catchUp(force: true);
      await pumpEventQueue();
      expect(store.restores, 1);
      expect(server.asked.single.restoreRequested, isFalse);
      expect(seen.single.unasked, isTrue);
      expect(seen.single.verified, isNotNull);
      expect(store.completed, ['local-1']);
      expect(opened, 1);
    });

    test('Google Play is not asked all the time, but at once while a purchase '
        'waits for approval', () async {
      await make(android: true);
      await hub.catchUp(force: true);
      await hub.catchUp();
      expect(store.restores, 1);
      now = now.add(MembershipPurchaseHub.catchUpPause);
      await hub.catchUp();
      expect(store.restores, 2);
      await deliver(event(StorePurchaseKind.pending));
      await hub.catchUp();
      expect(store.restores, 3);
    });

    test('Google Play that is not there is asked again on the next '
        'return', () async {
      await make(android: true);
      store.restoreError = StateError('billing unavailable');
      await hub.catchUp(force: true);
      store.restoreError = null;
      await hub.catchUp();
      expect(store.restores, 2);
    });

    test('a remembered member is asked for at launch only, a signed-out '
        'phone never', () async {
      await make(android: true);
      account.remembered = true;
      await hub.catchUp();
      expect(store.restores, 0);
      await hub.catchUp(force: true);
      expect(store.restores, 1, reason: 'the answer may be days old');
      await client.auth.setInitialSession(sessionOf(bob));
      hub.dispose();
      await client.dispose();
      await store.controller.close();
      await make(user: null, android: true);
      await hub.catchUp(force: true);
      expect(store.restores, 0);
    });

    test(
      'arrived while nobody was signed in: sent after the sign-in',
      () async {
        await make(user: null);
        await deliver(event(StorePurchaseKind.purchased));
        expect(server.asked, isEmpty);
        await client.auth.setInitialSession(sessionOf(alice));
        await hub.catchUp(force: true);
        expect(server.asked, hasLength(1));
        expect(store.completed, ['local-1']);
      },
    );
  });

  group('the question before the payment', () {
    setUp(make);

    test('without a check the server decides after the payment', () async {
      expect(await hub.mayPurchase(), NewPurchasePermission.allowed);
    });

    test('a check that breaks is not a yes', () async {
      final broken = MembershipPurchaseHub(
        account: account,
        store: store,
        server: server,
        purchaseCheck: _BrokenCheck(),
      );
      expect(await broken.mayPurchase(), NewPurchasePermission.unknown);
      broken.dispose();
    });
  });

  group('prices', () {
    setUp(make);
    List<String> shown(List<StoreProductRef> plans) => [
      for (final p in sellableOffers(plans)) '${p.planId} ${p.localizedPrice}',
    ];

    test('the two durations with their own prices', () {
      expect(shown([plan('monthly', '₺149,99'), plan('yearly', '₺999,99')]), [
        'monthly ₺149,99',
        'yearly ₺999,99',
      ]);
    });

    test('a plan without a price is not sold', () {
      for (final missing in ['', '  ', '—', '₺', '₺0,00', '٠٫٠٠ ر.س.']) {
        expect(shown([plan('monthly', missing), plan('yearly', '₺999,99')]), [
          'yearly ₺999,99',
        ], reason: '"$missing"');
      }
    });

    test('two currencies in one answer: nothing is sold', () {
      for (final (a, b) in [
        ('₺149,99', r'$39.99'),
        (r'US$4.99', r'CA$39.99'),
        ('CHF 5.00', 'EUR 45.00'),
        ('49,99 zł', '399,00 kr'),
        ('49,99 zł', '€39,99'),
      ]) {
        expect(
          shown([plan('monthly', a), plan('yearly', b)]),
          isEmpty,
          reason: '$a / $b',
        );
      }
    });

    test('one currency, written as the stores write it', () {
      for (final (a, b) in [
        (r'$4.99', r'$1,039.99'),
        (r'US$4.99', r'US$39.99'),
        ('4,99 €', '1 039,99 €'),
        ('Rp 49ribu', 'Rp 1,2 juta'),
        ('49,99 zł', '399,00 zł'),
        ('¥600', '¥5,000'),
        ('₹449', '₹3,999'),
        ('٢٤٫٩٩ ر.س.', '١٩٩٫٩٩ ر.س.'),
        ('CHF 5.00', 'CHF 45.00'),
      ]) {
        expect(
          shown([plan('monthly', a), plan('yearly', b)]),
          hasLength(2),
          reason: '$a / $b',
        );
      }
    });

    test('Motion+ and unknown durations are never shown', () {
      expect(
        shown([
          plan(
            'monthly',
            '₺1,00',
            productId: 'com.yulalab.ostinato.motionplus.monthly',
          ),
          plan('weekly', '₺49,99'),
          plan('monthly', '₺149,99'),
        ]),
        ['monthly ₺149,99'],
      );
    });
  });

  group('the app wires it', () {
    setUp(make);

    for (final android in [true, false]) {
      testWidgets(
        'launch and return '
        '(${android ? 'Google Play' : 'App Store'})',
        (t) async {
          final h = (await t.runAsync(AccountDeleteFixture.create))!;
          final check = FakeCheck();
          final wiredStore = FakeStore();
          final connection = (await t.runAsync<AccountConnection>(
            () async => bindMotionAccountRuntime(
              h.runtime,
              deletionCoordinator: h.coordinator,
              clearLocalData: (_) async {},
              purchaseAdapter: wiredStore,
              purchaseServer: server,
              purchaseCheck: check,
            ),
          ))!;
          connection.startPurchaseListener!();
          connection.startPurchaseListener!();
          await t.runAsync(pumpEventQueue);
          // The App Store hands a finished purchase over by itself.
          expect(wiredStore.restores, android ? 1 : 0);
          expect(wiredStore.controller.hasListener, isTrue);
          expect(connection.membershipOpened!.value, 0);
          server.answer = Answer.offline;
          wiredStore.controller.add(event(StorePurchaseKind.purchased));
          await t.runAsync(pumpEventQueue);
          expect(server.asked, hasLength(1));
          server.answer = Answer.active;

          t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
          t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
          await t.runAsync(pumpEventQueue);
          expect(
            wiredStore.restores,
            android ? 1 : 0,
            reason: 'not asked again within five minutes',
          );
          expect(server.asked, hasLength(2), reason: 'the kept one is sent');

          connection.disposeBinding!();
          expect(wiredStore.controller.hasListener, isFalse);
          await t.runAsync(() async {
            await h.close(runtimeAlreadyDisposed: true);
            await wiredStore.controller.close();
          });
        },
        variant: TargetPlatformVariant.only(
          android ? TargetPlatform.android : TargetPlatform.iOS,
        ),
      );
    }

    testWidgets('a purchase that waits is kept in the folder of its '
        'account', (t) async {
      await t.runAsync(() async {
        final h = await AccountDeleteFixture.create();
        final root = Directory.systemTemp.createTempSync('wired');
        final wiredStore = FakeStore();
        final connection = bindMotionAccountRuntime(
          h.runtime,
          deletionCoordinator: h.coordinator,
          clearLocalData: (_) async {},
          purchaseAdapter: wiredStore,
          purchaseServer: server,
          supportDirectory: root,
        );
        connection.startPurchaseListener!();
        // Google Play is asked at launch, after the app has read the disk. A
        // purchase named before that question is over when the store then
        // does not name it again: wait for the question itself.
        await _until(() async => wiredStore.restores > 0);
        await pumpEventQueue();
        wiredStore.controller.add(event(StorePurchaseKind.pending));
        final user = h.runtime.account.currentUser!.id;
        // The mark goes to the disk: wait for the write, not for a turn of the
        // event queue. Without it the line below says so.
        final store = PendingPurchaseStore(root);
        await _until(() => store.waits(user));
        expect(await store.waits(user), isTrue);
        connection.disposeBinding!();
        await h.close(runtimeAlreadyDisposed: true);
        await wiredStore.controller.close();
        root.deleteSync(recursive: true);
      });
    });

    testWidgets('production asks the server before a payment, and an age '
        'stated on the account page sends the kept purchase', (t) async {
      final h = (await t.runAsync(AccountDeleteFixture.create))!;
      final wiredStore = FakeStore();
      final connection = (await t.runAsync<AccountConnection>(
        () async => bindMotionAccountRuntime(
          h.runtime,
          deletionCoordinator: h.coordinator,
          clearLocalData: (_) async {},
          parentalConsentEnabled: false,
          purchaseAdapter: wiredStore,
          purchaseServer: server,
        ),
      ))!;
      connection.startPurchaseListener!();
      late BuildContext host;
      await t.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              host = context;
              return const SizedBox();
            },
          ),
        ),
      );
      final page =
          connection.membershipPageBuilder!(host) as OstinatoMembershipPage;
      final check = page.purchaseHub!.purchaseCheck;
      expect(
        check,
        isA<SupabaseNewPurchaseCheck>().having(
          (c) => c.appId,
          'app',
          'ostinato',
        ),
      );

      server.answer = Answer.ageRequired;
      wiredStore.controller.add(event(StorePurchaseKind.purchased));
      await t.runAsync(pumpEventQueue);
      expect(page.purchaseHub!.ageRequired, isTrue);

      await t.pumpWidget(
        MaterialApp(home: Builder(builder: connection.pageBuilder)),
      );
      final account = t
          .widget<MotionAccountPage>(find.byType(MotionAccountPage))
          .account;
      await t.runAsync(() async {
        await account.recordAgeDeclaration(declared.declaration!);
        await pumpEventQueue();
      });
      expect(server.asked, hasLength(2));

      await t.pumpWidget(const SizedBox());
      connection.disposeBinding!();
      await t.runAsync(() async {
        await h.close(runtimeAlreadyDisposed: true);
        await wiredStore.controller.close();
      });
    });
  });
}

/// Waits for what [happened] says, however slow the machine; the limit only
/// keeps a broken app from hanging the test.
Future<void> _until(Future<bool> Function() happened) async {
  final limit = Stopwatch()..start();
  while (!await happened() && limit.elapsed < const Duration(seconds: 30)) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

class _BrokenCheck implements NewPurchaseCheck {
  @override
  Future<NewPurchasePermission> newPurchasePermission() =>
      throw StateError('broken');
}
