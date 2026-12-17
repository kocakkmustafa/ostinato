import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_locale.dart';
import '../app_translation_catalog.dart' show canonicalLanguageTag;
import '../design/ostinato_theme.dart';
import '../design/ostinato_tokens.dart';

/// Opens [uri] outside the app; returns whether it opened.
typedef SupportPageLauncher = Future<bool> Function(Uri uri);

/// The real launcher: the system browser, never an in-app view.
Future<bool> launchSupportPage(Uri uri) =>
    launchUrl(uri, mode: LaunchMode.externalApplication);

/// The support page of the store listing: Turkish for Turkish, English for
/// every other language (no other locale paths exist).
Uri supportPageUri(String languageTag) => Uri.parse(
  languageTag == 'tr'
      ? 'https://yulalab.com/tr/support'
      : 'https://yulalab.com/en/support',
);

/// Lets a test (or a host) replace the launcher of every help row below it.
class SupportPageLauncherScope extends InheritedWidget {
  const SupportPageLauncherScope({
    super.key,
    required this.launcher,
    required super.child,
  });

  final SupportPageLauncher launcher;

  static SupportPageLauncher? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<SupportPageLauncherScope>()
      ?.launcher;

  @override
  bool updateShouldNotify(SupportPageLauncherScope oldWidget) =>
      launcher != oldWidget.launcher;
}

/// Settings row "Help and feedback": opens the support page in the external
/// browser; if that fails, a plain line gives the address to type.
class SettingsHelpRow extends StatefulWidget {
  const SettingsHelpRow({super.key, this.launcher});

  /// Overrides the scope and the real launcher.
  final SupportPageLauncher? launcher;

  @override
  State<SettingsHelpRow> createState() => _SettingsHelpRowState();
}

class _SettingsHelpRowState extends State<SettingsHelpRow> {
  bool _failed = false;

  Uri _uri() => supportPageUri(
    canonicalLanguageTag(Localizations.maybeLocaleOf(context)),
  );

  Future<void> _open() async {
    final launcher =
        widget.launcher ??
        SupportPageLauncherScope.maybeOf(context) ??
        launchSupportPage;
    var opened = false;
    try {
      opened = await launcher(_uri());
    } catch (_) {
      // No browser on this device: the failure line below covers it.
    }
    if (!mounted) return;
    setState(() => _failed = !opened);
  }

  @override
  Widget build(BuildContext context) {
    final uri = _uri();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        OutlinedButton.icon(
          key: const Key('settings-help-feedback'),
          onPressed: _open,
          icon: const Icon(Icons.help_outline),
          label: Text(
            localized(context, 'Help and feedback', 'Yardım ve geri bildirim'),
          ),
        ),
        if (_failed) ...<Widget>[
          const SizedBox(height: OstinatoSpace.sm),
          Semantics(
            liveRegion: true,
            child: Text(
              localized(
                context,
                'The support page could not be opened. '
                    'You can reach it at {v0}.',
                'Destek sayfası açılamadı. {v0} adresinden ulaşabilirsin.',
                values: {'v0': '${uri.host}${uri.path}'},
              ),
              key: const Key('settings-help-feedback-failed'),
              style: hankenText(size: OstinatoType.captionPlus, height: 1.5),
            ),
          ),
        ],
        const SizedBox(height: OstinatoSpace.mdPlus),
      ],
    );
  }
}
