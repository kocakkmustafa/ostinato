// Google Play Billing 9 (in_app_purchase_android 0.5.5) answers a payment on a
// phone with a blocked Play Store `billingUnavailable`; before it was `error`.
// Through the real Dart plugin and the shared adapter both give the same: a
// refused start or a failed payment without a proof, and another attempt is
// possible. Google Play is played; the native library is not part of this.
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'package:in_app_purchase_platform_interface/in_app_purchase_platform_interface.dart';
import 'package:motion_entitlements/motion_entitlements.dart';
import 'package:ostinato/app/play_pending_billing.dart';

import 'support/o2_059_rig.dart' show alice;

/// Google Play under the real plugin; a payment gets [answer].
class _Play extends Fake implements BillingClient {
  _Play(this.updated);

  final PurchasesUpdatedListener updated;
  BillingResponse answer = BillingResponse.ok;
  int payments = 0;

  BillingResultWrapper get _result => BillingResultWrapper(
    responseCode: answer,
    debugMessage: 'Play Store is blocked.',
  );

  /// The answer that arrives after the payment sheet was opened.
  void tell() => updated(
    PurchasesResultWrapper(
      responseCode: answer,
      billingResult: _result,
      purchasesList: const [],
    ),
  );

  @override
  Future<BillingResultWrapper> startConnection({
    required OnBillingServiceDisconnected onBillingServiceDisconnected,
    BillingChoiceMode billingChoiceMode = BillingChoiceMode.playBillingOnly,
    Object? pendingPurchasesParams, // its type is not exported
  }) async => _result;

  @override
  Future<bool> isReady() async => true;

  @override
  Future<ProductDetailsResponseWrapper> queryProductDetails({
    required List<ProductWrapper> productList,
  }) async => ProductDetailsResponseWrapper(
    billingResult: _result,
    productDetailsList: [
      if (productList.first.productType == ProductType.subs)
        const ProductDetailsWrapper(
          description: '',
          name: '',
          title: '',
          productId: 'ostinato_individual',
          productType: ProductType.subs,
          subscriptionOfferDetails: [
            SubscriptionOfferDetailsWrapper(
              basePlanId: 'monthly',
              offerTags: [],
              offerIdToken: 'aaaa',
              pricingPhases: [
                PricingPhaseWrapper(
                  billingCycleCount: 0,
                  billingPeriod: 'P1M',
                  formattedPrice: '1',
                  priceAmountMicros: 1000000,
                  priceCurrencyCode: 'EUR',
                  recurrenceMode: RecurrenceMode.infiniteRecurring,
                ),
              ],
            ),
          ],
        ),
    ],
  );

  @override
  Future<BillingResultWrapper> launchBillingFlow({
    required String product,
    String? offerToken,
    String? accountId,
    String? obfuscatedProfileId,
    String? oldProduct,
    String? purchaseToken,
    ReplacementMode? replacementMode,
  }) async {
    payments++;
    return _result;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final blocked in [
    BillingResponse.error, // Billing 8
    BillingResponse.billingUnavailable, // Billing 9
  ]) {
    test('a blocked Play Store ($blocked) is a failed payment', () async {
      // Made on a system without a store, so the real channel never starts.
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      final store = InAppPurchase.instance;
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      late _Play play;
      final manager = BillingClientManager(
        billingClientFactory: (updated, _) => play = _Play(updated),
      );
      InAppPurchasePlatform.instance = InAppPurchaseAndroidPlatform(
        manager: manager,
      );
      final adapter = FlutterPurchaseAdapter(
        appId: 'ostinato',
        currentUserId: () => alice,
        billing: PlayPendingBilling(store, currentUserId: () => alice),
      );
      final seen = <StorePurchaseUpdate>[];
      final listener = adapter.updates.listen(seen.add);
      addTearDown(listener.cancel);

      final offer = (await adapter.fetchProducts([
        'ostinato_individual',
      ])).single;

      // Refused before the payment sheet opens.
      play.answer = blocked;
      await expectLater(adapter.startPurchase(offer), throwsStateError);
      await pumpEventQueue();
      expect(seen, isEmpty);

      // Refused after it opened.
      play.answer = BillingResponse.ok;
      await adapter.startPurchase(offer);
      play
        ..answer = blocked
        ..tell();
      await pumpEventQueue();
      expect(seen.single.kind, StorePurchaseKind.failed);
      expect(seen.single.evidence, isNull, reason: 'nothing for the server');

      play.answer = BillingResponse.ok;
      await adapter.startPurchase(offer);
      expect(play.payments, 3);
    });
  }
}
