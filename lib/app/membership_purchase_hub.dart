import 'dart:async';

import 'package:motion_account/motion_account.dart';
import 'package:motion_entitlements/motion_entitlements.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FunctionException;

import 'pending_purchase_store.dart';
import 'usage_events/usage_moment.dart';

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
  _Answer(this._server, this._account);

  /// Longer than any sound answer. The purchase is kept and sent again.
  static const _limit = Duration(seconds: 30);

  final ServerAdapter _server;
  final MotionAccountClient _account;
  EntitlementStatus? status;

  /// The server answered, but the session was renewed under both questions, so
  /// the answer was not taken: it may have recorded the purchase.
  bool lost = false;

  @override
  Future<EntitlementStatus?> verify(StorePurchaseEvidence evidence) async =>
      status = await _ask(evidence).timeout(_limit);

  /// Core's adapter takes an answer only for the session that asked. When the
  /// same person has a renewed one by then, it asks once more (O2-116); the
  /// server gives the same answer to the same proof.
  Future<EntitlementStatus?> _ask(
    StorePurchaseEvidence evidence, {
    bool again = true,
  }) async {
    final userId = _account.currentUser?.id;
    final session = _account.supabase.auth.currentSession;
    bool renewed() =>
        userId != null &&
        _account.currentUser?.id == userId &&
        !identical(_account.supabase.auth.currentSession, session);
    try {
      final answer = await _server.verify(evidence);
      if (answer != null || !renewed()) return answer;
      if (!again) {
        lost = true;
        return null;
      }
    } on FunctionException {
      if (!again || !renewed()) rethrow;
    }
    return _ask(evidence, again: false);
  }
}

/// The store as the coordinator sees it. It asks to finish a purchase only
/// after the server's last word, so [asked] says that the server settled it.
class _Finish implements PurchaseAdapter {
  _Finish(this._store);

  /// A store plugin may never answer; nothing may wait for it for ever.
  static const _limit = Duration(seconds: 30);

  final PurchaseAdapter _store;
  bool asked = false;

  @override
  Stream<StorePurchaseUpdate> get updates => _store.updates;

  @override
  Future<List<StoreProductRef>> fetchProducts(List<String> productIds) =>
      _store.fetchProducts(productIds);

  @override
  Future<void> startPurchase(StoreProductRef offer) =>
      _store.startPurchase(offer);

  @override
  Future<void> restore() => _store.restore();

  @override
  Future<void> complete(StorePurchaseUpdate update) {
    asked = true;
    return _store.complete(update).timeout(_limit);
  }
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
    this.pendingStore,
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

  /// Keeps [purchasePending] over the end of the app; null: memory only.
  final PendingPurchaseStore? pendingStore;

  final ServerAdapter _server;
  final EntitlementCache _cache = InMemoryEntitlementCache();
  final DateTime Function() _now;

  /// Purchases the server has not settled, per account ('' = signed out),
  /// newest event of each purchase, from the moment the store hands one over.
  /// The store still holds them as unfinished, so after a restart they come
  /// from there.
  final Map<String, Map<String, StorePurchaseUpdate>> _kept = {};

  /// The kept ones that wait for a stated age.
  final Map<String, Set<String>> _waitForAge = {};

  /// Accounts with a purchase that waits for approval in the store.
  final Set<String> _pendingFor = {};

  /// Accounts whose waiting changed in this run: what was kept is older.
  final Set<String> _pendingHeard = {};
  final Map<String, Future<void>> _recalled = {};

  /// The account that pressed "Choose" and has not heard from the store since.
  /// A "canceled" or "failed" without it answers the purchase that waited.
  String? _startedFor;

  /// Those the store named since it was asked last.
  final Set<String> _namedWaiting = {};

  /// Settled by the server, but the store did not take the "finished": told
  /// again by [catchUp]. Nothing is open for the person.
  final Map<String, Map<String, StorePurchaseUpdate>> _unfinished = {};

  /// Purchases that belong to another account, with the accounts that heard
  /// it: sent once more when the next account signs in.
  final Map<String, ({StorePurchaseUpdate update, Set<String> heard})>
  _elsewhere = {};

  /// Checks that are running now, by account and purchase.
  final Map<(String, String), Future<void>> _running = {};

  ({String? userId, Future<void> done})? _sending;
  int _personWaits = 0;
  bool _askingStore = false;
  bool _askStoreAgain = false;
  final Map<String, DateTime> _storeAskedAt = {};

  /// A purchase opened a membership, page open or not (O2-059).
  final void Function()? onOpened;

  /// The account that pressed "Restore purchases" and until when a restored
  /// purchase answers it; no end while the store call is running.
  ({String userId, DateTime? until})? _restoreAsked;

  /// Whether that account was a member already: then nothing comes back.
  bool _restoreByMember = false;

  /// The account whose purchase waits for "Restore purchases". The refusal
  /// often arrives at launch, before any page listens (O2-052).
  String? _restoreRequiredFor;
  final _outcomes = StreamController<MembershipPurchaseOutcome>.broadcast();
  StreamSubscription<StorePurchaseUpdate>? _subscription;
  bool _disposed = false;

  /// The account that chose a plan in this run of the app and has no last word
  /// yet. A renewal comes from the store like a purchase; only this tells a
  /// subscription that starts from one that goes on (O2-131). A purchase that
  /// is approved after the app was started again is therefore not counted.
  String? _choseFor;

  /// The person chose [offer]: the store takes over.
  Future<void> startPurchase(StoreProductRef offer) async {
    _choseFor = _startedFor = account.currentUser?.id;
    try {
      await store.startPurchase(offer);
    } on Object {
      _choseFor = _startedFor = null;
      rethrow;
    }
  }

  /// [waited]: the purchase waited for approval, or for an answer that did not
  /// come. The store then hands it over as restored when it is asked again.
  void _noteOpened(
    StorePurchaseUpdate update,
    String? userId, {
    required bool asked,
    required bool waited,
  }) {
    if (userId == null || account.currentUser?.id != userId) return;
    if (_choseFor == userId &&
        (waited || update.kind == StorePurchaseKind.purchased)) {
      _choseFor = null;
      noteUsage(UsageMoment.subscriptionStarted);
    } else if (asked && !_restoreByMember) {
      noteUsage(UsageMoment.restored);
    }
  }

  /// The last word on a purchase that opened nothing: a later renewal is not
  /// the answer to the choice.
  void _choiceAnswered(
    StorePurchaseUpdate update,
    String? userId, {
    required bool waited,
  }) {
    if (_choseFor == userId &&
        (waited || update.kind == StorePurchaseKind.purchased)) {
      _choseFor = null;
    }
  }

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

  /// Reads once what an earlier run of the app kept for the signed-in account.
  /// To be awaited before plans are offered.
  Future<void> recallPending() async {
    final userId = account.currentUser?.id;
    final kept = pendingStore;
    if (userId == null || kept == null) return;
    await (_recalled[userId] ??= _recall(kept, userId));
  }

  Future<void> _recall(PendingPurchaseStore kept, String userId) async {
    var waits = true;
    try {
      waits = await kept.waits(userId);
    } on Object {
      // Not readable: it counts as waiting; "Refresh status" lets go.
    }
    if (waits && !_pendingHeard.contains(userId)) _pendingFor.add(userId);
  }

  /// The server's last word on a purchase that the store just finished: that is
  /// the one that waited. A restored one is an older purchase.
  void _refusedPending(StorePurchaseUpdate update, String owner) {
    if (update.kind == StorePurchaseKind.purchased) _setPending(owner, false);
  }

  /// True when that changed something.
  bool _setPending(String userId, bool waits) {
    _pendingHeard.add(userId);
    // Without a disk the mark stands for this run of the app only.
    (waits ? pendingStore?.note(userId) : pendingStore?.clear(userId))
        ?.ignore();
    return waits ? _pendingFor.add(userId) : _pendingFor.remove(userId);
  }

  /// The signed-in account paid for something the server has not settled, a
  /// check that is running included: no second payment may start.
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
  /// arrived while nobody was signed in) again, and waits for checks that are
  /// running. Never a payment: the store has already taken it. A call joins
  /// the one that is running, unless something changed since ([again]: the age
  /// was stated). [person]: somebody waits for the answer.
  Future<void> sendKept({bool again = false, bool person = false}) async {
    if (person) _personWaits++;
    try {
      final userId = account.currentUser?.id;
      final before = _sending;
      if (before != null && !again && before.userId == userId) {
        return await before.done;
      }
      final run = (userId: userId, done: _sendAfter(before?.done));
      _sending = run;
      await run.done;
      if (identical(_sending, run)) _sending = null;
    } finally {
      if (person) _personWaits--;
    }
  }

  Future<void> _sendAfter(Future<void>? before) async {
    if (before != null) await before;
    await _sendKept();
  }

  Future<void> _sendKept() async {
    final userId = account.currentUser?.id;
    if (userId == null) return;
    final guests = _kept.remove('');
    if (guests != null) (_kept[userId] ??= {}).addAll(guests);
    for (final key in [...?_kept[userId]?.keys]) {
      if (_disposed || account.currentUser?.id != userId) return;
      final running = _running[(userId, key)];
      if (running != null) {
        await running;
        // Its answer is new; only a missing age may be stated by now.
        if (!(_waitForAge[userId]?.contains(key) ?? false)) continue;
        if (_disposed || account.currentUser?.id != userId) return;
      }
      if (_kept[userId]?[key] case final update?) await _handle(update);
    }
  }

  /// Tells the store again what it did not take, and offers a purchase of
  /// another account to the account that signed in since.
  Future<void> _sendRest() async {
    final userId = account.currentUser?.id;
    if (userId == null) return;
    bool here() => !_disposed && account.currentUser?.id == userId;
    for (final key in [...?_unfinished[userId]?.keys]) {
      if (!here()) return;
      if (_unfinished[userId]?.remove(key) case final update?) {
        await _handle(update);
      }
    }
    for (final other in [..._elsewhere.values]) {
      if (!here()) return;
      if (other.heard.add(userId)) await _handle(other.update);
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
    await _sendRest();
    if (!asksStoreForUnfinished || _disposed) return;
    if (_askingStore) {
      // Another account may have signed in since: ask once more after it.
      _askStoreAgain |= force;
      return;
    }
    _askingStore = true;
    try {
      var forced = force;
      do {
        _askStoreAgain = false;
        await _askStore(force: forced);
        forced = true;
      } while (_askStoreAgain && !_disposed);
    } finally {
      _askingStore = false;
    }
  }

  Future<void> _askStore({required bool force}) async {
    final userId = account.currentUser?.id;
    if (userId == null) return;
    await recallPending();
    if (_disposed || account.currentUser?.id != userId) return;
    final waits = _pendingFor.contains(userId);
    if (!force && !waits) {
      final last = _storeAskedAt[userId];
      if (last != null && _now().difference(last) < catchUpPause) return;
      // A remembered member most likely has nothing unfinished. The answer may
      // be days old, so the launch and a sign-in ask all the same.
      try {
        if ((await account.cachedMembershipStatus())?.active ?? false) return;
      } on Object {
        // Not readable: ask.
      }
      if (_disposed || account.currentUser?.id != userId) return;
    }
    _storeAskedAt[userId] = _now();
    _namedWaiting.remove(userId);
    try {
      await store.restore().timeout(_Finish._limit);
    } on Object {
      // The store is not there now: the next return to the app asks again.
      _storeAskedAt.remove(userId);
      return;
    }
    // Its events are on their way when the call returns: let them pass (a late
    // one only sets the mark again). The store names a purchase that still
    // waits; one that was refused is simply gone.
    for (var turn = 0; turn < 10; turn++) {
      await null;
    }
    if (waits &&
        !_namedWaiting.contains(userId) &&
        _setPending(userId, false)) {
      if (account.currentUser?.id != userId) return;
      // An open page looks at [purchasePending] again.
      _emit(
        const MembershipPurchaseOutcome(
          StorePurchaseUpdate(kind: StorePurchaseKind.pending, localHandle: ''),
        ),
      );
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
  /// sent as asked for by the person. [member]: the page shows an open
  /// membership.
  Future<void> restore({bool member = false}) async {
    final userId = account.currentUser?.id;
    _restoreByMember = member;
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

  /// Nothing more to ask the server about this purchase.
  void _forget(String owner, String key) {
    _kept[owner]?.remove(key);
    _waitForAge[owner]?.remove(key);
  }

  /// The server gave a last word on this purchase.
  void _settled(String owner, StorePurchaseUpdate update) {
    _forget(owner, _keyOf(update));
    _elsewhere.remove(_keyOf(update));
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
        _setPending(userId, true);
        _namedWaiting.add(userId);
      }
      if (update.kind != StorePurchaseKind.pending) {
        _choseFor = null;
        if (userId != null && _startedFor == null) _setPending(userId, false);
      }
      _startedFor = null;
      _emit(MembershipPurchaseOutcome(update));
      return;
    }
    if (update.kind == StorePurchaseKind.purchased) _startedFor = null;
    // One check at a time for one purchase, so a late answer never stands
    // against a newer one.
    final key = _keyOf(update);
    final before = _running[(owner, key)];
    final check = before == null
        ? _check(update, userId, owner, key)
        : before.then((_) => _check(update, userId, owner, key));
    _running[(owner, key)] = check;
    await check;
    if (identical(_running[(owner, key)], check)) {
      _running.remove((owner, key));
    }
  }

  Future<void> _check(
    StorePurchaseUpdate update,
    String? userId,
    String owner,
    String key,
  ) async {
    // Counts as unsettled before anything is awaited: while the server thinks,
    // the page must not start a second payment.
    final kept = _kept[owner] ??= {};
    final waited =
        _pendingFor.contains(owner) ||
        kept[key]?.kind == StorePurchaseKind.purchased;
    kept[key] = update;
    // A check runs only for the account it was started for; else it is kept.
    if (account.currentUser?.id != userId) return;
    final asked = _answersRestore(update);
    bool unasked() =>
        asksStoreForUnfinished &&
        update.kind == StorePurchaseKind.restored &&
        !asked &&
        _personWaits == 0;
    // Another account's purchase is nothing to say to this one.
    void say(MembershipPurchaseOutcome outcome) {
      if (account.currentUser?.id == userId) _emit(outcome);
    }

    final answer = _Answer(_server, account);
    final finish = _Finish(store);
    final coordinator = PurchaseCoordinator(
      appId: account.app.name,
      // The signed-in account right now. A token refresh changes the
      // Session object, never the user, so compare ids only.
      currentUserId: () => account.currentUser?.id ?? '',
      store: finish,
      server: answer,
      cache: _cache,
      now: _now,
    );
    EntitlementStatus? result;
    try {
      result = await coordinator.verifyAndComplete(
        update,
        restoreRequested: asked,
      );
    } on MotionPurchaseAccountConflict {
      // OST-189: the purchase belongs to another account. Not a generic
      // failure, never access; nothing is cached. The cache is still dropped
      // so a remembered answer cannot outlive the check.
      account.invalidateMembershipCache();
      _choiceAnswered(update, userId, waited: waited);
      final heard = _elsewhere[key]?.heard ?? <String>{};
      _refusedPending(update, owner);
      _settled(owner, update);
      _elsewhere[key] = (update: update, heard: heard..add(owner));
      say(
        MembershipPurchaseOutcome(update, conflict: true, unasked: unasked()),
      );
      return;
    } on MotionPurchaseRestoreRequired {
      account.invalidateMembershipCache();
      _refusedPending(update, owner);
      _settled(owner, update);
      _choiceAnswered(update, userId, waited: waited);
      _restoreRequiredFor = userId;
      say(
        MembershipPurchaseOutcome(
          update,
          restoreRequired: true,
          unasked: unasked(),
        ),
      );
      return;
    } on MotionPurchaseAgeRequired {
      account.invalidateMembershipCache();
      (_waitForAge[owner] ??= {}).add(key);
      _setPending(owner, false);
      say(
        MembershipPurchaseOutcome(
          update,
          ageRequired: true,
          unasked: unasked(),
        ),
      );
      return;
    } on Object catch (error) {
      // The store may have charged and the server may have recorded it even
      // though the check failed here: a remembered "no" must not outlive that.
      account.invalidateMembershipCache();
      if (!finish.asked) {
        if (_isRefusal(error)) {
          _forget(owner, key);
          _refusedPending(update, owner);
          _choiceAnswered(update, userId, waited: waited);
        } else {
          _waitForAge[owner]?.remove(key);
        }
        say(
          MembershipPurchaseOutcome(update, failed: true, unasked: unasked()),
        );
        return;
      }
      // Settled by the server; only the store did not take it. A `StateError`
      // is the adapter saying that it was taken before.
      if (error is! StateError) (_unfinished[owner] ??= {})[key] = update;
    }
    if (finish.asked) {
      // Whatever the membership cache remembered is out of date.
      account.invalidateMembershipCache();
      _settled(owner, update);
      // Only an open right is the one that waited; an older purchase or a
      // renewal that is over is not.
      if (answer.status?.state == PurchaseState.entitled) {
        _setPending(owner, false);
      }
    } else if (answer.lost) {
      // The server may have recorded the purchase. An answer that verified
      // nothing changes nothing (OST-083).
      account.invalidateMembershipCache();
    }
    // No right on this phone although the server gave its last word: over, or
    // the phone's clock runs behind the server's, or the store hung.
    final ended = result == null && finish.asked;
    final opened =
        result != null ||
        (ended && answer.status?.state == PurchaseState.entitled);
    if (opened) {
      _noteOpened(update, userId, asked: asked, waited: waited);
    } else if (finish.asked) {
      _choiceAnswered(update, userId, waited: waited);
    }
    if (!_disposed && opened) onOpened?.call();
    say(
      MembershipPurchaseOutcome(
        update,
        verified: result,
        ended: ended,
        unasked: unasked(),
      ),
    );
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
