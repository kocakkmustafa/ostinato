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
  });

  final StorePurchaseUpdate update;
  final EntitlementStatus? verified;
  final bool? failed;

  /// OST-189: the server said the purchase is linked to another account
  /// (409 `purchase_account_conflict`). Separate from [failed]; no access.
  final bool conflict;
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
       );

  final MotionAccountClient account;
  final PurchaseAdapter store;
  final PurchaseCoordinator _coordinator;
  final _outcomes = StreamController<MembershipPurchaseOutcome>.broadcast();
  StreamSubscription<StorePurchaseUpdate>? _subscription;
  bool _disposed = false;

  /// Every store update after the hub handled it. Broadcast: nobody listening
  /// (page closed) loses only the screen message, never the purchase.
  Stream<MembershipPurchaseOutcome> get outcomes => _outcomes.stream;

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

  Future<void> _handle(StorePurchaseUpdate update) async {
    if (update.kind != StorePurchaseKind.purchased &&
        update.kind != StorePurchaseKind.restored) {
      _emit(MembershipPurchaseOutcome(update));
      return;
    }
    try {
      final result = await _coordinator.verifyAndComplete(update);
      // The server verified a purchase or restore: whatever the membership
      // cache remembered is out of date, so the next read asks the server.
      if (result != null) account.invalidateMembershipCache();
      _emit(MembershipPurchaseOutcome(update, verified: result));
    } on MotionPurchaseAccountConflict {
      // OST-189: the purchase belongs to another account. Not a generic
      // failure, never access; nothing is cached. The cache is still dropped
      // so a remembered answer cannot outlive the check.
      account.invalidateMembershipCache();
      _emit(MembershipPurchaseOutcome(update, conflict: true));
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
