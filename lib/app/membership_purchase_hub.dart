import 'dart:async';

import 'package:motion_account/motion_account.dart';
import 'package:motion_entitlements/motion_entitlements.dart';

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
    DateTime Function()? now,
  }) : _coordinator = PurchaseCoordinator(
         appId: account.app.name,
         // The signed-in account right now. A token refresh changes the
         // Session object, never the user, so compare ids only.
         currentUserId: () => account.currentUser?.id ?? '',
         store: store,
         server: server,
         cache: InMemoryEntitlementCache(),
         now: now ?? DateTime.now,
       ),
       _now = now ?? DateTime.now;

  /// How long after [restore] ended a restored purchase still answers it: the
  /// stores hand the events over a moment after the call returns.
  static const restoreAnswerWindow = Duration(minutes: 2);

  final MotionAccountClient account;
  final PurchaseAdapter store;
  final PurchaseCoordinator _coordinator;
  final DateTime Function() _now;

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

  Future<void> _handle(StorePurchaseUpdate update) async {
    if (update.kind != StorePurchaseKind.purchased &&
        update.kind != StorePurchaseKind.restored) {
      _emit(MembershipPurchaseOutcome(update));
      return;
    }
    final userId = account.currentUser?.id;
    try {
      final result = await _coordinator.verifyAndComplete(
        update,
        restoreRequested: _answersRestore(update),
      );
      // The server verified a purchase or restore: whatever the membership
      // cache remembered is out of date, so the next read asks the server.
      if (result != null) account.invalidateMembershipCache();
      // Any answer, also "it has ended", settles the request.
      if (_restoreRequiredFor == userId) _restoreRequiredFor = null;
      _emit(MembershipPurchaseOutcome(update, verified: result));
    } on MotionPurchaseAccountConflict {
      // OST-189: the purchase belongs to another account. Not a generic
      // failure, never access; nothing is cached. The cache is still dropped
      // so a remembered answer cannot outlive the check.
      account.invalidateMembershipCache();
      if (_restoreRequiredFor == userId) _restoreRequiredFor = null;
      _emit(MembershipPurchaseOutcome(update, conflict: true));
    } on MotionPurchaseRestoreRequired {
      _restoreRequiredFor = userId;
      account.invalidateMembershipCache();
      _emit(MembershipPurchaseOutcome(update, restoreRequired: true));
    } catch (_) {
      // The store may have charged and the server may have recorded it even
      // though the check failed here: a remembered "no" must not outlive that.
      account.invalidateMembershipCache();
      _emit(MembershipPurchaseOutcome(update, failed: true));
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
