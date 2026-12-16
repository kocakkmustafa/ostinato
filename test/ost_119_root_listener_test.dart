// OST-119 (b): the account binding starts one purchase listener at launch;
// a purchase that arrives with no page open is still verified and completed.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:motion_entitlements/motion_entitlements.dart';
import 'package:ostinato/app/motion_account_bootstrap.dart';

import 'support/account_delete_fixture.dart';

class _Store implements PurchaseAdapter {
  final controller = StreamController<StorePurchaseUpdate>.broadcast();
  final completed = <StorePurchaseUpdate>[];

  @override
  Stream<StorePurchaseUpdate> get updates => controller.stream;
  @override
  Future<List<StoreProductRef>> fetchProducts(List<String> ids) async => [];
  @override
  Future<void> startPurchase(StoreProductRef offer) async {}
  @override
  Future<void> restore() async {}
  @override
  Future<void> complete(StorePurchaseUpdate update) async =>
      completed.add(update);
}

class _Verifier implements ServerAdapter {
  _Verifier(this.userId);
  final String userId;

  @override
  Future<EntitlementStatus?> verify(StorePurchaseEvidence evidence) async =>
      EntitlementStatus(
        state: PurchaseState.entitled,
        userId: userId,
        appId: 'ostinato',
        productId: evidence.productId,
        lastVerifiedAt: DateTime.now(),
        expiresAt: DateTime.now().add(const Duration(days: 30)),
        source: EntitlementSource.server,
      );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'startPurchaseListener completes a purchase with no page open',
    () async {
      final h = (await AccountDeleteFixture.create());
      final store = _Store();
      await h.signIn(aliceUuid, 'token-1');
      final connection = bindMotionAccountRuntime(
        h.runtime,
        deletionCoordinator: h.coordinator,
        clearLocalData: (_) async {},
        purchaseAdapter: store,
        purchaseServer: _Verifier(aliceUuid),
      );
      addTearDown(() async {
        h.ownership.dispose();
        connection.disposeBinding!();
        await h.close(runtimeAlreadyDisposed: true);
      });

      connection.startPurchaseListener!();
      store.controller.add(
        const StorePurchaseUpdate(
          kind: StorePurchaseKind.purchased,
          localHandle: 'h1',
          evidence: StorePurchaseEvidence(
            platform: StorePlatform.android,
            originatingAppId: 'ostinato',
            productId: 'com.yulalab.ostinato.individual.monthly',
            verificationData: 'proof',
          ),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(store.completed, hasLength(1));
    },
  );
}
