import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:motion_account/motion_account.dart';

import 'app_locale.dart';
import 'app_theme.dart';
import 'app_theme_preferences.dart';
import 'design/ostinato_tokens.dart';

/// OST-094: a closable notice when an e-mail sign-in, recovery or confirmation
/// link comes back failed. Only the failure CLASS is accepted, so raw server
/// text can never reach the screen. It sits above the gate's own MaterialApp
/// and therefore sets up its own locale, direction and theme.
final class AuthCallbackFailureNotice extends StatelessWidget {
  const AuthCallbackFailureNotice({
    super.key,
    required this.failure,
    required this.onDismiss,
    required this.child,
  });

  final ValueListenable<MotionAuthCallbackFailure?> failure;
  final VoidCallback onDismiss;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    textDirection: TextDirection.ltr,
    fit: StackFit.expand,
    children: [
      child,
      PositionedDirectional(
        top: 0,
        start: 0,
        end: 0,
        child: ValueListenableBuilder<MotionAuthCallbackFailure?>(
          valueListenable: failure,
          builder: (context, value, _) => value == null
              ? const SizedBox.shrink()
              : TopNotice(
                  message: (context) => _message(context, value),
                  onDismiss: onDismiss,
                ),
        ),
      ),
    ],
  );

  static String _message(
    BuildContext context,
    MotionAuthCallbackFailure value,
  ) => switch (value) {
    MotionAuthCallbackFailure.expired => localized(
      context,
      'This sign-in link has expired. Ask for a new one on the account page.',
      'Bu giriş bağlantısının süresi doldu. Hesap sayfasından yenisini iste.',
    ),
    MotionAuthCallbackFailure.invalid => localized(
      context,
      "This sign-in link can't be used. It may already have been used or opened on another device. Ask for a new one.",
      'Bu giriş bağlantısı kullanılamıyor. Daha önce kullanılmış ya da başka bir cihazda açılmış olabilir. Yenisini iste.',
    ),
    MotionAuthCallbackFailure.accessDenied => localized(
      context,
      'Sign-in was cancelled or access was denied. Please try again.',
      'Giriş iptal edildi ya da erişim reddedildi. Lütfen tekrar dene.',
    ),
    MotionAuthCallbackFailure.unknown => localized(
      context,
      "We couldn't finish signing in from this link. Please try again.",
      'Bu bağlantıyla giriş tamamlanamadı. Lütfen tekrar dene.',
    ),
  };
}

/// A closable card at the top of the screen, read aloud when it appears. Used
/// above the gate's own MaterialApp, so it brings locale and theme with it.
final class TopNotice extends StatelessWidget {
  const TopNotice({
    super.key,
    required this.message,
    required this.onDismiss,
    this.error = true,
  });

  final String Function(BuildContext context) message;
  final VoidCallback onDismiss;

  /// Error colours; false for a plain confirmation.
  final bool error;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final brightness = switch (AppThemeScope.modeOf(context)) {
      ThemeMode.light => Brightness.light,
      ThemeMode.dark => Brightness.dark,
      ThemeMode.system => media.platformBrightness,
    };
    final themed = Theme(
      data: OstinatoThemes.accessible(
        brightness == Brightness.dark
            ? OstinatoThemes.dark
            : OstinatoThemes.light,
        media,
      ),
      child: _Card(message: message, onDismiss: onDismiss, error: error),
    );
    if (Localizations.maybeLocaleOf(context) != null) return themed;
    // No app-level localizations above (before the locale is published).
    return Localizations(
      locale: resolveAppLocales(
        ui.PlatformDispatcher.instance.locales,
        appSupportedLocales,
      ),
      delegates: appLocalizationsDelegates,
      child: themed,
    );
  }
}

final class _Card extends StatelessWidget {
  const _Card({
    required this.message,
    required this.onDismiss,
    required this.error,
  });

  final String Function(BuildContext context) message;
  final VoidCallback onDismiss;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ink = error ? scheme.onErrorContainer : scheme.onSecondaryContainer;
    // At large text sizes the label no longer fits beside the message on a
    // narrow screen; the button drops below it instead of overflowing.
    final stacked = MediaQuery.textScalerOf(context).scale(1) > 1.5;
    final messageBox = Padding(
      padding: const EdgeInsets.symmetric(vertical: OstinatoSpace.md),
      child: Text(
        message(context),
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: ink),
      ),
    );
    final closeButton = TextButton(
      onPressed: onDismiss,
      style: TextButton.styleFrom(
        foregroundColor: ink,
        minimumSize: const Size(48, 48),
      ),
      child: Text(localized(context, 'Close', 'Kapat')),
    );
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.all(OstinatoSpace.sm),
        child: Semantics(
          liveRegion: true,
          container: true,
          child: Material(
            color: error ? scheme.errorContainer : scheme.secondaryContainer,
            elevation: 4,
            borderRadius: BorderRadius.circular(OstinatoRadius.md),
            child: Padding(
              padding: const EdgeInsetsDirectional.only(
                start: OstinatoSpace.lg,
                end: OstinatoSpace.xs,
              ),
              child: stacked
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        messageBox,
                        Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: closeButton,
                        ),
                      ],
                    )
                  : Row(
                      children: [
                        Expanded(child: messageBox),
                        closeButton,
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
