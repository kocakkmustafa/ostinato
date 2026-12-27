import 'package:flutter/material.dart';
import 'package:motion_account/motion_account.dart';

import 'course_access.dart';

/// Paid-lesson gate (store review 2026-11-02, screen 37).
///
/// Core's gate sends a signed-out user straight to the sign-in screen with
/// no explanation. While sales are open and the app owns its membership
/// page, a signed-out user sees that page first (plans, store prices,
/// terms); it asks for sign-in when they subscribe or restore. Afterwards
/// the lesson opens only for a signed-in account whose membership the server
/// reports active. Signed-in users go through Core's gate ([coreGate]).
///
/// Core's gate opens the membership page when its answer comes, also over a
/// page the learner has gone on to meanwhile (O2-065). So a signed-in account
/// is asked about here first. A no goes to Core's gate, which finds that answer
/// remembered, only while the page of [context] is still on top.
Future<bool> requireOstinatoPaidAccess(
  BuildContext context, {
  required MotionAccountClient account,
  required WidgetBuilder? membershipPageBuilder,
  required bool salesAvailable,
  required Future<bool> Function() coreGate,
}) async {
  if (!salesAvailable) return coreGate();
  if (account.currentUser != null) {
    final active = await _askMembership(context, account);
    return active == false ? coreGate() : active ?? false;
  }
  if (membershipPageBuilder == null) return coreGate();
  await Navigator.of(
    context,
  ).push<void>(MaterialPageRoute<void>(builder: membershipPageBuilder));
  if (!context.mounted) return false;
  return await _askMembership(context, account) ?? false;
}

/// Null: signed out, another account by now, the page of [context] was left,
/// or no answer. The last is said while the page is still on top.
Future<bool?> _askMembership(
  BuildContext context,
  MotionAccountClient account,
) async {
  final userId = account.currentUser?.id;
  if (userId == null) return null;
  try {
    final active = await account.hasActiveMembership().timeout(
      motionMembershipCheckTimeout,
    );
    if (!context.mounted || !isTopPage(context)) return null;
    return account.currentUser?.id == userId ? active : null;
  } catch (_) {
    if (context.mounted && isTopPage(context)) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(
            MotionAccountLocalizations.of(
              context,
            ).text(MotionAccountString.membershipVerificationFailed),
          ),
        ),
      );
    }
    return null;
  }
}

/// The membership could not be checked: no answer from the server and no
/// confirmed one of the last seven days. Not a "no": nothing paid opens, and
/// nothing is offered for sale either (O2-059).
final class MembershipNotChecked implements Exception {
  const MembershipNotChecked();
}

/// Side-effect free read of the paid-access fact (no sign-in screen, no
/// membership page, no snack bar). Three answers: true only for a signed-in
/// account whose membership the server reports active and who is still the
/// same account when the answer arrives; false for "not a member"; and
/// [MembershipNotChecked] when the question failed. With sales closed nothing
/// is gated.
Future<bool> ostinatoHasPaidAccess(
  MotionAccountClient account, {
  required bool salesAvailable,
}) async {
  if (!salesAvailable) return true;
  final userId = account.currentUser?.id;
  if (userId == null) return false;
  try {
    return await account.hasActiveMembership() &&
        account.currentUser?.id == userId;
  } on Object {
    if (account.currentUser?.id != userId) return false;
    throw const MembershipNotChecked();
  }
}
