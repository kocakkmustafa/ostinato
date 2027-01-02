import 'app_theme.dart';
import 'design/ostinato_theme.dart' show ostinatoAppBuilder;
import 'app_theme_preferences.dart';

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kReleaseMode;
import 'package:flutter/material.dart';
import 'package:motion_account/motion_account.dart';
import 'package:motion_entitlements/motion_entitlements.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show AuthException, AuthState, FunctionException, LocalStorage;

import 'account_connection.dart';
import 'account_data_directory.dart';
import 'account_ownership_epoch.dart';
import 'account_removal/account_removal.dart';
import 'account_removal/account_removal_dialogs.dart';
import 'account_removal/removal_receipt.dart';
import 'account_root_files.dart';
import 'age_gate_store.dart';
import 'app_locale.dart';
import 'app_locale_preferences.dart';
import 'design/ostinato_tokens.dart';
import 'family/family_plan.dart';
import 'membership_purchase_hub.dart';
import 'membership_record_store.dart';
import 'membership_resume.dart';
import 'ostinato_membership_page.dart';
import 'play_pending_billing.dart';
import 'ostinato_paid_access.dart';
import 'ostinato_release_policy.dart';
import 'pending_purchase_store.dart';
import 'practice/setup/setup_profile_store.dart';
import 'parental_consent/age_rules.dart';
import 'parental_consent/consent_token_store.dart';
import 'recommended_update.dart';
import 'parental_consent/parental_consent_controller.dart';
import 'parental_consent/parental_consent_page.dart';
import 'ownership_guarded_account_client.dart';
import 'sensitive_screen/sensitive_screen_guard.dart';
import 'session/ostinato_session_storage.dart';
import 'session/session_install_guard.dart' show SessionInstallMarker;
import 'sync/progress_sync.dart';
import 'under_thirteen_store.dart';

const _url = String.fromEnvironment('MOTION_SUPABASE_URL');
const _publishableKey = String.fromEnvironment(
  'MOTION_SUPABASE_PUBLISHABLE_KEY',
);
const _redirect = 'com.yulalab.ostinato://auth/callback';

/// Starts Core's runtime. Only tests replace it; production uses
/// [MotionAccountRuntime.initialize] with the build configuration.
typedef MotionRuntimeStarter =
    Future<MotionAccountRuntime> Function({
      required Future<void> Function(String userId) onDeletedAccount,
      required Future<Iterable<String>> Function() localAccountIds,
      required MotionMembershipCache membershipCache,
    });

/// The shape of [MotionAccountRuntime.initialize] as [startMotionRuntime] uses
/// it; tests pass a fake instead of starting Supabase.
typedef MotionRuntimeInitializer =
    Future<MotionAccountRuntime> Function({
      required String url,
      required String publishableKey,
      required MotionApp app,
      required String emailRedirectTo,
      required Future<void> Function(String userId) onDeletedAccount,
      required Future<Iterable<String>> Function() localAccountIds,
      MotionMembershipCache? membershipCache,
      LocalStorage? sessionStorage,
      MotionLastConfirmationStore? lastConfirmationStore,
    });

/// Session-store events are fixed lowercase codes, never a value (OST-058).
@visibleForTesting
void logSessionStoreEvent(String code) => debugPrint('session_store: $code');

/// The production starter (OST-058): the session lives in the
/// Keychain/Keystore-backed store; null (unsupported platform or empty URL)
/// keeps Supabase's own default. Any doubt yields an in-memory store instead.
@visibleForTesting
Future<MotionAccountRuntime> startMotionRuntime({
  required Directory supportRoot,
  required Future<void> Function(String userId) onDeletedAccount,
  required Future<Iterable<String>> Function() localAccountIds,
  required MotionMembershipCache membershipCache,
  Iterable<String> leftSessions = const [],
  void Function(bool dropped)? onLeftSessions,
  @visibleForTesting LocalStorage? storage,
  MotionLastConfirmationStore? lastConfirmationStore,
  MotionRuntimeInitializer initialize = MotionAccountRuntime.initialize,
}) async {
  final sessionStorage =
      storage ??
      await createOstinatoSessionStorage(
        supabaseUrl: _url,
        marker: SessionInstallMarker(directory: supportRoot),
        onEvent: logSessionStoreEvent,
      );
  // Until the store has said so.
  if (leftSessions.isNotEmpty && sessionStorage != null) {
    onLeftSessions?.call(false);
  }
  return initialize(
    url: _url,
    publishableKey: _publishableKey,
    app: MotionApp.ostinato,
    emailRedirectTo: _redirect,
    onDeletedAccount: onDeletedAccount,
    localAccountIds: localAccountIds,
    membershipCache: membershipCache,
    // O2-060: accounts whose sign-out the last run could not finish.
    sessionStorage: sessionStorage == null || leftSessions.isEmpty
        ? sessionStorage
        : LeftSessionStorage(
            sessionStorage,
            leftSessions,
            onDropped: onLeftSessions,
          ),
    // O2-116: a start without a network lets this person in for seven days.
    lastConfirmationStore:
        lastConfirmationStore ??
        OstinatoLastConfirmationStore(supportRoot: supportRoot),
  );
}

const _progressSyncOpen = ostinatoProgressSyncAvailable;

/// While syncing is closed a release build leaves its code out, whatever a
/// caller passes (O2-090).
const _progressSyncInBuild = _progressSyncOpen || !kReleaseMode;

/// The only production account wiring. The common identity comes from Core;
/// Ostinato removes only its own local history after account deletion.
Future<(MotionAccountRuntime, AccountConnection)> initializeMotionAccount({
  @visibleForTesting Directory? supportDirectory,
  @visibleForTesting MotionRuntimeStarter? startRuntime,
  // Only tests replace the session store and Core's start behind the app's own.
  @visibleForTesting LocalStorage? sessionStorage,
  @visibleForTesting
  MotionRuntimeInitializer initializeRuntime = MotionAccountRuntime.initialize,
  // O2-090: closed by default. Only tests pass another value.
  @visibleForTesting bool progressSyncAvailable = _progressSyncOpen,
  // ADR-008: the parent path under 13 is closed in every build and has no
  // switch (O2-091). Only screen tests pass another value.
  @visibleForTesting bool parentalConsentEnabled = false,
  // O2-057: closed by default. Only screen tests pass another value.
  @visibleForTesting bool ageQuestionAtOpening = ostinatoAgeQuestionAtOpening,
}) async {
  final supportRoot =
      supportDirectory ?? await getApplicationSupportDirectory();
  // Permanent receipts can arrive during Core initialization. The same root
  // authority already remembers old pending resource closures before that await.
  final coordinator = AccountDeletionCoordinator.forRoot(supportRoot);
  final ageGate = AgeGateStore(directory: supportRoot);
  final consentTokens = ConsentTokenStore(directory: supportRoot);
  // OST-044 (C), H-28: finish a restriction marker that account deletion could
  // not write (fail-closed retry). Never throws, never invents a marker.
  await settleDeviceRestriction(supportRoot);
  await settleDamagedCopies(supportRoot);
  await FileSetupProfileStore.settle(supportRoot);
  final ageBlocked = await ageGate.read();
  final underThirteenStore = UnderThirteenStore(directory: supportRoot);
  final underThirteen = await underThirteenStore.readWith(
    consentTokens.started,
  );
  // DEN-KT-03 (OST-083): Ostinato opts into Core's membership cache. The last
  // server-verified answer lives in a file on the device (answer only, no
  // token or receipt) so paid content can open at once and offline for seven
  // days. Core forgets it on sign-out and on a change of account; both account
  // deletion paths below forget it before they erase local data.
  final membershipCache = MotionMembershipCache(
    store: OstinatoMembershipRecordStore(directory: supportRoot),
  );
  // O2-116: who may start without a network. One store for Core and for the
  // deletions below, so that its writes and clears keep their order.
  final lastConfirmed = OstinatoLastConfirmationStore(supportRoot: supportRoot);
  // O2-060: one receipt for each deletion, whichever path reports it.
  final receipts = RemovalReceipts();
  final removal = AccountRemoval(
    root: supportRoot,
    receipts: receipts,
    membershipCache: membershipCache,
    forgetConfirmation: lastConfirmed.forget,
  );
  final leftRemovals = await removal.pending();
  // O2-116: a store that says nothing is Supabase's own; [finish] signs out.
  var leftSessionsDropped = true;
  Future<void> clearLocalAccountData(String userId) => receipts.forDeletion(
    userId,
    () => forgetMembershipThen(
      membershipCache,
      () => removal.eraseDeleted(
        userId,
        () => deleteAccountData(supportRoot, userId),
      ),
      forgetConfirmation: () => lastConfirmed.forget(userId),
    ),
  );
  // The app was closed in the middle of a sign-out that removes the data, or
  // of a deletion. "removed" is left alone: that person may be back.
  for (final left in leftRemovals) {
    if (left.step == RemovalStep.removed) continue;
    unawaited(
      lastConfirmed.forget(left.accountUserId).catchError((Object _) {}),
    );
  }
  final start =
      startRuntime ??
      ({
        required Future<void> Function(String userId) onDeletedAccount,
        required Future<Iterable<String>> Function() localAccountIds,
        required MotionMembershipCache membershipCache,
      }) => startMotionRuntime(
        supportRoot: supportRoot,
        onDeletedAccount: onDeletedAccount,
        localAccountIds: localAccountIds,
        membershipCache: membershipCache,
        leftSessions: [
          for (final left in leftRemovals)
            if (left.step == RemovalStep.removing) left.accountUserId,
        ],
        onLeftSessions: (dropped) => leftSessionsDropped = dropped,
        storage: sessionStorage,
        lastConfirmationStore: lastConfirmed,
        initialize: initializeRuntime,
      );
  // Asked before the start, which may write it anew.
  var sessionExpected = true;
  try {
    final marker = SessionInstallMarker(directory: supportRoot);
    sessionExpected = await marker.isSet() || await marker.isPlain();
  } on Object {
    // Not readable: nothing is deleted.
  }
  final runtime = await start(
    onDeletedAccount: (userId) => receipts.forDeletion(
      userId,
      () => forgetMembershipThen(
        membershipCache,
        () => removal.eraseDeleted(
          userId,
          () => coordinator.eraseConfirmed(userId),
        ),
        forgetConfirmation: () => lastConfirmed.forget(userId),
      ),
    ),
    localAccountIds: () async => localAccountIds(supportRoot),
    membershipCache: membershipCache,
  );
  receipts.signedIn(runtime.account.currentUser?.id);
  // O2-116: what an earlier sign-out could not delete goes now, as the person
  // was told. A session that should be here may only be unreadable today; its
  // record stays.
  if (!sessionExpected && runtime.account.currentUser == null) {
    unawaited(lastConfirmed.clear().catchError((Object _) {}));
  }
  // The files are not waited for.
  unawaited(
    removal.finish(
      leftRemovals,
      runtime.account,
      sessionsDropped: leftSessionsDropped,
    ),
  );
  return (
    runtime,
    bindMotionAccountRuntime(
      runtime,
      deletionCoordinator: coordinator,
      clearLocalData: clearLocalAccountData,
      ageBlocked: ageBlocked,
      onAgeBlocked: ageGate.markBlocked,
      underThirteen: underThirteen,
      onUnderThirteen: underThirteenStore.note,
      consentTokenStore: consentTokens,
      progressSyncAvailable: progressSyncAvailable,
      parentalConsentEnabled: parentalConsentEnabled,
      ageQuestionAtOpening: ageQuestionAtOpening,
      supportDirectory: supportRoot,
      removal: removal,
    ),
  );
}

/// The production page builder and its app lifetime binding. The app host
/// removes resource listeners before releasing the runtime with disposeBinding.
AccountConnection bindMotionAccountRuntime(
  MotionAccountRuntime runtime, {
  required Future<void> Function(String userId) clearLocalData,
  required AccountDeletionCoordinator deletionCoordinator,
  bool ageBlocked = false,
  Future<void> Function()? onAgeBlocked,
  // O2-057: the kept answer, and how a new one is kept.
  UnderThirteenAnswer underThirteen = UnderThirteenAnswer.none,
  Future<void> Function(DateTime day)? onUnderThirteen,
  // ADR-008: the parent path under 13 is closed in every build and has no
  // switch (O2-091). Only tests pass another value.
  @visibleForTesting bool parentalConsentEnabled = false,
  @visibleForTesting bool ageQuestionAtOpening = ostinatoAgeQuestionAtOpening,
  ConsentTokenStorage? consentTokenStore,
  @visibleForTesting Stream<AuthState>? ownerAuthChanges,
  // OST-044 (D): only tests replace the store link opener.
  @visibleForTesting Future<bool> Function(Uri uri)? openUrl,
  // OST-119 (b): only tests replace the store and the server check.
  @visibleForTesting PurchaseAdapter? purchaseAdapter,
  @visibleForTesting ServerAdapter? purchaseServer,
  @visibleForTesting NewPurchaseCheck? purchaseCheck,
  // O2-088: closed by default. Only tests pass another value.
  @visibleForTesting bool progressSyncAvailable = _progressSyncOpen,
  // OS-52: closed by default, and no build carries a way to ask the server.
  // Only tests pass other values.
  @visibleForTesting bool familyPlanAvailable = ostinatoFamilyPlanAvailable,
  @visibleForTesting FamilyPlanTransport? familyPlanTransport,
  // Where the accounts' files are; null: asked of the platform.
  Directory? supportDirectory,
  // O2-060: without it a sign-out asks nothing and keeps the data.
  AccountRemoval? removal,
}) {
  removal?.follow(runtime.userId);
  final ownership = AccountOwnershipEpoch(
    runtime: runtime,
    deletionCoordinator: deletionCoordinator,
    ownerAuthChanges: ownerAuthChanges,
  );
  var disposed = false;
  // Core's 13+ check: an under-13 result is persisted once and passed back on
  // every later page so another age on this device cannot reopen sign-up.
  var underAgeBlocked = ageBlocked;
  // Counts also when it cannot be written; then it is written again around the
  // parent page, where an approval could end the other trace, the wait token.
  // The first month stays: the parent is asked for the child of that answer. It
  // outlives the approved account, so ordinary sign-up stays closed (O2-057).
  var underThirteenAnswer = underThirteen;
  var answerKept = underThirteen.month != null;
  Future<void> keepAnswer() async {
    final month = underThirteenAnswer.month;
    if (answerKept || month == null) return;
    answerKept = true;
    try {
      await onUnderThirteen?.call(month);
    } on Object {
      answerKept = false;
    }
  }

  void answerUnderThirteen() {
    if (underThirteenAnswer.month == null) {
      underThirteenAnswer = UnderThirteenAnswer(month: ageToday());
    }
    keepAnswer().ignore();
  }

  void blockUnderAge() {
    // The page asks this only of a signed-in account when the parent path is
    // open. A child without an approval is not a refused one: no block.
    if (parentalConsentEnabled) return answerUnderThirteen();
    if (underAgeBlocked) return;
    underAgeBlocked = true;
    onAgeBlocked?.call().ignore();
  }

  final storefrontCountry = defaultTargetPlatform == TargetPlatform.android
      ? PlayPendingBilling.storefrontCountry
      : motionStorefrontCountry;

  final consentTokens = consentTokenStore ?? const ConsentTokenStore();
  // O2-044: a refusal replaces an account page that is still open below.
  final refused = ValueNotifier(ageBlocked);

  Future<void> openParentalConsent(BuildContext context) async {
    if (!context.mounted) return;
    keepAnswer().ignore();
    final controller = ParentalConsentController(
      gateway: MotionAccountConsentGateway(runtime.account),
      tokenStore: consentTokens,
      markBlocked: () async {
        refused.value = underAgeBlocked = true;
        await onAgeBlocked?.call();
      },
      locale: Localizations.localeOf(context).languageCode,
      blocked: underAgeBlocked,
    );
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ParentalConsentPage(
          controller: controller,
          storefrontCountry: storefrontCountry,
          answeredOn: underThirteenAnswer.month,
        ),
      ),
    );
    keepAnswer().ignore();
    controller.dispose();
  }

  // O2-044: under 13 was the answer on this device, so only the parent path
  // makes an account, also offline and after a restart. Unreadable: closed.
  Future<bool> underThirteenHere() async {
    if (underAgeBlocked || underThirteenAnswer.given) return true;
    if (!parentalConsentEnabled) return false;
    try {
      return await consentTokens.started();
    } on Object {
      return true;
    }
  }

  Future<bool> signUpClosed(MotionAgeDeclaration age) async =>
      await underThirteenHere() &&
      (underAgeBlocked ||
          !turnedThirteenSince(
            age.birthYear,
            age.birthMonth,
            ageToday(),
            answeredOn: underThirteenAnswer.month,
          ));

  // An "under 13" answer that was kept while a parent path was open: with the
  // path closed it is the block of today for a new account.
  bool closedWithoutParentPath() =>
      !parentalConsentEnabled &&
      underThirteenAnswer.given &&
      runtime.account.currentUser == null;

  // A signed-in account that said "under 13": the page says why its age fields
  // are closed. From the next month on somebody can have turned 13.
  bool answerStands() {
    if (!parentalConsentEnabled ||
        !underThirteenAnswer.given ||
        runtime.account.currentUser == null) {
      return false;
    }
    final month = underThirteenAnswer.month;
    final today = ageToday();
    return month == null ||
        (month.year == today.year && month.month == today.month);
  }

  // OST-119 (b): one purchase listener for the whole app, created on first
  // use (launch or first membership page) and closed with the binding.
  MembershipPurchaseHub? purchaseHub;
  final membershipOpened = ValueNotifier<int>(0);

  Widget accountPage(BuildContext hostContext, {bool ageQuestion = false}) {
    final pageOwnership = ownership.capturePage();
    // OST-044 (D), H-6 (a) and OST-229: shortcut to the store's own
    // subscription management, the same link as the membership page (one
    // source). The deletion dialog can outlive its page, so a dead host
    // context does nothing instead of reading a theme that is gone.
    void manageSubscription() {
      if (!hostContext.mounted) return;
      unawaited(openStoreSubscriptions(hostContext, open: openUrl));
    }

    // OST-203: hesap ekranı görünürken son uygulamalar görüntüsü maskelenir.
    Widget page() => SensitiveScreenGuard(
      child: MotionAccountPage(
        // Core consults widget.account again after its dialog awaits. An epoch
        // change must dispose that State before a rebuild supplies a new client;
        // ordinary same-epoch rebuilds retain form state and the open dialog.
        key: ValueKey<(AccountOwnershipEpoch, int)>((
          pageOwnership.owner,
          pageOwnership.epoch,
        )),
        account: OwnershipGuardedAccountClient(
          delegate: runtime.account,
          ownership: ownership,
          pageOwnership: pageOwnership,
          signUpClosed: parentalConsentEnabled || underThirteenAnswer.given
              ? signUpClosed
              : null,
          onSignUpClosed: parentalConsentEnabled
              ? () => openParentalConsent(hostContext).ignore()
              : null,
          removal: removal,
          askSignOut: () =>
              askSignOutChoice(hostContext, syncOffered: progressSyncAvailable),
          onRecentSignInNeeded: () => showRecentSignInNeeded(
            hostContext,
            signOut: () =>
                removal?.signOutAndKeep(runtime.account) ??
                runtime.account.signOut(),
          ).ignore(),
          onAgeStated: () => unawaited(purchaseHub?.sendKept(again: true)),
          limitUndeclaredAge: ageQuestionAtOpening,
        ),
        initialPasswordRecovery: runtime.isPasswordRecovery,
        clearLocalData: clearLocalData,
        onRetryIdentity: runtime.refreshIdentity,
        ageBlocked:
            underAgeBlocked || answerStands() || closedWithoutParentPath(),
        onAgeBlocked: blockUnderAge,
        storefrontCountry: storefrontCountry,
        clock: ageToday,
        limitUndeclaredAge: ageQuestionAtOpening,
        ageQuestionOnly: ageQuestion,
        onAgeQuestionClosed: ageQuestion
            ? () => _closeRoute(hostContext)
            : null,
        // ADR-008: with the path closed these stay at Core's defaults, so an
        // under-13 result is the permanent block exactly as before.
        underThirteenConsentEnabled: parentalConsentEnabled,
        onUnderThirteen: parentalConsentEnabled
            ? () {
                answerUnderThirteen();
                openParentalConsent(hostContext).ignore();
              }
            : null,
        // Core's account page links only to Core's membership page (with
        // Motion+); Ostinato does not offer Motion+, so Settings links to the
        // Ostinato page instead.
        membershipAvailable: false,
        teenPurchasePolicy: ostinatoTeenPurchasePolicy,
        onManageSubscription: manageSubscription,
        // OST-229: same closure inside the deletion dialog (deleting the
        // account does not cancel a store subscription); the two places
        // cannot drift apart.
        onManageSubscriptionInDeleteDialog: manageSubscription,
      ),
    );
    if (!parentalConsentEnabled) return page();
    return ValueListenableBuilder(
      valueListenable: refused,
      builder: (_, value, _) =>
          KeyedSubtree(key: ValueKey(value), child: page()),
    );
  }

  // Core's membership page always shows Motion+, which Ostinato does not
  // offer, so the app opens its own page with the Ostinato plans only. A plan
  // chosen while signed out is carried across sign-in by [resume].
  final resume = MembershipResume();
  MembershipPurchaseHub hub() => purchaseHub ??= MembershipPurchaseHub(
    account: runtime.account,
    store:
        purchaseAdapter ??
        FlutterPurchaseAdapter(
          appId: runtime.account.app.name,
          currentUserId: () => runtime.account.currentUser?.id,
          billing: defaultTargetPlatform == TargetPlatform.android
              ? PlayPendingBilling.connected(
                  currentUserId: () => runtime.account.currentUser?.id,
                  lookAgain: () async => purchaseHub?.catchUp(force: true),
                )
              : null,
        ),
    server:
        purchaseServer ??
        SupabasePurchaseServerAdapter(runtime.account.supabase),
    purchaseCheck:
        purchaseCheck ??
        SupabaseNewPurchaseCheck(
          supabase: runtime.account.supabase,
          appId: runtime.account.app.name,
        ),
    onOpened: () => membershipOpened.value++,
    pendingStore: supportDirectory == null
        ? null
        : PendingPurchaseStore(supportDirectory),
    asksStoreForUnfinished: defaultTargetPlatform == TargetPlatform.android,
  );
  // O2-059: a purchase that finished while the app was closed, or that waits
  // for an answer, is looked for at launch, after a sign-in and on every
  // return to the app.
  AppLifecycleListener? purchaseReturn;
  void afterSignIn() => unawaited(purchaseHub?.catchUp(force: true));
  void startPurchases() {
    if (disposed || purchaseReturn != null) return;
    hub().start();
    purchaseReturn = AppLifecycleListener(
      onResume: () => unawaited(purchaseHub?.catchUp()),
    );
    runtime.userId.addListener(afterSignIn);
    unawaited(hub().catchUp(force: true));
  }

  Widget membershipPage(BuildContext _) => OstinatoMembershipPage(
    account: runtime.account,
    purchaseHub: hub(),
    accountPageBuilder: accountPage,
    resume: resume,
    teenPurchasePolicy: ostinatoTeenPurchasePolicy,
    parentalConsentOpen: parentalConsentEnabled,
    familyPlan: familyPlanAvailable ? familyPlanTransport : null,
  );

  final progressSync = _progressSyncInBuild && progressSyncAvailable
      ? ProgressSync(
          transport: (request) => _askProgressService(runtime, request),
          owner: () {
            final id = runtime.userId.value;
            return id != null &&
                    runtime.isCurrentSessionVerified &&
                    ownership.value
                ? (userId: id.toLowerCase(), epoch: ownership.revision)
                : null;
          },
          ownerChanges: Listenable.merge([
            ownership,
            runtime.identityVerification,
          ]),
          directoryProvider: supportDirectory == null
              ? null
              : () async => supportDirectory,
        )
      : null;

  return AccountConnection(
    userId: runtime.userId,
    passwordRecovery: runtime.passwordRecovery,
    identityBoundary: ownership,
    resourceAdmission: ownership,
    disposeBinding: () {
      if (disposed) return;
      disposed = true;
      runtime.userId.removeListener(afterSignIn);
      purchaseReturn?.dispose();
      purchaseHub?.dispose();
      membershipOpened.dispose();
      progressSync?.dispose();
      removal?.dispose();
      ownership.dispose();
      runtime.dispose();
    },
    pageBuilder: accountPage,
    membershipPageBuilder: ostinatoPaidFeaturesAvailable
        ? membershipPage
        : null,
    membershipResume: resume,
    ageQuestion: ageQuestionAtOpening
        ? AgeQuestion(
            missing: () async =>
                !await underThirteenHere() &&
                !(await runtime.account.ageStatus()).declared,
            pageBuilder: (context) => accountPage(context, ageQuestion: true),
          )
        : null,
    progressSync: progressSync,
    removalReceipts: removal?.receipts,
    ageStatus: runtime.account.ageStatus,
    startPurchaseListener: ostinatoPaidFeaturesAvailable
        ? startPurchases
        : null,
    membershipOpened: ostinatoPaidFeaturesAvailable ? membershipOpened : null,
    // Signed out, the app's membership page comes first (plans and prices,
    // then sign-in on purchase); signed in, Core's gate runs unchanged.
    // A signed-in account whose last server-verified answer is "active" (and
    // not older than Core's offline grace) opens at once while the server is
    // asked in the background; a "no" then locks the NEXT start. Everything
    // else takes the existing path unchanged. Camera practice is not touched.
    requirePaidAccess: (context) => paidAccessFromRemembered(
      runtime.account,
      salesAvailable: ostinatoPaidFeaturesAvailable,
      otherwise: () => requireOstinatoPaidAccess(
        context,
        account: runtime.account,
        membershipPageBuilder: membershipPage,
        salesAvailable: ostinatoPaidFeaturesAvailable,
        coreGate: () => requireMotionPaidAccess(
          context,
          account: runtime.account,
          accountPageBuilder: accountPage,
          membershipPageBuilder: membershipPage,
          salesAvailable: ostinatoPaidFeaturesAvailable,
          teenPurchasePolicy: ostinatoTeenPurchasePolicy,
        ),
      ),
    ),
    hasPaidAccess: () => paidAccessFromRemembered(
      runtime.account,
      salesAvailable: ostinatoPaidFeaturesAvailable,
      otherwise: () => ostinatoHasPaidAccess(
        runtime.account,
        salesAvailable: ostinatoPaidFeaturesAvailable,
      ),
    ),
  );
}

/// Leaves the page of [context], also from below a dialog.
void _closeRoute(BuildContext context) {
  if (!context.mounted) return;
  final route = ModalRoute.of(context);
  if (route == null || !route.isActive) return;
  final navigator = Navigator.of(context);
  route.isCurrent ? navigator.pop() : navigator.removeRoute(route);
}

/// One request to the progress service with the session of this moment. An
/// answer with an error status is an answer; no answer throws.
Future<({int status, Object? body})> _askProgressService(
  MotionAccountRuntime runtime,
  Map<String, Object?> request,
) async {
  try {
    final answer = await runtime.account.supabase.functions.invoke(
      'motion-ostinato-progress',
      body: request,
    );
    return (status: answer.status, body: answer.data as Object?);
  } on FunctionException catch (error) {
    return (status: error.status, body: error.details as Object?);
  }
}

/// Forgets the remembered membership answer around [erase] (local data
/// removal after a verified account deletion). The forget is started first -
/// the answer is gone from memory and the file delete is queued before [erase]
/// runs - but [erase] never waits for the file: Core's erase publishes its
/// denial and tombstone synchronously on purpose. A failing [erase] still
/// reaches the caller, after the forget has finished. Core's cache swallows
/// file errors, so a file that cannot be deleted stays behind bound to the
/// deleted account's id and never answers for anyone else.
///
/// [forgetConfirmation] goes the same way (O2-116): an app that is closed
/// between the erase and the sign-out must not open the deleted account
/// offline. It is waited for two seconds at most, like the cache.
Future<T> forgetMembershipThen<T>(
  MotionMembershipCache cache,
  Future<T> Function() erase, {
  Future<void> Function()? forgetConfirmation,
}) async {
  final forgotten = Future.wait<void>([
    cache.clear(),
    // A failure must not stop the erase; Core clears again at the sign-out.
    if (forgetConfirmation != null)
      forgetConfirmation()
          .timeout(const Duration(seconds: 2))
          .catchError((Object _) {}),
  ]);
  try {
    return await erase();
  } finally {
    await forgotten;
  }
}

/// Opens paid content from the last server-verified answer (DEN-KT-03): for a
/// signed-in account whose remembered answer is "active" and within Core's
/// offline grace (seven days) this returns true at once and asks the server in
/// the background. A "no" from the server is remembered and shows at the NEXT
/// start (nothing is re-checked mid-lesson); a server that cannot be reached
/// changes nothing until the seven days end.
///
/// Anything else - sales closed, signed out, nothing remembered, a remembered
/// "no", an answer of another account, an older one, any error - is [otherwise],
/// the path the app already had.
Future<bool> paidAccessFromRemembered(
  MotionAccountClient account, {
  required bool salesAvailable,
  required Future<bool> Function() otherwise,
}) async {
  if (!salesAvailable) return otherwise();
  final userId = account.currentUser?.id;
  if (userId == null) return otherwise();
  MotionMembershipStatus? remembered;
  try {
    remembered = await account.cachedMembershipStatus();
  } on Object {
    remembered = null;
  }
  if (remembered == null ||
      !remembered.active ||
      account.currentUser?.id != userId) {
    return otherwise();
  }
  unawaited(_verifyInBackground(account, userId));
  return true;
}

Future<void> _verifyInBackground(
  MotionAccountClient account,
  String userId,
) async {
  // A read that starts with an expired access token can be refused (or fail
  // verification) while the session refresh lands inside that same read, so one
  // refusal is not enough to forget a remembered member: ask once more after
  // the first read has finished, then forget only on a second refusal.
  for (var attempt = 0; attempt < 2; attempt++) {
    try {
      // Fresh answers are reused; a stale one asks the server and renews it.
      final status = await account.membershipStatus();
      if (account.currentUser?.id == userId) {
        RecommendedUpdateNotice.consider(status);
      }
      return;
    } on Object catch (error) {
      if (account.currentUser?.id != userId) return;
      // Anything but a definite refusal (offline, server down, timeout, 429):
      // the remembered answer stands until its seven days end.
      if (!_isDefiniteRefusal(error)) return;
      if (attempt == 0) continue;
      // The server answered "no / not you" twice - that is not "unreachable".
      // The remembered "active" must not keep opening lessons: forget it, so
      // the NEXT start takes the path the app had before the cache.
      try {
        await account.clearMembershipCache();
      } on Object {
        // Best effort; the next start asks the server again anyway.
      }
    }
  }
}

/// The failures Core itself never answers from the offline grace: a definite
/// 401/403, a sign-in that no longer holds, and a response that did not verify.
/// One of them is asked again before the remembered answer is forgotten.
bool _isDefiniteRefusal(Object error) =>
    error is AuthException ||
    error is StateError ||
    (error is FunctionException &&
        (error.status == 401 || error.status == 403));

/// Missing or invalid build configuration must never open a guest shell as a
/// substitute for the required shared account.
class AccountStartupFailure extends StatelessWidget {
  const AccountStartupFailure({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    theme: OstinatoThemes.light,
    darkTheme: OstinatoThemes.dark,
    themeMode: AppThemeScope.modeOf(context),
    themeAnimationDuration: Duration.zero,
    locale: AppLocaleScope.maybeOf(context) == null
        ? null
        : Localizations.localeOf(context),
    localeListResolutionCallback: resolveAppLocales,
    supportedLocales: appSupportedLocales,
    localizationsDelegates: appLocalizationsDelegates,
    builder: ostinatoAppBuilder,
    home: Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(OstinatoSpace.xl),
            child: Text(
              localized(
                context,
                'Sign-in is unavailable in this build. Please try an updated version.',
                'Bu sürümde giriş kullanılamıyor. Lütfen güncel bir sürüm dene.',
              ),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    ),
  );
}
