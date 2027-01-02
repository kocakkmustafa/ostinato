import 'dart:async';

import 'package:flutter/material.dart';
import 'package:motion_account/motion_account.dart';
import 'package:motion_entitlements/motion_entitlements.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthState;
import 'package:url_launcher/url_launcher.dart';

import 'app_translation_catalog.dart' show canonicalLanguageTag;
import 'course_access.dart';
import 'design/busy.dart';
import 'family/cancel_help_screen.dart';
import 'family/family_plan.dart';
import 'family/family_plan_copy.dart';
import 'family/family_plan_screen.dart';
import 'design/large_text.dart';
import 'design/ostinato_tokens.dart';
import 'legal_pages.dart';
import 'membership_copy.dart';
import 'membership_offers.dart';
import 'membership_purchase_hub.dart';
import 'membership_recheck.dart';
import 'membership_resume.dart';
import 'ostinato_release_policy.dart';
import 'parental_consent/purchase_rule.dart';
import 'practice/loop/v1_paywall_copy.dart';
import 'recommended_update.dart';
import 'screens/settings_help_row.dart';
import 'ui_copy.dart';

/// The Ostinato plans this build sells: one subscription, monthly and yearly.
/// App Store: two products. Play: one subscription whose base plans are
/// `monthly` and `yearly`. Motion+ products are never requested here.
List<String> ostinatoOfferedProductIds(TargetPlatform platform) =>
    platform == TargetPlatform.android
    ? const ['ostinato_individual']
    : const [
        'com.yulalab.ostinato.individual.monthly',
        'com.yulalab.ostinato.individual.yearly',
      ];

/// The store's own subscription management page (App Store / Google Play), the
/// single source of this link for the membership page (OST-077 logic) and the
/// account page shortcut (OST-044 D, H-6 a).
Uri storeSubscriptionsUri(TargetPlatform platform) => Uri.parse(
  platform == TargetPlatform.android
      ? 'https://play.google.com/store/account/subscriptions'
      : 'https://apps.apple.com/account/subscriptions',
);

/// The store's own refund request page (OST-077, OST-230 note): Apple's
/// "report a problem" page, Google Play's refund help page. A purchase is made
/// in the store, so the refund is asked there; the store decides the outcome.
Uri storeRefundUri(TargetPlatform platform) => Uri.parse(
  platform == TargetPlatform.android
      ? 'https://support.google.com/googleplay/answer/2479637'
      : 'https://reportaproblem.apple.com/',
);

/// Opens [storeSubscriptionsUri] for the theme's platform from the account
/// page. A store or browser that cannot be opened shows Core's translated
/// notice; it never throws. [open] is replaced only by tests.
Future<void> openStoreSubscriptions(
  BuildContext context, {
  Future<bool> Function(Uri uri)? open,
}) async {
  // Everything read from the context happens before the await.
  final uri = storeSubscriptionsUri(Theme.of(context).platform);
  final failure = MotionAccountLocalizations.of(
    context,
  ).text(MotionAccountString.storeSubscriptionOpenFailed);
  final messenger = ScaffoldMessenger.maybeOf(context);
  var opened = false;
  try {
    opened = await (open ?? _launchExternal)(uri);
  } catch (_) {
    // The store app or a browser may be unavailable on this device.
  }
  if (opened) return;
  messenger?.showSnackBar(SnackBar(content: Text(failure)));
}

Future<bool> _launchExternal(Uri uri) =>
    launchUrl(uri, mode: LaunchMode.externalApplication);

/// The date an active membership is valid until, from the member's own
/// `motion_entitlements` rows (OST-077). Only `active` rows count: `grace`,
/// `expired` and `revoked` rows show no date, and neither does a date that the
/// device clock says is already past. The clock only HIDES a date; it never
/// decides access (that stays the server's `membershipStatus()`). Several
/// rows (Ostinato and Motion+ scopes): the latest date. Null when none fits;
/// a missing or unreadable date is never replaced by an invented one.
DateTime? ostinatoValidUntil(
  Iterable<Map<String, dynamic>> rows,
  DateTime now,
) {
  DateTime? latest;
  for (final row in rows) {
    if (row['state'] != 'active') continue;
    final raw = row['expires_at'];
    final at = raw is String ? DateTime.tryParse(raw) : null;
    if (at == null || !at.isAfter(now)) continue;
    if (latest == null || at.isAfter(latest)) latest = at;
  }
  return latest;
}

/// Ostinato's membership page for the v1 store build: Core's
/// `MotionMembershipPage` flow (status, offers, purchase, server
/// verification, restore, manage, legal links) with only the two Ostinato
/// plans. Core's page always draws a Motion+ section, and Core is not edited
/// from this app, so the app layer owns this page.
///
/// Entitlement is unchanged: a Motion+ right the server already verified
/// still counts as active membership (Core `membershipStatus`).
///
/// Signed out (store review 2026-11-02, screen 30), the page still shows the
/// plans with store prices, terms, privacy and restore. Choosing a plan or
/// restoring first asks the user to sign in or create an account (purchases
/// belong to the account); after sign-in the page binds to that account,
/// reloads its status and continues. Server verification is unchanged.
class OstinatoMembershipPage extends StatefulWidget {
  const OstinatoMembershipPage({
    super.key,
    required this.account,
    this.accountPageBuilder,
    this.resume,
    this.purchaseHub,
    this.purchaseAdapter,
    this.serverAdapter,
    this.purchaseCheck,
    this.teenPurchasePolicy = ostinatoTeenPurchasePolicy,
    this.parentalConsentOpen = false,
    this.familyPlan,
  });

  final MotionAccountClient account;

  /// The shared sign-in / create-account page, opened when a signed-out
  /// user chooses a plan or restores.
  final WidgetBuilder? accountPageBuilder;

  /// Carries the chosen plan (or restore) across sign-in, which resets the
  /// app's navigation and closes this page; the signed-in shell reopens it.
  final MembershipResume? resume;

  /// The app root's single purchase listener (OST-119 b). Null only in tests
  /// and legacy callers: the page then owns a private hub for its lifetime.
  final MembershipPurchaseHub? purchaseHub;
  final PurchaseAdapter? purchaseAdapter;
  final ServerAdapter? serverAdapter;
  final NewPurchaseCheck? purchaseCheck;
  final MotionTeenPurchasePolicy teenPurchasePolicy;

  /// ADR-008: false in every build, so under 13 never buys; the account start
  /// hands in an open parent path only in tests. Then an under-13 account buys
  /// only with parent consent `approved`, and only through the store's family
  /// approval.
  final bool parentalConsentOpen;

  /// How the family plan is asked; null (every build today) shows no way in.
  final FamilyPlanTransport? familyPlan;

  @override
  State<OstinatoMembershipPage> createState() => _OstinatoMembershipPageState();
}

class _OstinatoMembershipPageState extends State<OstinatoMembershipPage> {
  late final PurchaseAdapter _store;
  late final MembershipPurchaseHub _hub;
  late final bool _ownsHub;
  StreamSubscription<MembershipPurchaseOutcome>? _subscription;
  StreamSubscription<AuthState>? _authSubscription;
  // The account this page acts for: the one signed in when it opened, or
  // the one the user signs in to from this page. Null while signed out.
  String? _openingUserId;
  List<StoreProductRef> _offers = const [];
  bool _busy = true;
  bool _active = false;
  bool _authStreamFailed = false;
  bool _consentRequired = false;

  /// OST-085: the age lookup worked and this account has no age declaration.
  /// A non-member is then asked for it before the plans show; a lookup that
  /// failed leaves this false (the page behaves as before).
  bool _declarationMissing = false;
  bool _storeFamilyControls = false;
  MotionAccountString? _messageKey;

  /// The notice under the title. Writing it (even null) ends the OST-189
  /// conflict notice too, so no reset path can leave a stale conflict behind.
  MotionAccountString? get _message => _messageKey;
  set _message(MotionAccountString? value) {
    _messageKey = value;
    _conflict = false;
    _restoreRequired = false;
    _ended = false;
  }

  /// OST-189: the store purchase is linked to another account. Shown instead
  /// of any [_message]; it never opens access.
  bool _conflict = false;

  /// O2-052: the store purchase moves here only through "Restore purchases".
  /// Shown like [_conflict]; it never opens access.
  bool _restoreRequired = false;

  /// O2-059: the purchase just looked at is over (expired or refunded).
  bool _ended = false;

  /// Valid-until date of an active membership (OST-077); null = not shown.
  DateTime? _validUntil;

  String get _appId => widget.account.app.name;
  bool get _signedOut => _openingUserId == null;
  bool get _sameUser =>
      !_authStreamFailed &&
      _openingUserId != null &&
      widget.account.currentUser?.id == _openingUserId;

  @override
  void initState() {
    super.initState();
    _openingUserId = widget.account.currentUser?.id;
    // No Motion+ trial gate: no Motion+ product is requested on this page.
    final given = widget.purchaseHub;
    _ownsHub = given == null;
    _hub =
        given ??
        MembershipPurchaseHub(
          account: widget.account,
          store:
              widget.purchaseAdapter ??
              FlutterPurchaseAdapter(
                appId: _appId,
                currentUserId: () => widget.account.currentUser?.id,
              ),
          server:
              widget.serverAdapter ??
              SupabasePurchaseServerAdapter(widget.account.supabase),
          purchaseCheck: widget.purchaseCheck,
        );
    _store = _hub.store;
    _waitForApproval = _pendingSeen = _hub.purchasePending;
    _recheck = MembershipRecheck(_askAgain);
    _hub.start();
    _subscription = _hub.outcomes.listen(
      (outcome) => _handleOutcome(outcome),
      onError: (Object _) {
        if (!mounted) return;
        setState(() {
          _busy = false;
          _message = MotionAccountString.storeConnectionFailed;
        });
      },
    );
    _authSubscription = widget.account.authChanges.listen(
      (state) {
        if (!mounted) return;
        if (_authStreamFailed) {
          // A good answer for the person of this page ends the stop. While a
          // payment is open in the store only the person goes on.
          if (_buying ||
              state.session?.user.id != _openingUserId ||
              widget.account.currentUser?.id != _openingUserId) {
            return;
          }
          _endAuthStop();
          unawaited(_load());
          return;
        }
        // Signed out, the page shows only store offers; a sign-in started
        // here is adopted when the account page returns.
        if (_sameUser || _signedOut) return;
        setState(() {
          _offers = const [];
          _active = _buying = false;
          _busy = false;
          _message = null;
        });
      },
      onError: (Object _, StackTrace _) {
        if (!mounted) return;
        setState(() {
          _authStreamFailed = true;
          _offers = const [];
          _active = false;
          _busy = false;
          _message = MotionAccountString.membershipReopen;
        });
        // No payment on its way to the store, and no plan chosen before,
        // starts by itself once the page is back. Signed out, the choice
        // waits for the sign-in as before.
        _stops++;
        _loadTurn++;
        _ageFor = null;
        if (!_signedOut && !(widget.resume?.pending?.restore ?? false)) {
          _letPlanGo();
        }
      },
    );
    unawaited(_load());
  }

  @override
  void dispose() {
    unawaited(_subscription?.cancel());
    unawaited(_authSubscription?.cancel());
    // A hub given by the app root outlives this page; only a private one ends.
    if (_ownsHub) _hub.dispose();
    _recheck.dispose();
    super.dispose();
  }

  String get _languageTag =>
      canonicalLanguageTag(Localizations.maybeLocaleOf(context));

  String _text(MotionAccountString key) =>
      MotionAccountLocalizations.of(context).text(key);

  /// Counts the errors of the sign-in stream. What was asked before one
  /// changes nothing after it: the page may be busy with something newer.
  int _stops = 0;

  /// What opening this page again would do. Opening it again is not enough by
  /// itself: a new listener gets the last event of the stream, also an error.
  void _endAuthStop() {
    _authStreamFailed = _buying = false;
    _waitForApproval = _pendingSeen = _hub.purchasePending;
  }

  /// The newest load; an older one that answers late changes nothing.
  int _loadTurn = 0;

  /// One quiet question while the membership could not be checked: the page
  /// changes only with an answer.
  Future<void> _askAgain() async {
    if (!mounted || _busy || !_sameUser) return;
    final turn = _loadTurn;
    await widget.account.refreshMembershipStatus();
    if (mounted && !_busy && _sameUser && turn == _loadTurn) await _load();
  }

  /// Longer than this and the store counts as not answering.
  static const _storeLimit = Duration(seconds: 15);

  Future<List<StoreProductRef>> _fetchOffers() async => sellableOffers(
    await _store
        .fetchProducts(ostinatoOfferedProductIds(Theme.of(context).platform))
        .timeout(_storeLimit),
  );

  /// [fresh]: the person asked for the status (or a purchase just ended), so
  /// the server is asked and not a remembered answer.
  Future<void> _load({bool fresh = false}) async {
    if (_signedOut && !_authStreamFailed) return _loadSignedOutOffers();
    if (!_sameUser) {
      if (mounted) setState(() => _busy = false);
      return;
    }
    final turn = ++_loadTurn;
    bool current() => mounted && _sameUser && turn == _loadTurn;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final age = await _ageStatus();
      if (!current()) return;
      // A purchase that waited when the app was closed holds the plans too.
      await _hub.recallPending();
      if (!current()) return;
      if (_hub.purchasePending && !_pendingSeen) {
        _waitForApproval = _pendingSeen = true;
      }
      final today = DateTime.now();
      final policy = widget.teenPurchasePolicy;
      final decision = ostinatoPurchaseDecision(
        age,
        today,
        policy,
        parentalConsentOpen: widget.parentalConsentOpen,
      );
      _storeFamilyControls = decision.storeDecides;
      _declarationMissing = decision.declarationMissing;
      if (_hub.ageRequired) {
        if (age?.declaration == null) {
          _declarationMissing = true;
        } else {
          // Stated by now (here or on another device): the purchase that
          // waited for it goes first.
          await _hub.sendKept();
          if (!current()) return;
          setState(() => _busy = true);
        }
      }
      if (decision.restricted) {
        _recheck.wanted = false;
        setState(() {
          _consentRequired = true;
          _offers = const [];
          _restoreRequired = _hub.restoreRequired;
        });
        _resumeAfterLoad = true;
        return;
      }
      _consentRequired = false;
      final MotionMembershipStatus status;
      try {
        status = fresh
            ? await widget.account.refreshMembershipStatus()
            : await widget.account.membershipStatus();
      } on Object {
        if (!current()) return;
        _noteUnknown();
        return;
      }
      RecommendedUpdateNotice.consider(status);
      if (!current()) return;
      _recheck.wanted = false;
      setState(() {
        _statusUnknown = false;
        _active = status.active;
        if (!status.active) _validUntil = null;
        // The store may have asked before this page was open.
        _restoreRequired = !status.active && _hub.restoreRequired;
        _ended = _endedNews && !status.active && !_restoreRequired;
        _endedNews = false;
      });
      if (status.active) unawaited(_loadValidUntil());
      // No plans for an account without a declaration; restore and an active
      // membership are untouched.
      final offers = status.active || _declarationMissing
          ? const <StoreProductRef>[]
          : await _fetchOffers();
      if (!current()) return;
      setState(() => _offers = offers);
      _resumeAfterLoad = true;
    } catch (_) {
      if (!current()) return;
      // The store may be back at the next question; what was chosen before
      // must not start a payment then.
      _letPlanGo();
      setState(() {
        _offers = const [];
        _message = MotionAccountString.membershipDetailsUnavailable;
      });
    } finally {
      if (mounted && turn == _loadTurn) setState(() => _busy = false);
      // Runs after the early return of the consent branch too.
      if (_resumeAfterLoad && current()) {
        _resumeAfterLoad = false;
        unawaited(_continuePending());
      }
    }
  }

  /// Neither a member nor "not a member": nothing is offered for sale. A plan
  /// chosen before is let go; no payment may start by itself later on.
  void _noteUnknown() {
    _letPlanGo();
    setState(() {
      _statusUnknown = true;
      _offers = const [];
      _message = MotionAccountString.membershipVerificationFailed;
    });
    _recheck.wanted = true;
  }

  void _letPlanGo() {
    final held = widget.resume?.take() ?? _localIntent;
    _localIntent = (held?.restore ?? false) ? held : null;
  }

  /// "Refresh status": the way on after every trouble on this page. It also
  /// lets the person choose again while an earlier purchase still waits for
  /// approval (a refused one is never announced by the store).
  Future<void> _refresh() async {
    if (_busy) return;
    if (_authStreamFailed) {
      _endAuthStop();
    } else {
      _waitForApproval = false;
    }
    if (_sameUser && _hub.hasUnsettled) {
      final stops = _stops;
      setState(() => _busy = true);
      await _hub.sendKept(person: true);
      if (!mounted || stops != _stops) return;
    }
    await _load(fresh: true);
  }

  /// The membership could not be checked: no plans are shown (a member would
  /// be asked to buy again) and the page asks again by itself.
  bool _statusUnknown = false;
  late final MembershipRecheck _recheck;

  /// Set while a purchase waits for approval and the person has not asked for
  /// the status since: no second purchase by accident.
  bool _waitForApproval = false;
  bool get _mustWait => _waitForApproval && _hub.purchasePending;

  /// The waiting purchase is known to this page; the store may name it again.
  bool _pendingSeen = false;

  /// This page asked the store for a payment and has not heard back.
  bool _buying = false;

  bool _resumeAfterLoad = false;

  /// Reads the member's OWN entitlement rows, read-only: RLS keeps rows to
  /// `user_id = auth.uid()` and the client column grant covers exactly
  /// `app_id, state, expires_at` here (`original_transaction_id` is closed to
  /// the client, so it is never asked for). A failed, refused or slow read
  /// shows no date and changes nothing else on the page.
  Future<void> _loadValidUntil() async {
    final userId = _openingUserId;
    DateTime? found;
    try {
      final rows = await widget.account.supabase
          .from('motion_entitlements')
          .select('app_id,state,expires_at')
          .inFilter('app_id', const ['ostinato', 'motion_plus'])
          .timeout(const Duration(seconds: 6));
      found = ostinatoValidUntil(rows, DateTime.now());
    } catch (_) {
      found = null;
    }
    if (!mounted || !_sameUser || _openingUserId != userId) return;
    setState(() => _validUntil = found);
  }

  /// The step chosen on this page before a sign-in that did not reset
  /// navigation (the page stayed open).
  MembershipIntent? _localIntent;

  /// Continues the plan (or restore) chosen before sign-in, once the page
  /// knows this account's status. An active membership or a purchase
  /// restriction ends it without buying.
  Future<void> _continuePending() async {
    final intent = widget.resume?.take() ?? _localIntent;
    _localIntent = null;
    if (intent == null || !mounted || !_sameUser) return;
    if (intent.restore) return _restore();
    if (_active || _consentRequired || _declarationMissing) return;
    final offer = _offers.where(
      (o) => o.productId == intent.productId && o.planId == intent.planId,
    );
    if (offer.isNotEmpty) await _buy(offer.first);
  }

  /// Plans and store prices for someone not signed in. Nothing here is tied
  /// to an account; buying and restoring ask for sign-in first.
  Future<void> _loadSignedOutOffers() async {
    // Called from initState: read the theme once the State is mounted. An old
    // error of the sign-in stream may have come first.
    await Future<void>.value();
    if (!mounted || _authStreamFailed) return;
    final turn = ++_loadTurn;
    bool current() => mounted && _signedOut && turn == _loadTurn;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final offers = await _fetchOffers();
      if (!current()) return;
      setState(() => _offers = offers);
    } catch (_) {
      if (!current()) return;
      setState(() {
        _offers = const [];
        _message = MotionAccountString.membershipDetailsUnavailable;
      });
    } finally {
      if (current()) setState(() => _busy = false);
    }
  }

  /// Signed out: explains why an account is needed, opens the account page
  /// and binds the page to the account signed in there. [intent] is held
  /// across sign-in, which normally resets navigation and closes this page;
  /// if the page is still open afterwards it continues itself.
  Future<void> _signInFromPage(MembershipIntent intent) async {
    if (_busy || _authStreamFailed || !_signedOut) return;
    if (widget.account.currentUser == null) {
      final builder = widget.accountPageBuilder;
      if (builder == null) {
        setState(() => _message = MotionAccountString.signInFirst);
        return;
      }
      final go = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          key: const Key('ostinato-membership-sign-in-prompt'),
          content: Text(uiText(dialogContext, MembershipCopy.signInFirst)),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(_text(MotionAccountString.cancel)),
            ),
            FilledButton(
              key: const Key('ostinato-membership-sign-in'),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(_text(MotionAccountString.signIn)),
            ),
          ],
        ),
      );
      if (go != true || !mounted) return;
      widget.resume?.hold(intent);
      await Navigator.of(
        context,
      ).push<void>(MaterialPageRoute<void>(builder: builder));
      if (!mounted) return;
      if (widget.account.currentUser == null) {
        widget.resume?.clear();
        return;
      }
    }
    if (!_signedOut) return;
    // Still open after sign-in (no navigation reset): continue here.
    widget.resume?.clear();
    _localIntent = _authStreamFailed && !intent.restore ? null : intent;
    setState(() {
      _openingUserId = widget.account.currentUser!.id;
      _offers = const [];
      _message = null;
    });
    await _load();
  }

  Future<MotionAgeStatus?> _ageStatus() async {
    try {
      return await Future.sync(widget.account.ageStatus);
    } catch (_) {
      return null;
    }
  }

  Future<void> _buy(StoreProductRef offer) async {
    if (_signedOut) {
      return _signInFromPage(
        MembershipIntent.purchase(
          productId: offer.productId,
          planId: offer.planId,
        ),
      );
    }
    if (_busy || _active || _consentRequired || !_sameUser) return;
    if (_declarationMissing || _mustWait) return;
    final answers = _answers;
    final stops = _stops;
    bool stopped() => !mounted || !_sameUser || stops != _stops;
    setState(() {
      _busy = true;
      _conflict = _ended = false;
      _message = MotionAccountString.openingStore;
    });
    try {
      // Something already paid for goes first, and this tap ends with its
      // answer: never a second payment on top of it.
      if (_hub.hasUnsettled) {
        await _hub.sendKept(person: true);
        if (stopped() || _active || answers != _answers) return;
        setState(() {
          _busy = false;
          _message = null;
          if (_hub.ageRequired) {
            _declarationMissing = true;
          } else if (_hub.hasUnsettled) {
            _message = MotionAccountString.verificationUnavailable;
          }
        });
        return;
      }
      // A purchase in another app may have landed since the page loaded: ask
      // the server, not a remembered answer, before money is asked for.
      final MotionMembershipStatus status;
      try {
        status = await widget.account.refreshMembershipStatus();
      } on Object {
        if (stopped() || _active) return;
        setState(() => _busy = false);
        _noteUnknown();
        return;
      }
      if (stopped()) return;
      if (status.active) {
        setState(() {
          _active = true;
          _busy = false;
          _message = MotionAccountString.membershipChanged;
        });
        return;
      }
      switch (await _hub.mayPurchase()) {
        case NewPurchasePermission.allowed:
          break;
        case NewPurchasePermission.ageRequired:
          if (stopped()) return;
          // The chosen plan goes on once the age is stated.
          _ageFor = MembershipIntent.purchase(
            productId: offer.productId,
            planId: offer.planId,
          );
          setState(() {
            _busy = false;
            _message = null;
            _declarationMissing = true;
          });
          return;
        case NewPurchasePermission.unknown:
          throw StateError('nobody could say whether a purchase may start');
      }
      if (stopped()) return;
      // One was handed over or answered while the server was asked: what the
      // page says about it stands, and nothing is paid on top of it.
      if (_active || answers != _answers) return;
      if (_hub.hasUnsettled || _mustWait) {
        setState(() {
          _busy = false;
          _message = null;
        });
        return;
      }
      _buying = true;
      await _hub.startPurchase(offer);
    } catch (_) {
      if (!mounted || stops != _stops) return;
      _buying = false;
      setState(() {
        _busy = false;
        _message = MotionAccountString.purchaseStartFailed;
        // The store refuses a plan it already holds: name the way out.
        _restoreRequired = _hub.restoreRequired;
      });
    }
  }

  /// OST-085: opens the account page, where the birth month and year are
  /// asked for, then loads this page again.
  Future<void> _openAccountForAge() async {
    final builder = widget.accountPageBuilder;
    if (builder == null || _busy) return;
    await Navigator.of(
      context,
    ).push<void>(MaterialPageRoute<void>(builder: builder));
    if (!mounted || !_sameUser) return;
    _localIntent = _ageFor;
    _ageFor = null;
    await _load();
  }

  /// The plan chosen when the server asked for the age first.
  MembershipIntent? _ageFor;

  Future<void> _restore() async {
    if (_signedOut) {
      return _signInFromPage(const MembershipIntent.restore());
    }
    if (_busy || !_sameUser) return;
    setState(() {
      _busy = true;
      _conflict = false;
      _message = MotionAccountString.lookingForPurchases;
    });
    final answers = _answers;
    final stops = _stops;
    try {
      await _hub.restore(member: _active).timeout(_restoreLimit);
      if (!mounted || !_sameUser || stops != _stops) return;
      setState(() {
        _busy = false;
        // A purchase that was already answered says more than this.
        if (answers == _answers) _message = MotionAccountString.foundPurchases;
      });
    } catch (_) {
      if (!mounted || stops != _stops) return;
      setState(() {
        _busy = false;
        _message = MotionAccountString.restoreFailed;
      });
    }
  }

  /// Long, because the store may ask for a password first.
  static const _restoreLimit = Duration(minutes: 2);

  int _answers = 0;

  /// A purchase is over and the next answer about the membership says it,
  /// whichever load brings it: another purchase can still give one.
  bool _endedNews = false;

  /// Shows what the root listener decided; the purchase itself was already
  /// verified and acknowledged there, page open or not.
  void _handleOutcome(MembershipPurchaseOutcome outcome) {
    if (!mounted || !_sameUser) return;
    // The app asked the store by itself; only what the person can use counts.
    if (outcome.unasked &&
        outcome.verified == null &&
        !outcome.restoreRequired &&
        !outcome.ageRequired) {
      return;
    }
    final update = outcome.update;
    final bought = _buying;
    if (update.kind == StorePurchaseKind.pending) {
      setState(() {
        if (bought) {
          _busy = _buying = false;
          _message = null;
        }
        // Named again by the store: a hold the person lifted stays lifted.
        if (bought || !_pendingSeen) _waitForApproval = true;
        _pendingSeen = true;
      });
      return;
    }
    _answers++;
    _buying = false;
    if (outcome.ageRequired) {
      if (_active) return;
      setState(() {
        _busy = false;
        _message = null;
        _offers = const [];
        _declarationMissing = true;
      });
      return;
    }
    if (outcome.ended) {
      _endedNews = true;
      unawaited(_load(fresh: true));
      return;
    }
    if (update.kind == StorePurchaseKind.canceled ||
        update.kind == StorePurchaseKind.failed) {
      setState(() {
        _busy = false;
        _conflict = false;
        _message = update.kind == StorePurchaseKind.canceled
            ? MotionAccountString.purchaseCanceled
            : MotionAccountString.storePurchaseFailed;
        _restoreRequired =
            update.kind == StorePurchaseKind.failed && _hub.restoreRequired;
      });
      return;
    }
    if (outcome.conflict) {
      setState(() {
        _busy = false;
        _message = null;
        _conflict = true;
      });
      return;
    }
    if (outcome.restoreRequired) {
      // A member needs no second purchase: say nothing.
      if (_active) return;
      setState(() {
        _busy = false;
        _message = null;
        _restoreRequired = true;
      });
      return;
    }
    if (outcome.failed ?? false) {
      setState(() {
        _busy = false;
        _conflict = false;
        _message = MotionAccountString.verificationUnavailable;
      });
      return;
    }
    setState(() {
      _busy = false;
      _conflict = false;
      if (outcome.verified != null) {
        _loadTurn++; // an older "no" on its way does not undo this
        _active = true;
        _statusUnknown = _waitForApproval = _declarationMissing = false;
        _recheck.wanted = false;
        _offers = const [];
        _message = MotionAccountString.membershipActive;
        unawaited(_loadValidUntil());
      } else {
        _message = MotionAccountString.purchaseNotVerified;
      }
    });
  }

  /// The family plan screen. A place taken or given up there changes the
  /// membership, so the server is asked again on the way back.
  Future<void> _openFamily(FamilyPlanTransport transport) async {
    final userId = _openingUserId;
    if (_busy || userId == null || !_sameUser) return;
    final exit = await Navigator.of(context).push<FamilyPlanExit>(
      MaterialPageRoute<FamilyPlanExit>(
        builder: (_) => FamilyPlanScreen(
          client: FamilyPlanClient(transport: transport, userId: userId),
          currentUserId: () => widget.account.currentUser?.id,
          accountPageBuilder: widget.accountPageBuilder,
        ),
      ),
    );
    if (!mounted || !_sameUser) return;
    if (exit == FamilyPlanExit.restore) return _restore();
    await _load(fresh: true);
  }

  Future<void> _open(Uri uri, MotionAccountString failure) async {
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } catch (_) {
      // The store app or a browser may be unavailable on this device.
    }
    if (!mounted) return;
    setState(() => _message = failure);
  }

  Widget _offer(StoreProductRef offer) {
    final yearly = offer.planId == 'yearly';
    final trialDays = offer.freeTrialDays;
    final terms = Text(
      trialDays == null
          ? offer.localizedPrice
          : MotionAccountLocalizations.of(context).trialThenPrice(
              yearly: yearly,
              days: trialDays,
              price: offer.localizedPrice,
            ),
    );
    final choose = FilledButton(
      onPressed: _busy || _mustWait ? null : () => _buy(offer),
      child: Text(_text(MotionAccountString.choose)),
    );
    // O2-059: a ListTile gives its end 56 of height, less than a button with
    // large text needs; the button stands under the price then.
    final under = largeText(context);
    return ListTile(
      contentPadding: hugeText(context)
          ? const EdgeInsets.symmetric(horizontal: OstinatoSpace.sm)
          : null,
      key: Key('ostinato-offer-${offer.productId}-${offer.planId}'),
      title: Text(
        _text(
          yearly ? MotionAccountString.yearly : MotionAccountString.monthly,
        ),
      ),
      subtitle: under
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                terms,
                const SizedBox(height: OstinatoSpace.sm),
                choose,
              ],
            )
          : terms,
      trailing: under ? null : choose,
    );
  }

  @override
  Widget build(BuildContext context) {
    final appName = _appId[0].toUpperCase() + _appId.substring(1);
    return Scaffold(
      appBar: AppBar(title: Text(_text(MotionAccountString.membershipTitle))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(OstinatoSpace.xlMinus),
          children: [
            if (_busy) const OstinatoBusyBar(),
            if (_restoreRequired && !_active) ...[
              const SizedBox(height: OstinatoSpace.md),
              Semantics(
                liveRegion: true,
                child: Text(
                  uiText(
                    context,
                    MembershipCopy.restoreRequired,
                    values: {'v0': _text(MotionAccountString.restorePurchases)},
                  ),
                  key: const Key('ostinato-membership-restore-required'),
                ),
              ),
            ] else if (_conflict || _ended || _message != null) ...[
              const SizedBox(height: OstinatoSpace.md),
              Semantics(
                liveRegion: true,
                child: Text(
                  _conflict
                      ? uiText(context, MembershipCopy.accountConflict)
                      : _ended
                      ? uiText(context, MembershipCopy.purchaseEnded)
                      : _text(_message!),
                ),
              ),
              // Whoever cannot use that other account needs a person's help.
              if (_conflict) ...[
                const SizedBox(height: OstinatoSpace.md),
                const SettingsHelpRow(),
              ],
            ],
            if (_sameUser && !_active && _hub.purchasePending) ...[
              const SizedBox(height: OstinatoSpace.md),
              Semantics(
                liveRegion: true,
                child: Text(
                  uiText(context, MembershipCopy.pendingApproval),
                  key: const Key('ostinato-membership-pending'),
                ),
              ),
            ],
            if (!_signedOut && !_sameUser)
              Text(_text(MotionAccountString.signInFirst))
            else if (_consentRequired)
              Text(_text(MotionAccountString.parentalConsentNeeded))
            else if (_active) ...[
              Text(_text(MotionAccountString.yourMembershipActive)),
              if (_validUntil != null)
                Text(
                  uiText(
                    context,
                    MembershipCopy.validUntil,
                    values: {
                      'v0': MaterialLocalizations.of(
                        context,
                      ).formatMediumDate(_validUntil!.toLocal()),
                    },
                  ),
                  key: const Key('ostinato-membership-valid-until'),
                ),
            ] else if (_declarationMissing) ...[
              Text(
                uiText(
                  context,
                  _hub.ageRequired
                      ? MembershipCopy.purchaseNeedsAge
                      : MembershipCopy.ageFirst,
                ),
                key: const Key('ostinato-membership-age-first'),
              ),
              FilledButton(
                key: const Key('ostinato-membership-age-first-button'),
                onPressed: _busy ? null : _openAccountForAge,
                child: Text(uiText(context, MembershipCopy.ageFirstButton)),
              ),
            ] else if (_statusUnknown)
              // The line above says it; "Refresh status" is the way on.
              const SizedBox.shrink()
            else if (!_busy && _offers.isEmpty)
              Text(_text(MotionAccountString.storeMembershipsUnavailable))
            else ...[
              Text(
                MotionAccountLocalizations.of(
                  context,
                ).membershipForApp(appName),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              Text(uiText(context, V1PaywallCopy.benefit)),
              if (v1CommonFreeLevel() case final level?)
                Text(
                  uiText(
                    context,
                    V1PaywallCopy.freeScope,
                    values: {'v0': level},
                  ),
                  key: const Key('ostinato-membership-free-scope'),
                ),
              for (final offer in _offers) _offer(offer),
              const SizedBox(height: OstinatoSpace.md),
              Text(_text(MotionAccountString.autoRenewTerms)),
              if (_storeFamilyControls)
                Text(_text(MotionAccountString.storeFamilyControlsNote)),
              if (_offers.any((offer) => offer.freeTrialDays != null))
                Text(_text(MotionAccountString.trialRenewTerms)),
            ],
            // Also for a limited account: looking and leaving stay possible.
            if (widget.familyPlan case final transport? when _sameUser) ...[
              OutlinedButton(
                key: const Key('ostinato-membership-family'),
                onPressed: _busy ? null : () => _openFamily(transport),
                child: Text(uiText(context, FamilyPlanCopy.title)),
              ),
              TextButton(
                key: const Key('ostinato-membership-cancel-help'),
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute<void>(
                    builder: (_) => const CancelHelpScreen(),
                  ),
                ),
                child: Text(uiText(context, FamilyPlanCopy.helpLink)),
              ),
            ],
            const SizedBox(height: OstinatoSpace.lg),
            OutlinedButton(
              onPressed: _busy || (!_signedOut && !_sameUser) ? null : _restore,
              child: Text(_text(MotionAccountString.restorePurchases)),
            ),
            TextButton(
              onPressed: _busy ? null : _refresh,
              child: Text(_text(MotionAccountString.refreshStatus)),
            ),
            TextButton(
              onPressed: () => _open(
                storeSubscriptionsUri(Theme.of(context).platform),
                MotionAccountString.storeSubscriptionOpenFailed,
              ),
              child: Text(_text(MotionAccountString.manageInStore)),
            ),
            TextButton(
              onPressed: () => _open(
                termsPageUri(_languageTag),
                MotionAccountString.linkOpenFailed,
              ),
              child: Text(_text(MotionAccountString.termsOfUse)),
            ),
            TextButton(
              onPressed: () => _open(
                privacyPageUri(_languageTag),
                MotionAccountString.linkOpenFailed,
              ),
              child: Text(_text(MotionAccountString.privacyPolicyTitle)),
            ),
            Text(_text(MotionAccountString.subscriptionDisclosure)),
            // OST-077 / OST-230: refunds are asked in the store; information
            // only, it changes neither the price nor the plan terms.
            Text(uiText(context, MembershipCopy.refundGuide)),
            TextButton(
              key: const Key('ostinato-refund-link'),
              onPressed: () => _open(
                storeRefundUri(Theme.of(context).platform),
                MotionAccountString.linkOpenFailed,
              ),
              child: Text(uiText(context, MembershipCopy.refundLink)),
            ),
          ],
        ),
      ),
    );
  }
}
