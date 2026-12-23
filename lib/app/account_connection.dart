import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'membership_resume.dart';
import 'sync/progress_sync.dart';

/// A captured app resource, retired synchronously before its close is awaited.
/// waitForClosed must reject uncertain or unsuccessful close readback.
abstract interface class AccountResourceDrain {
  void retire();
  Future<void> waitForClosed();
}

/// Immutable data ownership; this does not establish Auth verification.
abstract interface class AccountResourceDrainRegistration {
  String? get accountUserId;
  bool get isGuest;
  bool get hasNamespace;
  int get capturedHostEpoch;
  Future<void> retireAndDrain();
}

/// The same actor always returns its original registration/namespace, even
/// after successful closure. A new resource period must use a new actor.
abstract interface class AccountResourceDrainRegistry {
  AccountResourceDrainRegistration registerResource({
    required AccountResourceDrain resource,
  });
}

/// Package-independent seam for the shared Motion account screen. The host
/// supplies the real auth state and account page after motion_account has a
/// pinable Git revision. No local account or premium state is fabricated.
class AccountConnection {
  const AccountConnection({
    required this.userId,
    required this.pageBuilder,
    this.passwordRecovery,
    this.identityBoundary,
    this.resourceAdmission,
    this.disposeBinding,
    this.requirePaidAccess,
    this.hasPaidAccess,
    this.requireCameraAccess,
    this.membershipPageBuilder,
    this.membershipResume,
    this.startPurchaseListener,
    this.ageQuestion,
    this.progressSync,
  });

  /// O2-057: the age question at the opening; null while it is switched off.
  final AgeQuestion? ageQuestion;

  /// OST-119 (b): starts the app's single store purchase listener at launch,
  /// so a purchase approved later (Ask-to-Buy, Play parental approval) is
  /// verified and acknowledged even with the membership page closed.
  final VoidCallback? startPurchaseListener;

  final ValueListenable<String?> userId;
  final WidgetBuilder pageBuilder;

  /// A recovery callback can keep the same user ID. The shared runtime owns
  /// this signal; the shell uses it only to retire navigation and resources.
  final ValueListenable<bool>? passwordRecovery;

  /// Retires routes on public auth/identity boundaries, including a fresh
  /// same-UUID session. Core still decides which phase can enter.
  final Listenable? identityBoundary;

  /// App resource denial only; Core alone decides identity admission.
  final ValueListenable<bool>? resourceAdmission;

  /// Owned by the app host; route rebuilds never dispose the shared binding.
  final VoidCallback? disposeBinding;

  /// Paid lessons and independent practice (Core `requireMotionPaidAccess`).
  final Future<bool> Function(BuildContext)? requirePaidAccess;

  /// Side-effect free read of the same fact: a signed-in account whose
  /// membership the server reports active. No sign-in screen, no membership
  /// page, no snack bar. Null = unknown (callers treat it as not a member).
  final Future<bool> Function()? hasPaidAccess;

  /// Camera setup, measurement and scoring (Core `requireMotionCameraAccess`);
  /// closed in this release whatever the membership.
  final Future<bool> Function(BuildContext)? requireCameraAccess;

  /// The membership page (status, plans, restore) shown from Settings; null
  /// when the account page itself links to it or nothing is sold.
  final WidgetBuilder? membershipPageBuilder;

  /// A purchase or restore a signed-out user started on the membership page;
  /// the signed-in shell reopens that page to continue it after sign-in.
  final MembershipResume? membershipResume;

  /// Lesson progress between two phones (O2-088). Null while
  /// `ostinatoProgressSyncAvailable` is false: nothing is shown or sent.
  final ProgressSync? progressSync;
}

/// The age question for an account that never stated its age.
class AgeQuestion {
  AgeQuestion({required this.missing, required this.pageBuilder});

  /// True only when the server answered and there is no age. Offline or in
  /// doubt nothing is asked.
  final Future<bool> Function() missing;
  final WidgetBuilder pageBuilder;

  /// The account that has seen the question since the start.
  String? askedUserId;
}

class AccountScope extends InheritedWidget {
  const AccountScope({
    required this.connection,
    required this.currentUserId,
    required super.child,
    super.key,
  });

  final AccountConnection? connection;
  final String? currentUserId;

  static AccountScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AccountScope>();

  @override
  bool updateShouldNotify(AccountScope oldWidget) =>
      connection != oldWidget.connection ||
      currentUserId != oldWidget.currentUserId;
}
