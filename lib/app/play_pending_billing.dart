import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/services.dart' show PlatformException;
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';

/// Google Play, with purchases that still wait for approval told apart (O2-059).
///
/// Asked for the purchases of an account, the plugin calls every one of them
/// "restored", also one that a parent has not approved yet. That one is not
/// paid: it has to be shown as waiting and never sent to the server. One that
/// another account of this phone started is left out. Only the calls the shared
/// store adapter makes are passed on.
class PlayPendingBilling implements InAppPurchase {
  PlayPendingBilling(this._play, {required this.currentUserId});

  final InAppPurchase _play;
  final String? Function() currentUserId;

  /// The plugin connects to Google Play as soon as it is made and keeps a
  /// failure for whoever asks next. When nobody asks in that moment (a start
  /// while signed out), the failure would be an unhandled error of the app. So
  /// it is asked once here. Nothing is lost: the membership page asks the store
  /// again, gets the same failure and says so.
  Future<void> connect() async {
    try {
      await _play.isAvailable();
    } on PlatformException catch (error) {
      debugPrint('Google Play did not connect: ${error.code}');
    }
  }

  /// The purchase carries the digest the adapter gave it at the payment.
  bool _isAnothers(PurchaseWrapper purchase) {
    final owner = purchase.obfuscatedAccountId;
    final id = currentUserId();
    if (owner == null || owner.isEmpty) return false;
    return id == null ||
        sha256.convert(utf8.encode(id.toLowerCase())).toString() != owner;
  }

  @override
  Stream<List<PurchaseDetails>> get purchaseStream =>
      _play.purchaseStream.map((purchases) {
        final told = <PurchaseDetails>[];
        for (final purchase in purchases) {
          if (purchase is GooglePlayPurchaseDetails &&
              purchase.status == PurchaseStatus.restored &&
              purchase.billingClientPurchase.purchaseState ==
                  PurchaseStateWrapper.pending) {
            if (_isAnothers(purchase.billingClientPurchase)) continue;
            purchase.status = PurchaseStatus.pending;
          }
          told.add(purchase);
        }
        return told;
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
