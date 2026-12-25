import 'dart:async';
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
///
/// The plugin keeps a connection that failed for ever. Made with [connected],
/// this class takes a new one when somebody asks for the store again.
class PlayPendingBilling implements InAppPurchase {
  PlayPendingBilling(this._play, {required this.currentUserId})
    : _renews = false;

  /// The store of the phone; connects at once.
  PlayPendingBilling.connected({required this.currentUserId})
    : _play = _inOwnZone(() => InAppPurchase.instance),
      _renews = true;

  final InAppPurchase _play;
  final String? Function() currentUserId;
  final bool _renews;

  /// Where a connection of the plugin was made. The plugin connects as soon as
  /// it is made, and again by itself after Google Play went away; when nobody
  /// asks in that moment, a failure would be an unhandled error of the app. It
  /// is taken in this zone. Nothing is lost: the plugin keeps the failure, and
  /// the membership page asks, gets it and says so.
  static final _zoneOf = Expando<Zone>();

  /// Changes with every connection the plugin makes.
  static Object? get _connection => InAppPurchase.instance
      .getPlatformAddition<InAppPurchaseAndroidPlatformAddition?>();

  static T _inOwnZone<T>(T Function() make) {
    final outer = Zone.current;
    final zone = runZonedGuarded(() => Zone.current, (error, stack) {
      if (error is! PlatformException) {
        return outer.handleUncaughtError(error, stack);
      }
      debugPrint('Google Play did not connect: ${error.code}');
    })!;
    final made = zone.run(make);
    if (_connection case final connection?) _zoneOf[connection] ??= zone;
    return made;
  }

  /// Asks the plugin in the zone of its connection and answers in the zone of
  /// the caller: a failure never passes from one to the other by itself, the
  /// caller would wait for ever.
  static Future<T> _ask<T>(Future<T> Function() call) {
    final connection = _connection;
    final zone = connection == null ? null : _zoneOf[connection];
    if (zone == null) return call();
    final answer = Completer<T>();
    zone.run(() {
      call().then(answer.complete, onError: answer.completeError);
    });
    return answer.future;
  }

  Future<bool>? _reaching;

  /// Whether the store is there. After a failed or refused connection this
  /// tries one new one, and only one for each question: the store is asked
  /// when the membership page opens or the person asks again. A second failure
  /// goes to the caller.
  @override
  Future<bool> isAvailable() =>
      _reaching ??= _reach().whenComplete(() => _reaching = null);

  Future<bool> _reach() async {
    try {
      if (await _ask(_play.isAvailable)) return true;
      if (!_renews) return false;
    } on PlatformException {
      if (!_renews) rethrow;
    }
    _inOwnZone(InAppPurchaseAndroidPlatform.registerPlatform);
    if (_purchases.hasListener) _follow();
    return _ask(_play.isAvailable);
  }

  /// The purchases of every connection made so far: what an older one still
  /// has under way arrives too.
  late final StreamController<List<PurchaseDetails>> _purchases =
      StreamController.broadcast(
        sync: true,
        onListen: _follow,
        onCancel: () {
          for (final one in _followed) {
            unawaited(one.cancel());
          }
          _followed.clear();
        },
      );
  final List<StreamSubscription<void>> _followed = [];

  void _follow() => _followed.add(
    _play.purchaseStream.listen(_purchases.add, onError: _purchases.addError),
  );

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
      _purchases.stream.map((purchases) {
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
  Future<ProductDetailsResponse> queryProductDetails(Set<String> identifiers) =>
      _ask(() => _play.queryProductDetails(identifiers));

  @override
  Future<bool> buyNonConsumable({required PurchaseParam purchaseParam}) =>
      _ask(() => _play.buyNonConsumable(purchaseParam: purchaseParam));

  @override
  Future<void> completePurchase(PurchaseDetails purchase) =>
      _ask(() => _play.completePurchase(purchase));

  @override
  Future<void> restorePurchases({String? applicationUserName}) => _ask(
    () => _play.restorePurchases(applicationUserName: applicationUserName),
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
