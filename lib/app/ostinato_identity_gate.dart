import 'package:flutter/material.dart';
import 'package:motion_account/motion_account.dart';

import 'app_theme.dart';
import 'app_theme_preferences.dart';

/// App presentation only; identity proof and child admission stay in Core.
final class OstinatoIdentityGate extends StatelessWidget {
  const OstinatoIdentityGate({
    super.key,
    required this.runtime,
    required this.child,
  });

  final MotionAccountRuntime runtime;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // OST-105/OST-101: the gate owns its MaterialApp, so the OS high-contrast
    // and bold-text flags must be folded into the themes it is handed.
    final media = MediaQuery.of(context);
    return MotionIdentityGate(
      runtime: runtime,
      theme: OstinatoThemes.accessible(OstinatoThemes.light, media),
      darkTheme: OstinatoThemes.accessible(OstinatoThemes.dark, media),
      themeMode: AppThemeScope.modeOf(context),
      locale: Localizations.maybeLocaleOf(context),
      child: child,
    );
  }
}
