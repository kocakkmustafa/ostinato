import 'package:flutter/services.dart' show PlatformException;
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
// Where the plugin keeps its Android half. It comes with in_app_purchase, which
// is pinned exactly. No package is added for it.
// ignore: depend_on_referenced_packages
import 'package:in_app_purchase_platform_interface/in_app_purchase_platform_interface.dart';

/// Asks Google Play a few times and then says that it is not there (OS-26).
///
/// The plugin's own manager answers "service disconnected" with a new
/// connection and asks again, whether that connection was taken or refused.
/// Without a store that never ends, also when nobody waits for the answer any
/// more. Here a question is asked again only [_waits] times, each time later,
/// and makes no connection itself: after a loss the plugin makes one, and
/// `PlayPendingBilling` makes one when somebody asks whether the store is there.
class BoundedBillingManager implements BillingClientManager {
  BoundedBillingManager(this._plugin);

  /// Puts itself between the plugin and its manager, once for each connection.
  /// Every way to the store passes there, also one that does not come from this
  /// app's own classes. Another platform's store stays as it is.
  static void guard() {
    final platform = InAppPurchasePlatform.instance;
    if (platform is! InAppPurchaseAndroidPlatform) return;
    // ignore: invalid_use_of_visible_for_testing_member
    final manager = platform.billingClientManager;
    if (manager is BoundedBillingManager) return;
    // The plugin has no other door for this.
    // ignore: invalid_use_of_visible_for_testing_member
    InAppPurchasePlatform.instance = InAppPurchaseAndroidPlatform(
      // ignore: invalid_use_of_visible_for_testing_member
      manager: BoundedBillingManager(manager),
    );
  }

  /// How many lists of purchases the store did not answer so far (OS-27). The
  /// plugin hands such a list on as an empty one that is "ok"; whoever asks for
  /// the purchases compares this before and after.
  static int failedLists = 0;

  /// Together well under the limits of those who ask.
  static const _waits = [
    Duration(milliseconds: 100),
    Duration(milliseconds: 400),
    Duration(milliseconds: 1200),
  ];

  final BillingClientManager _plugin;

  @override
  Future<R> runWithClient<R extends HasBillingResponse>(
    Future<R> Function(BillingClient client) action,
  ) async {
    for (final wait in [..._waits, null]) {
      // Waits for a connection that is under way, and does not ask again.
      final answer = await _plugin.runWithClientNonRetryable(action);
      final code = _codeOf(answer);
      if (code != BillingResponse.serviceDisconnected) {
        if (answer is PurchasesResultWrapper && code != BillingResponse.ok) {
          failedLists++;
        }
        return answer;
      }
      if (wait != null) await Future<void>.delayed(wait);
    }
    // Thrown, not returned: the plugin reads an answer without a purchase or a
    // plan as "there is none", and a purchase as finished.
    throw PlatformException(
      code: 'service_disconnected',
      message: 'Google Play is not connected',
    );
  }

  /// The plugin calls every list of purchases "ok", also an empty one because
  /// the store was gone; only the result inside says so.
  static BillingResponse _codeOf(HasBillingResponse answer) =>
      answer is PurchasesResultWrapper
      ? answer.billingResult.responseCode
      : answer.responseCode;

  @override
  Future<R> runWithClientNonRetryable<R>(
    Future<R> Function(BillingClient client) action,
  ) => _plugin.runWithClientNonRetryable(action);

  @override
  BillingClient get client =>
      // ignore: invalid_use_of_visible_for_testing_member
      _plugin.client;

  @override
  Stream<PurchasesResultWrapper> get purchasesUpdatedStream =>
      _plugin.purchasesUpdatedStream;

  @override
  Stream<UserChoiceDetailsWrapper> get userChoiceDetailsStream =>
      _plugin.userChoiceDetailsStream;

  @override
  void onUserChoiceAlternativeBilling(UserChoiceDetailsWrapper event) =>
      // ignore: invalid_use_of_visible_for_testing_member
      _plugin.onUserChoiceAlternativeBilling(event);

  @override
  Future<void> reconnectWithBillingChoiceMode(BillingChoiceMode mode) =>
      _plugin.reconnectWithBillingChoiceMode(mode);

  /// The type of [params] is not exported by the plugin.
  @override
  Future<void> reconnectWithPendingPurchasesParams(Object params) =>
      (_plugin as dynamic).reconnectWithPendingPurchasesParams(params)
          as Future<void>;

  @override
  void dispose() => _plugin.dispose();
}
