import 'dart:async';

import 'package:flutter/material.dart';

import '../app_theme.dart';
import '../design/large_text.dart';
import '../design/ostinato_theme.dart';
import '../design/ostinato_tokens.dart';
import '../design/text_row.dart';
import '../sync/progress_sync.dart';
import '../sync/progress_sync_copy.dart';
import '../ui_copy.dart';
import 'settings_copy.dart';

/// O2-089: lesson progress between two phones: the switch, what is happening,
/// and every question that only the learner can answer.
class ProgressSyncCard extends StatefulWidget {
  const ProgressSyncCard({
    super.key,
    required this.sync,
    required this.accountPage,
  });

  final ProgressSync sync;
  final WidgetBuilder accountPage;

  @override
  State<ProgressSyncCard> createState() => _ProgressSyncCardState();
}

class _ProgressSyncCardState extends State<ProgressSyncCard> {
  /// An answer is being saved: a second one could contradict it.
  bool _busy = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    // What was saved since the last pass is not in the status yet.
    unawaited(widget.sync.sync());
  }

  Future<void> _do(Future<void> Function() answer) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _failed = false;
    });
    var failed = false;
    try {
      await answer();
    } on Object {
      failed = true;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      // Turning it off can have failed meanwhile.
      _failed = _failed || failed;
    });
  }

  /// Also while another answer is on its way: turning it on can take a whole
  /// first upload, and the learner may think again meanwhile.
  Future<void> _turnOff() async {
    if (!_busy) return _do(() => widget.sync.setOn(false));
    setState(() => _failed = false);
    try {
      await widget.sync.setOn(false);
    } on Object {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _confirm(
    UiCopy title,
    UiCopy body,
    Future<void> Function() answer,
  ) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        scrollable: true,
        title: Text(uiText(dialog, title)),
        content: Text(uiText(dialog, body)),
        actions: [
          TextButton(
            key: const Key('progress-sync-cancel'),
            autofocus: true,
            onPressed: () => Navigator.of(dialog).pop(false),
            child: Text(uiText(dialog, SettingsCopy.progressResetCancel)),
          ),
          TextButton(
            key: const Key('progress-sync-confirm'),
            onPressed: () => Navigator.of(dialog).pop(true),
            child: Text(uiText(dialog, title)),
          ),
        ],
      ),
    );
    if (yes == true && mounted) await _do(answer);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.sync,
    builder: (context, _) => _card(context, widget.sync, widget.sync.status),
  );

  Widget _card(
    BuildContext context,
    ProgressSync sync,
    ProgressSyncStatus status,
  ) {
    final palette = OstinatoPalette.of(context);
    final phase = status.phase;
    Widget text(
      UiCopy copy, {
      Map<String, Object?> values = const {},
      bool live = false,
      bool warn = false,
    }) => Padding(
      padding: const EdgeInsets.only(top: OstinatoSpace.sm),
      child: Semantics(
        liveRegion: live,
        child: Text(
          uiText(context, copy, values: values),
          style: hankenText(
            size: OstinatoType.smallPlus,
            height: 1.55,
            color: warn ? palette.warnInk : palette.textBody,
          ),
        ),
      ),
    );
    Widget button(String key, UiCopy label, VoidCallback onPressed) => Padding(
      padding: const EdgeInsets.only(top: OstinatoSpace.sm),
      child: OutlinedButton(
        key: Key('progress-sync-$key'),
        onPressed: _busy ? null : onPressed,
        child: Text(uiText(context, label)),
      ),
    );
    Map<String, Object?> number(int n) => {'v0': n};
    final readable =
        phase != ProgressSyncPhase.loading &&
        phase != ProgressSyncPhase.updateApp;
    return Container(
      key: const Key('settings-progress-sync'),
      width: double.infinity,
      padding: textRoom(context, const EdgeInsets.all(OstinatoSpace.lgPlus)),
      decoration: BoxDecoration(
        color: palette.controlSurface,
        borderRadius: BorderRadius.circular(OstinatoRadius.xlMinus),
        border: Border.all(color: palette.glassBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MergeSemantics(
            child: TextRow(
              children: [
                Expanded(
                  child: kicker(uiText(context, ProgressSyncCopy.title)),
                ),
                Switch(
                  key: const Key('progress-sync-switch'),
                  value: status.on,
                  onChanged: readable && (status.on || !_busy)
                      ? (on) => unawaited(
                          on ? _do(() => sync.setOn(true)) : _turnOff(),
                        )
                      : null,
                ),
              ],
            ),
          ),
          text(ProgressSyncCopy.body),
          if (_statusLine(status) case final line?)
            text(
              line,
              live: true,
              warn:
                  phase == ProgressSyncPhase.phoneFailed ||
                  phase == ProgressSyncPhase.updateApp ||
                  phase == ProgressSyncPhase.signInAgain,
            ),
          if (_failed)
            text(ProgressSyncCopy.answerFailed, live: true, warn: true),
          if (status.deletionPending) text(ProgressSyncCopy.deletionPending),
          if (status.on) ...[
            if (status.pending > 0)
              text(ProgressSyncCopy.pending, values: number(status.pending)),
            if (status.lastSuccessAt case final at?)
              text(
                ProgressSyncCopy.lastSuccess,
                values: {'v0': _time(context, at)},
              )
            // Not known when the files could not be read.
            else if (phase != ProgressSyncPhase.updateApp &&
                phase != ProgressSyncPhase.phoneFailed)
              text(ProgressSyncCopy.never),
            if (phase == ProgressSyncPhase.ageRequired ||
                phase == ProgressSyncPhase.signInAgain)
              button(
                'account',
                ProgressSyncCopy.openAccount,
                () => unawaited(
                  Navigator.of(context)
                      .push<void>(
                        MaterialPageRoute<void>(builder: widget.accountPage),
                      )
                      .then((_) => mounted ? sync.sync(asked: true) : null),
                ),
              ),
            if (phase != ProgressSyncPhase.syncing &&
                phase != ProgressSyncPhase.question &&
                phase != ProgressSyncPhase.updateApp)
              button(
                'now',
                ProgressSyncCopy.syncNow,
                () => unawaited(_do(() => sync.sync(asked: true))),
              ),
            if (status.joined > 0)
              text(ProgressSyncCopy.joined, values: number(status.joined)),
            if (status.deletedElsewhere > 0)
              text(
                ProgressSyncCopy.deletedElsewhere,
                values: number(status.deletedElsewhere),
              ),
            if (status.joined > 0 || status.deletedElsewhere > 0)
              button(
                'dismiss',
                ProgressSyncCopy.dismiss,
                () => unawaited(_do(sync.dismissNotes)),
              ),
            if (status.accountFull)
              text(ProgressSyncCopy.accountFull, warn: true),
            if (status.refused > 0 && !status.accountFull)
              text(
                ProgressSyncCopy.refused,
                values: number(status.refused),
                warn: true,
              ),
            if (status.newerRecords > 0)
              text(
                ProgressSyncCopy.newerRecords,
                values: number(status.newerRecords),
                warn: true,
              ),
            if (status.resetQuestion) ...[
              text(ProgressSyncCopy.resetQuestion),
              button(
                'reset-keep',
                ProgressSyncCopy.resetKeep,
                () => unawaited(_do(() => sync.answerReset(inAccount: false))),
              ),
              button(
                'reset-everywhere',
                ProgressSyncCopy.resetEverywhere,
                () => unawaited(
                  _confirm(
                    ProgressSyncCopy.resetEverywhere,
                    ProgressSyncCopy.resetAnswerBody,
                    () => sync.answerReset(inAccount: true),
                  ),
                ),
              ),
            ],
            if (status.older > 0) ...[
              text(ProgressSyncCopy.older, values: number(status.older)),
              button(
                'older-keep',
                ProgressSyncCopy.olderKeep,
                () => unawaited(
                  _do(
                    () => sync.answerOlder(
                      keep: true,
                      lessons: status.olderLessons,
                    ),
                  ),
                ),
              ),
              button(
                'older-drop',
                ProgressSyncCopy.olderDrop,
                () => unawaited(
                  _confirm(
                    ProgressSyncCopy.olderDrop,
                    ProgressSyncCopy.olderDropConfirm,
                    () => sync.answerOlder(
                      keep: false,
                      lessons: status.olderLessons,
                    ),
                  ),
                ),
              ),
            ],
            if (status.guestOffer) ...[
              text(ProgressSyncCopy.guestOffer),
              button(
                'guest-add',
                ProgressSyncCopy.guestAdd,
                () => unawaited(
                  _confirm(
                    ProgressSyncCopy.guestAdd,
                    ProgressSyncCopy.guestConfirm,
                    () => sync.answerGuest(add: true),
                  ),
                ),
              ),
              button(
                'guest-leave',
                ProgressSyncCopy.guestLeave,
                () => unawaited(_do(() => sync.answerGuest(add: false))),
              ),
            ],
          ],
        ],
      ),
    );
  }

  static UiCopy? _statusLine(
    ProgressSyncStatus status,
  ) => switch (status.phase) {
    ProgressSyncPhase.loading => null,
    ProgressSyncPhase.off => ProgressSyncCopy.off,
    ProgressSyncPhase.syncing => ProgressSyncCopy.syncing,
    // Not the same while a lesson waits for an answer or was not taken; the
    // lines below then say what is missing.
    ProgressSyncPhase.upToDate =>
      status.pending + status.older + status.refused + status.newerRecords == 0
          ? ProgressSyncCopy.upToDate
          : null,
    ProgressSyncPhase.waiting => ProgressSyncCopy.waiting,
    ProgressSyncPhase.question => ProgressSyncCopy.question,
    ProgressSyncPhase.signInAgain => ProgressSyncCopy.signInAgain,
    ProgressSyncPhase.ageRequired => ProgressSyncCopy.ageRequired,
    ProgressSyncPhase.closed => ProgressSyncCopy.closed,
    ProgressSyncPhase.updateApp => ProgressSyncCopy.updateApp,
    ProgressSyncPhase.phoneFailed => ProgressSyncCopy.phoneFailed,
  };

  static String _time(BuildContext context, DateTime at) {
    final local = at.toLocal();
    final format = MaterialLocalizations.of(context);
    return '${format.formatMediumDate(local)} '
        '${format.formatTimeOfDay(TimeOfDay.fromDateTime(local), alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context))}';
  }
}
