import 'dart:async';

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
/// The plugin's own ones come later each time when losses follow each other,
/// and end after [_pauses] (OS-27). Whoever asks does not wait for that: the
/// question makes the connection that is still open, at once.
class BoundedBillingManager implements BillingClientManager {
  BoundedBillingManager(this._plugin) {
    _current = this;
    _watch();
  }

  /// The one of the newest connection. An older one connects no more: the phone
  /// has one client for all of them.
  static BoundedBillingManager? _current;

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

  /// How long the plugin waits with a new connection after the first, second,
  /// ... loss in a row.
  static const _pauses = [
    Duration.zero,
    Duration(seconds: 1),
    Duration(seconds: 5),
    Duration(seconds: 30),
  ];

  /// A connection that held so long ends the row.
  static const _held = Duration(minutes: 1);

  final BillingClientManager _plugin;
  int _losses = 0;
  int _watched = 0;
  Timer? _quiet;

  /// What connects again after the last loss, until it was done.
  void Function()? _open;

  /// The plugin leaves with every connection what to do when it is lost, which
  /// is to connect at once. Each of these passes [_lost] first.
  void _watch() {
    // ignore: invalid_use_of_visible_for_testing_member
    final calls = _plugin.client.hostCallbackHandler.disconnectCallbacks;
    for (; _watched < calls.length; _watched++) {
      final connect = calls[_watched];
      calls[_watched] = () => _lost(connect);
    }
  }

  void _lost(void Function() connect) {
    _quiet?.cancel();
    _open = connect;
    if (_losses == _pauses.length) return;
    final pause = _pauses[_losses++];
    if (pause == Duration.zero) return _connectOpen();
    _quiet = Timer(pause, _connectOpen);
  }

  /// Makes the connection that a loss left open, if there is one.
  void _connectOpen() {
    final connect = _open;
    if (connect == null || !identical(_current, this)) return;
    _open = null;
    _quiet?.cancel();
    connect();
    _watch();
    _quiet = Timer(_held, () => _losses = 0);
  }

  @override
  Future<R> runWithClient<R extends HasBillingResponse>(
    Future<R> Function(BillingClient client) action,
  ) async {
    for (final wait in [..._waits, null]) {
      _connectOpen();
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
  ) {
    _connectOpen();
    return _plugin.runWithClientNonRetryable(action);
  }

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
