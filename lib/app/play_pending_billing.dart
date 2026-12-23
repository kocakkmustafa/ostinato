import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';

/// Google Play, with purchases that still wait for approval told apart (O2-059).
///
/// Asked for the purchases of an account, the plugin calls every one of them
/// "restored", also one that a parent has not approved yet. That one is not
/// paid: it has to be shown as waiting and never sent to the server. Only the
/// calls the shared store adapter makes are passed on.
class PlayPendingBilling implements InAppPurchase {
  PlayPendingBilling(this._play);

  final InAppPurchase _play;

  @override
  Stream<List<PurchaseDetails>> get purchaseStream =>
      _play.purchaseStream.map((purchases) {
        for (final purchase in purchases) {
          if (purchase is GooglePlayPurchaseDetails &&
              purchase.status == PurchaseStatus.restored &&
              purchase.billingClientPurchase.purchaseState ==
                  PurchaseStateWrapper.pending) {
            purchase.status = PurchaseStatus.pending;
          }
        }
        return purchases;
      });

  @override
  Future<bool> isAvailable() => _play.isAvailable();

  @override
  Future<ProductDetailsResponse> queryProductDetails(Set<String> identifiers) =>
      _play.queryProductDetails(identifiers);

  @override
  Future<bool> buyNonConsumable({required PurchaseParam purchaseParam}) =>
      _play.buyNonConsumable(purchaseParam: purchaseParam);

  @override
  Future<void> completePurchase(PurchaseDetails purchase) =>
      _play.completePurchase(purchase);

  @override
  Future<void> restorePurchases({String? applicationUserName}) =>
      _play.restorePurchases(applicationUserName: applicationUserName);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
