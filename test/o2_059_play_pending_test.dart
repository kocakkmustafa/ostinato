// O2-059: a Google Play purchase that a parent has not approved yet, after the
// app was closed and opened again. The plugin calls it "restored"; the app must
// show it as waiting, never send it to the server, and open it once approved.
import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'package:in_app_purchase_platform_interface/in_app_purchase_platform_interface.dart';
import 'package:ostinato/app/account_connection.dart';
import 'package:ostinato/app/motion_account_bootstrap.dart';
import 'package:ostinato/app/ostinato_membership_page.dart';
import 'package:ostinato/app/play_pending_billing.dart';

import 'support/account_delete_fixture.dart';
import 'support/o2_059_rig.dart';

PurchaseDetails _purchase(PurchaseStateWrapper state, {String? of}) =>
    GooglePlayPurchaseDetails.fromPurchase(
      PurchaseWrapper(
        orderId: 'order-1',
        packageName: 'com.yulalab.ostinato',
        purchaseTime: 0,
        purchaseToken: 'aaaa',
        signature: '',
        products: const ['ostinato_individual'],
        isAutoRenewing: true,
        originalJson: '{}',
        isAcknowledged: false,
        purchaseState: state,
        obfuscatedAccountId: of == null
            ? null
            : sha256.convert(utf8.encode(of)).toString(),
      ),
    ).single;

/// Play as the plugin gives it: everything asked for is "restored".
class _Play extends InAppPurchasePlatform {
  final controller = StreamController<List<PurchaseDetails>>.broadcast();
  final finished = <PurchaseDetails>[];
  PurchaseStateWrapper? held;

  @override
  Stream<List<PurchaseDetails>> get purchaseStream => controller.stream;

  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<ProductDetailsResponse> queryProductDetails(Set<String> ids) async =>
      ProductDetailsResponse(productDetails: [], notFoundIDs: ids.toList());

  @override
  Future<bool> buyNonConsumable({required PurchaseParam purchaseParam}) async =>
      true;

  @override
  Future<void> completePurchase(PurchaseDetails purchase) async =>
      finished.add(purchase);

  @override
  Future<void> restorePurchases({String? applicationUserName}) async {
    controller.add([
      if (held case final state?)
        _purchase(state)..status = PurchaseStatus.restored,
    ]);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Made on a system without a store, so the real plugin never starts; the
  // played one takes its place in each test.
  late InAppPurchase store;
  setUpAll(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    store = InAppPurchase.instance;
    debugDefaultTargetPlatformOverride = null;
  });

  test('only a purchase that waits is told apart; every call the adapter '
      'makes reaches the store', () async {
    final play = _Play();
    InAppPurchasePlatform.instance = play;
    addTearDown(play.controller.close);
    final billing = PlayPendingBilling(store, currentUserId: () => alice);
    final seen = <PurchaseStatus>[];
    final listener = billing.purchaseStream.listen(
      (purchases) => seen.addAll([for (final p in purchases) p.status]),
    );
    addTearDown(listener.cancel);
    for (final state in [
      PurchaseStateWrapper.pending,
      PurchaseStateWrapper.purchased,
    ]) {
      play.held = state;
      await billing.restorePurchases();
    }
    final cancelled = _purchase(PurchaseStateWrapper.pending)
      ..status = PurchaseStatus.canceled;
    play.controller.add([cancelled]);
    // Bought by this account, and by another one of the same phone.
    for (final owner in [alice, bob]) {
      play.controller.add([
        _purchase(PurchaseStateWrapper.pending, of: owner)
          ..status = PurchaseStatus.restored,
      ]);
    }
    await pumpEventQueue();
    expect(seen, [
      PurchaseStatus.pending,
      PurchaseStatus.restored,
      PurchaseStatus.canceled,
      PurchaseStatus.pending,
    ]);
    expect(await billing.isAvailable(), isTrue);
    expect((await billing.queryProductDetails({'x'})).notFoundIDs, ['x']);
    final plan = ProductDetails(
      id: 'x',
      title: '',
      description: '',
      price: '1',
      rawPrice: 1,
      currencyCode: 'EUR',
    );
    expect(
      await billing.buyNonConsumable(
        purchaseParam: PurchaseParam(productDetails: plan),
      ),
      isTrue,
    );
    await billing.completePurchase(cancelled);
    expect(play.finished, [cancelled]);
  });

  testWidgets(
    'the wired app: waiting after a restart, not sent; approved later it '
    'opens; a refused one stops waiting',
    (t) async {
      final play = _Play()..held = PurchaseStateWrapper.pending;
      InAppPurchasePlatform.instance = play;
      final server = FakeServer();
      final h = (await t.runAsync(AccountDeleteFixture.create))!;
      final connection = (await t.runAsync<AccountConnection>(
        () async => bindMotionAccountRuntime(
          h.runtime,
          deletionCoordinator: h.coordinator,
          clearLocalData: (_) async {},
          purchaseServer: server,
          purchaseCheck: FakeCheck(),
        ),
      ))!;
      late BuildContext host;
      await t.pumpWidget(
        Builder(
          builder: (context) {
            host = context;
            return const SizedBox();
          },
        ),
      );
      final hub =
          (connection.membershipPageBuilder!(host) as OstinatoMembershipPage)
              .purchaseHub!;
      Future<void> comeBack() async {
        t.binding
          ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
          ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await t.runAsync(pumpEventQueue);
      }

      connection.startPurchaseListener!();
      await t.runAsync(pumpEventQueue);
      expect(hub.purchasePending, isTrue);
      expect(hub.hasUnsettled, isFalse, reason: 'nothing is paid yet');
      expect(server.asked, isEmpty);

      // A parent said no: Play no longer names it.
      play.held = null;
      await comeBack();
      expect(hub.purchasePending, isFalse);
      expect(server.asked, isEmpty);

      play.controller.add([
        _purchase(PurchaseStateWrapper.pending)
          ..status = PurchaseStatus.pending,
      ]);
      await t.runAsync(pumpEventQueue);
      expect(hub.purchasePending, isTrue);
      play.held = PurchaseStateWrapper.purchased;
      await comeBack();
      expect(hub.purchasePending, isFalse);
      expect(server.asked, hasLength(1));

      await t.pumpWidget(const SizedBox());
      connection.disposeBinding!();
      await t.runAsync(() async {
        await h.close(runtimeAlreadyDisposed: true);
        await play.controller.close();
      });
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
}
