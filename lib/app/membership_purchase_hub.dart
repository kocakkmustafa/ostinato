import 'dart:async';

import 'package:motion_account/motion_account.dart';
import 'package:motion_entitlements/motion_entitlements.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FunctionException;

/// What the app root's purchase listener decided about one store update.
/// [verified] is non-null only for a purchase or restore the server accepted;
/// [failed] means the check itself could not run (the store event stays
/// unacknowledged and is retried).
class MembershipPurchaseOutcome {
  const MembershipPurchaseOutcome(
    this.update, {
    this.verified,
    this.failed,
    this.conflict = false,
    this.restoreRequired = false,
    this.ageRequired = false,
    this.ended = false,
    this.unasked = false,
  });

  final StorePurchaseUpdate update;
  final EntitlementStatus? verified;
  final bool? failed;

  /// OST-189: the server said the purchase is linked to another account
  /// (409 `purchase_account_conflict`). Separate from [failed]; no access.
  final bool conflict;

  /// O2-052: the purchase belongs to a deleted account and moves only when the
  /// person presses "Restore purchases". The store event stays
  /// unacknowledged; no access.
  final bool restoreRequired;

  /// O2-059: the account has no stated age yet. The purchase is kept and sent
  /// again after the age is stated; no access until then.
  final bool ageRequired;

  /// O2-059: the server gave its last word and this phone sees no right in it:
  /// the purchase is over (expired, refunded, canceled while it waited), or the
  /// phone's clock is behind. It opens nothing by itself; the page asks the
  /// server what the account has now.
  final bool ended;

  /// The hub asked the store by itself ([MembershipPurchaseHub.catchUp]);
  /// nobody waits for this answer.
  final bool unasked;
}

/// Keeps what the server answered for one purchase: the coordinator gives null
/// both for "it is over" and for "not verified".
class _Answer implements ServerAdapter {
  _Answer(this._server);

  /// Longer than any sound answer. The purchase is kept and sent again.
  static const _limit = Duration(seconds: 30);

  final ServerAdapter _server;
  EntitlementStatus? status;

  @override
  Future<EntitlementStatus?> verify(StorePurchaseEvidence evidence) async =>
      status = await _server.verify(evidence).timeout(_limit);
}

/// OST-119 (b): the one purchase listener of the app, owned by the account
/// connection and so alive for the whole signed-in app, not for one page.
/// Ask-to-Buy and Play parental approval can finish a purchase long after the
/// membership page closed; this listener still verifies and acknowledges it.
/// The membership page only watches [outcomes] to show status.
class MembershipPurchaseHub {
  MembershipPurchaseHub({
    required this.account,
    required this.store,
    required ServerAdapter server,
    this.purchaseCheck,
    this.asksStoreForUnfinished = false,
    this.onOpened,
    DateTime Function()? now,
  }) : _server = server,
       _now = now ?? DateTime.now;

  /// How long after [restore] ended a restored purchase still answers it: the
  /// stores hand the events over a moment after the call returns.
  static const restoreAnswerWindow = Duration(minutes: 2);

  /// [catchUp] on a return to the app asks the store at most this often.
  static const catchUpPause = Duration(minutes: 5);

  final MotionAccountClient account;
  final PurchaseAdapter store;

  /// Asked before a payment (O2-046). Null only in tests: every account may
  /// buy then, and the server still decides after the payment.
  final NewPurchaseCheck? purchaseCheck;

  /// Google Play hands a purchase that finished while the app was closed over
  /// only when asked, and pays one that nobody acknowledged back after three
  /// days. The App Store hands it over by itself, so there it stays false.
  final bool asksStoreForUnfinished;

  final ServerAdapter _server;
  final EntitlementCache _cache = InMemoryEntitlementCache();
  final DateTime Function() _now;

  /// Purchases the server has not settled, per account ('' = signed out),
  /// newest event of each purchase. The store still holds them as unfinished,
  /// so after a restart they come from there.
  final Map<String, Map<String, StorePurchaseUpdate>> _kept = {};

  /// The kept ones that wait for a stated age.
  final Map<String, Set<String>> _waitForAge = {};

  /// Accounts with a purchase that waits for approval in the store.
  final Set<String> _pendingFor = {};

  Future<void>? _sending;
  bool _storeAsked = false;
  DateTime? _storeAskedAt;

  /// A purchase opened a membership, page open or not (O2-059).
  final void Function()? onOpened;

  /// The account that pressed "Restore purchases" and until when a restored
  /// purchase answers it; no end while the store call is running.
  ({String userId, DateTime? until})? _restoreAsked;

  /// The account whose purchase waits for "Restore purchases". The refusal
  /// often arrives at launch, before any page listens (O2-052).
  String? _restoreRequiredFor;
  final _outcomes = StreamController<MembershipPurchaseOutcome>.broadcast();
  StreamSubscription<StorePurchaseUpdate>? _subscription;
  bool _disposed = false;

  /// Every store update after the hub handled it. Broadcast: nobody listening
  /// (page closed) loses only the screen message, never the purchase.
  Stream<MembershipPurchaseOutcome> get outcomes => _outcomes.stream;

  /// True while the signed-in account has a purchase that moves only with
  /// "Restore purchases". Kept in memory, so a page opened later can say it.
  bool get restoreRequired =>
      _restoreRequiredFor != null &&
      _restoreRequiredFor == account.currentUser?.id;

  /// A purchase of the signed-in account waits for a stated age.
  bool get ageRequired =>
      _waitForAge[account.currentUser?.id]?.isNotEmpty ?? false;

  /// A purchase of the signed-in account waits for approval in the store (a
  /// parent, or a slow way to pay).
  bool get purchasePending => _pendingFor.contains(account.currentUser?.id);

  /// The signed-in account paid for something the server has not settled.
  bool get hasUnsettled => _kept[account.currentUser?.id]?.isNotEmpty ?? false;

  /// Asked right before the payment. Nothing is bought on any answer but
  /// `allowed`.
  Future<NewPurchasePermission> mayPurchase() async {
    try {
      return await purchaseCheck?.newPurchasePermission() ??
          NewPurchasePermission.allowed;
    } on Object {
      return NewPurchasePermission.unknown;
    }
  }

  /// Sends the unsettled purchases of the signed-in account (and those that
  /// arrived while nobody was signed in) again. Never a payment: the store has
  /// already taken it.
  Future<void> sendKept() =>
      _sending ??= _sendKept().whenComplete(() => _sending = null);

  Future<void> _sendKept() async {
    final userId = account.currentUser?.id;
    if (userId == null) return;
    final guests = _kept.remove('');
    if (guests != null) (_kept[userId] ??= {}).addAll(guests);
    for (final update in [...?_kept[userId]?.values]) {
      if (_disposed || account.currentUser?.id != userId) return;
      await _handle(update);
    }
  }

  /// At launch, after a sign-in ([force]) and on every return to the app:
  /// sends the kept purchases again and, where the store has to be asked
  /// ([asksStoreForUnfinished]), asks it for a purchase that was approved while
  /// the app was closed. This is not "Restore purchases": nothing moves from
  /// a deleted account by it.
  Future<void> catchUp({bool force = false}) async {
    if (_disposed) return;
    await sendKept();
    final userId = account.currentUser?.id;
    if (!asksStoreForUnfinished || userId == null || _storeAsked) return;
    final last = _storeAskedAt;
    if (!force &&
        !purchasePending &&
        last != null &&
        _now().difference(last) < catchUpPause) {
      return;
    }
    _storeAsked = true;
    try {
      // A member has nothing unfinished: the server confirmed the purchase.
      if ((await account.cachedMembershipStatus())?.active ?? false) return;
      if (_disposed || account.currentUser?.id != userId) return;
      _storeAskedAt = _now();
      await store.restore();
    } on Object {
      // The store is not there now: the next return to the app asks again.
      _storeAskedAt = null;
    } finally {
      _storeAsked = false;
    }
  }

  /// Starts the single store listener. Calling it again does nothing.
  void start() {
    if (_disposed || _subscription != null) return;
    _subscription = store.updates.listen(
      (update) => unawaited(_handle(update)),
      onError: (Object _) {
        if (_outcomes.isClosed) return;
        _outcomes.addError(StateError('store connection failed'));
      },
    );
  }

  /// The "Restore purchases" button, and nothing else, calls this (O2-052).
  /// Only purchases the store restores for this account in answer to it are
  /// sent as asked for by the person.
  Future<void> restore() async {
    final userId = account.currentUser?.id;
    _restoreAsked = userId == null ? null : (userId: userId, until: null);
    final asked = _restoreAsked;
    try {
      await store.restore();
    } finally {
      // A newer press owns the window.
      if (identical(_restoreAsked, asked) && userId != null) {
        _restoreAsked = (
          userId: userId,
          until: _now().add(restoreAnswerWindow),
        );
      }
    }
  }

  bool _answersRestore(StorePurchaseUpdate update) {
    final asked = _restoreAsked;
    if (update.kind != StorePurchaseKind.restored || asked == null) {
      return false;
    }
    if (account.currentUser?.id != asked.userId) return false;
    final until = asked.until;
    return until == null || !_now().isAfter(until);
  }

  /// The same purchase comes again with another local handle.
  static String _keyOf(StorePurchaseUpdate update) =>
      update.evidence?.transactionId ??
      update.evidence?.verificationData ??
      update.localHandle;

  void _keep(String owner, StorePurchaseUpdate update, {bool age = false}) {
    final key = _keyOf(update);
    (_kept[owner] ??= {})[key] = update;
    if (age) {
      (_waitForAge[owner] ??= {}).add(key);
    } else {
      _waitForAge[owner]?.remove(key);
    }
  }

  /// The server gave a last word on this purchase.
  void _settled(String owner, StorePurchaseUpdate update) {
    final key = _keyOf(update);
    _kept[owner]?.remove(key);
    _waitForAge[owner]?.remove(key);
    _pendingFor.remove(owner);
    if (_restoreRequiredFor == owner) _restoreRequiredFor = null;
  }

  /// The server looked and said no; sending the same proof again changes
  /// nothing. Everything else (no connection, a server fault, a session that
  /// is renewed) is not an answer.
  static bool _isRefusal(Object error) =>
      error is FunctionException &&
      const {400, 403, 404, 422}.contains(error.status);

  Future<void> _handle(StorePurchaseUpdate update) async {
    final userId = account.currentUser?.id;
    final owner = userId ?? '';
    if (update.kind != StorePurchaseKind.purchased &&
        update.kind != StorePurchaseKind.restored) {
      if (update.kind == StorePurchaseKind.pending && userId != null) {
        _pendingFor.add(userId);
      }
      _emit(MembershipPurchaseOutcome(update));
      return;
    }
    final asked = _answersRestore(update);
    final unasked =
        asksStoreForUnfinished &&
        update.kind == StorePurchaseKind.restored &&
        !asked;
    final answer = _Answer(_server);
    final coordinator = PurchaseCoordinator(
      appId: account.app.name,
      // The signed-in account right now. A token refresh changes the
      // Session object, never the user, so compare ids only.
      currentUserId: () => account.currentUser?.id ?? '',
      store: store,
      server: answer,
      cache: _cache,
      now: _now,
    );
    try {
      final result = await coordinator.verifyAndComplete(
        update,
        restoreRequested: asked,
      );
      // No right on this phone although the server gave its last word: over,
      // or the phone's clock runs behind the server's. Not sent again.
      final status = answer.status;
      final ended =
          result == null &&
          userId != null &&
          account.currentUser?.id == userId &&
          status?.userId == userId &&
          status?.productId == update.evidence?.productId &&
          (status?.state == PurchaseState.notEntitled ||
              status?.state == PurchaseState.entitled);
      if (result != null || ended) {
        // The server's answer is new: whatever the membership cache remembered
        // is out of date, so the next read asks the server.
        account.invalidateMembershipCache();
        _settled(owner, update);
      } else {
        _keep(owner, update);
      }
      final opened =
          result != null || (ended && status?.state == PurchaseState.entitled);
      if (opened && !_disposed) onOpened?.call();
      _emit(
        MembershipPurchaseOutcome(
          update,
          verified: result,
          ended: ended,
          unasked: unasked,
        ),
      );
    } on MotionPurchaseAccountConflict {
      // OST-189: the purchase belongs to another account. Not a generic
      // failure, never access; nothing is cached. The cache is still dropped
      // so a remembered answer cannot outlive the check.
      account.invalidateMembershipCache();
      _settled(owner, update);
      _emit(
        MembershipPurchaseOutcome(update, conflict: true, unasked: unasked),
      );
    } on MotionPurchaseRestoreRequired {
      account.invalidateMembershipCache();
      _settled(owner, update);
      _restoreRequiredFor = userId;
      _emit(
        MembershipPurchaseOutcome(
          update,
          restoreRequired: true,
          unasked: unasked,
        ),
      );
    } on MotionPurchaseAgeRequired {
      account.invalidateMembershipCache();
      _keep(owner, update, age: true);
      _pendingFor.remove(owner);
      _emit(
        MembershipPurchaseOutcome(update, ageRequired: true, unasked: unasked),
      );
    } on Object catch (error) {
      // The store may have charged and the server may have recorded it even
      // though the check failed here: a remembered "no" must not outlive that.
      account.invalidateMembershipCache();
      if (_isRefusal(error)) {
        _kept[owner]?.remove(_keyOf(update));
        _waitForAge[owner]?.remove(_keyOf(update));
      } else {
        _keep(owner, update);
      }
      _emit(MembershipPurchaseOutcome(update, failed: true, unasked: unasked));
    }
  }

  void _emit(MembershipPurchaseOutcome outcome) {
    if (!_outcomes.isClosed) _outcomes.add(outcome);
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    unawaited(_subscription?.cancel());
    unawaited(_outcomes.close());
  }
}
