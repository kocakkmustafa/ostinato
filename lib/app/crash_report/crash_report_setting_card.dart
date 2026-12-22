import 'dart:async';

import 'package:flutter/material.dart';

import '../app_theme.dart';
import '../design/ostinato_theme.dart';
import '../design/ostinato_tokens.dart';
import '../practice/own_recording/own_recording_copy.dart';
import '../ui_copy.dart';
import 'crash_report_copy.dart';
import 'stored_crash_report_consent.dart';

/// Hands the choice of the signed-in account to the settings row.
class CrashReportScope extends InheritedWidget {
  const CrashReportScope({
    super.key,
    required this.choice,
    required super.child,
  });
  final CrashReportChoice choice;

  static CrashReportChoice? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<CrashReportScope>()?.choice;

  @override
  bool updateShouldNotify(CrashReportScope oldWidget) =>
      !identical(choice, oldWidget.choice);
}

/// OST-007 settings row: a switch with a title and a body. Hidden while the
/// reads are pending, on a restricted device, and for anybody who may not say
/// yes, unless it is on: whoever has said yes can take it back, also offline.
/// The switch always shows the stored state: a failed write returns it to what
/// is stored.
class CrashReportSettingCard extends StatefulWidget {
  const CrashReportSettingCard({
    super.key,
    required this.choice,
    required this.isRestricted,
  });
  final CrashReportChoice choice;
  final Future<bool> Function() isRestricted;

  @override
  State<CrashReportSettingCard> createState() => _CrashReportSettingCardState();
}

class _CrashReportSettingCardState extends State<CrashReportSettingCard> {
  bool _on = false;
  bool _visible = false;
  bool _saveFailed = false;
  int _taps = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    bool restricted;
    try {
      restricted = await widget.isRestricted();
    } on Object {
      restricted = true;
    }
    if (restricted) return;
    final on = await widget.choice.granted();
    final visible = on || await widget.choice.mayGrant();
    if (!mounted) return;
    setState(() {
      _on = on;
      _visible = visible;
    });
  }

  Future<void> _set(bool on) async {
    final tap = ++_taps;
    setState(() {
      _on = on;
      _saveFailed = false;
    });
    try {
      await widget.choice.write(on);
    } on Object {
      final stored = await widget.choice.granted();
      // A later tap has its own result.
      if (mounted && tap == _taps) {
        setState(() {
          _on = stored;
          _saveFailed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_visible) return const SizedBox.shrink();
    final palette = OstinatoPalette.of(context);
    return Container(
      key: const Key('settings-crash-report'),
      padding: const EdgeInsets.all(OstinatoSpace.lg),
      decoration: BoxDecoration(
        color: palette.controlSurface,
        borderRadius: BorderRadius.circular(OstinatoRadius.xl),
        border: Border.all(color: palette.glassBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          MergeSemantics(
            child: Row(
              children: [
                Expanded(
                  child: kicker(uiText(context, CrashReportCopy.settingTitle)),
                ),
                Switch(
                  key: const Key('settings-crash-report-switch'),
                  value: _on,
                  onChanged: _set,
                ),
              ],
            ),
          ),
          const SizedBox(height: OstinatoSpace.sm),
          Text(
            uiText(context, CrashReportCopy.settingBody),
            style: hankenText(
              size: OstinatoType.small,
              height: 1.55,
              color: palette.textBody,
            ),
          ),
          const SizedBox(height: OstinatoSpace.sm),
          Text(
            uiText(context, CrashReportCopy.settingWho),
            style: hankenText(
              size: OstinatoType.small,
              height: 1.55,
              color: palette.textBody,
            ),
          ),
          if (_saveFailed) ...[
            const SizedBox(height: OstinatoSpace.sm),
            Text(
              uiText(context, OwnRecordingCopy.settingSaveFailed),
              style: hankenText(
                size: OstinatoType.caption,
                color: palette.warnInk,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
