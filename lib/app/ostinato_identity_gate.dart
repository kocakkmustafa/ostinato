import 'package:flutter/material.dart';
import 'package:motion_account/motion_account.dart';

import 'account_removal/removal_receipt.dart';
import 'account_removal/removal_receipt_view.dart';
import 'app_theme.dart';
import 'app_theme_preferences.dart';
import 'auth_callback_failure_notice.dart';

/// App presentation only; identity proof and child admission stay in Core.
final class OstinatoIdentityGate extends StatelessWidget {
  const OstinatoIdentityGate({
    super.key,
    required this.runtime,
    required this.child,
    this.removalReceipts,
  });

  final MotionAccountRuntime runtime;
  final Widget child;

  /// Shown above the gate: the account of a receipt is gone by then.
  final RemovalReceipts? removalReceipts;

  @override
  Widget build(BuildContext context) {
    // OST-105/OST-101: the gate owns its MaterialApp, so the OS high-contrast
    // and bold-text flags must be folded into the themes it is handed.
    final media = MediaQuery.of(context);
    // OST-094: outside the gate, so the notice also shows on its loading and
    // recovery surfaces.
    final gate = AuthCallbackFailureNotice(
      failure: runtime.callbackFailure,
      onDismiss: runtime.clearCallbackFailure,
      child: MotionIdentityGate(
        runtime: runtime,
        theme: OstinatoThemes.accessible(OstinatoThemes.light, media),
        darkTheme: OstinatoThemes.accessible(OstinatoThemes.dark, media),
        themeMode: AppThemeScope.modeOf(context),
        locale: Localizations.maybeLocaleOf(context),
        child: child,
      ),
    );
    final receipts = removalReceipts;
    return receipts == null
        ? gate
        : RemovalReceiptHost(receipts: receipts, child: gate);
  }
}
