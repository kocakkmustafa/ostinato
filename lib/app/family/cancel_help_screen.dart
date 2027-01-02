import 'package:flutter/material.dart';
import 'package:motion_account/motion_account.dart';

import '../design/ostinato_tokens.dart';
import '../membership_copy.dart';
import '../ostinato_membership_page.dart';
import '../screens/settings_help_row.dart';
import '../ui_copy.dart';
import 'family_plan_copy.dart';

/// How to cancel a subscription and ask for a refund in this phone's store.
/// Information only; the store decides.
class CancelHelpScreen extends StatelessWidget {
  const CancelHelpScreen({super.key, this.open});

  /// Replaced only by tests; otherwise the system browser or store app.
  final SupportPageLauncher? open;

  Future<void> _open(
    BuildContext context,
    Uri uri,
    MotionAccountString failure,
  ) async {
    final text = MotionAccountLocalizations.of(context).text(failure);
    final messenger = ScaffoldMessenger.maybeOf(context);
    var opened = false;
    try {
      opened = await (open ?? launchSupportPage)(uri);
    } on Object {
      // No store or browser on this device: the notice below covers it.
    }
    if (!opened) messenger?.showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final platform = Theme.of(context).platform;
    final play = platform == TargetPlatform.android;
    final titles = Theme.of(context).textTheme.titleLarge;
    Widget line(UiCopy copy) => Padding(
      padding: const EdgeInsets.only(bottom: OstinatoSpace.sm),
      child: Text(uiText(context, copy)),
    );
    Widget heading(UiCopy copy) => Padding(
      padding: const EdgeInsets.only(
        top: OstinatoSpace.md,
        bottom: OstinatoSpace.sm,
      ),
      child: Semantics(
        header: true,
        child: Text(uiText(context, copy), style: titles),
      ),
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(uiText(context, FamilyPlanCopy.helpLink), maxLines: 3),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(OstinatoSpace.xlMinus),
          children: [
            line(CancelHelpCopy.both),
            heading(CancelHelpCopy.cancelTitle),
            if (play) ...[
              line(CancelHelpCopy.playOpen),
              line(CancelHelpCopy.playMissing),
              line(CancelHelpCopy.playRemove),
            ] else ...[
              line(CancelHelpCopy.appleOpen),
              line(CancelHelpCopy.appleChoose),
              line(CancelHelpCopy.appleCancelled),
              line(CancelHelpCopy.appleTrial),
              line(CancelHelpCopy.appleMissing),
            ],
            OutlinedButton(
              key: const Key('cancel-help-manage'),
              onPressed: () => _open(
                context,
                storeSubscriptionsUri(platform),
                MotionAccountString.storeSubscriptionOpenFailed,
              ),
              child: Text(
                MotionAccountLocalizations.of(
                  context,
                ).text(MotionAccountString.manageInStore),
              ),
            ),
            heading(CancelHelpCopy.refundTitle),
            if (play) ...[
              line(CancelHelpCopy.playFirst),
              line(CancelHelpCopy.playWindow),
              line(CancelHelpCopy.playAnswer),
              line(CancelHelpCopy.playLater),
              const SettingsHelpRow(),
            ] else ...[
              line(CancelHelpCopy.appleSignIn),
              line(CancelHelpCopy.appleRequest),
              line(CancelHelpCopy.appleAnswer),
              line(CancelHelpCopy.applePending),
            ],
            OutlinedButton(
              key: const Key('cancel-help-refund'),
              onPressed: () => _open(
                context,
                storeRefundUri(platform),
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
