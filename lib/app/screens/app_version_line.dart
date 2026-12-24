import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_locale.dart';
import '../design/ostinato_theme.dart';
import '../design/ostinato_tokens.dart';

/// Settings: the version of the installed app, read from the package itself
/// (iOS bundle, Android package manager). Where the platform does not answer,
/// no line is shown; the app never guesses its version.
class AppVersionLine extends StatefulWidget {
  const AppVersionLine({super.key});

  static const channel = MethodChannel('com.yulalab.ostinato/app_version');

  @override
  State<AppVersionLine> createState() => _AppVersionLineState();
}

class _AppVersionLineState extends State<AppVersionLine> {
  String? _version;

  @override
  void initState() {
    super.initState();
    _read();
  }

  Future<void> _read() async {
    try {
      final answer = await AppVersionLine.channel
          .invokeMapMethod<String, String>('read');
      final version = answer?['version'];
      final build = answer?['build'];
      if (!mounted || version == null || version.isEmpty) return;
      setState(
        () => _version = build == null || build.isEmpty
            ? version
            : '$version ($build)',
      );
    } on Object {
      // No channel here (test, desktop, web) or no answer: no line.
    }
  }

  @override
  Widget build(BuildContext context) => switch (_version) {
    null => const SizedBox.shrink(),
    final version => Padding(
      padding: const EdgeInsets.only(top: OstinatoSpace.md),
      child: Text(
        localized(
          context,
          'Version {v0}',
          'Sürüm {v0}',
          values: {'v0': version},
        ),
        key: const Key('settings-app-version'),
        style: hankenText(size: OstinatoType.captionPlus, height: 1.5),
      ),
    ),
  };
}
