import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../account_connection.dart';
import '../app_theme.dart';
import '../design/large_text.dart';
import '../design/ostinato_theme.dart';
import '../design/ostinato_tokens.dart';
import '../opening_copy.dart';
import '../practice/loop/practice_progress_store.dart';
import '../progress_export.dart';
import '../sync/progress_sync.dart';
import '../sync/progress_sync_copy.dart';
import '../test_flow/test_flow_copy.dart';
import '../ui_copy.dart';
import 'settings_copy.dart';

/// O2-087: copies the learner's lesson progress as text ([ProgressExport]) to
/// the clipboard, only when they press the button. The app writes no file and
/// sends nothing.
class ProgressExportCard extends StatelessWidget {
  const ProgressExportCard({super.key, this.collect, this.storesFor});

  /// Tests replace it; the app reads this device's stores.
  final Future<ProgressExport> Function(String? accountUserId)? collect;

  /// Tests replace it with stores on a temporary directory.
  final ProgressExportStores Function(String? accountUserId)? storesFor;

  Future<void> _copy(BuildContext context) async {
    final accountUserId = AccountScope.maybeOf(context)?.currentUserId;
    final stores = (storesFor ?? ProgressExportStores.new)(accountUserId);
    final sync = AccountScope.maybeOf(context)?.connection?.progressSync;
    List<UiCopy> lines;
    try {
      // The copy is of the account's progress: take in the other phones' first.
      var fresh = true;
      if (accountUserId != null &&
          sync != null &&
          await sync.isOnFor(accountUserId)) {
        await sync.sync();
        fresh = sync.status.phase == ProgressSyncPhase.upToDate;
      }
      final export = await (collect?.call(accountUserId) ?? stores.read());
      if (export.isEmpty) {
        lines = [SettingsCopy.progressCopyNothing];
      } else {
        final text = export.encode();
        // The copy must read back as the same progress before it is offered.
        if (ProgressExport.decode(text).encode() != text) {
          throw const FormatException('Export does not read back');
        }
        await Clipboard.setData(ClipboardData(text: text));
        lines = [
          SettingsCopy.progressCopyDone,
          if (!fresh) ProgressSyncCopy.copyNotFresh,
        ];
      }
    } on NewerSchemaFile {
      // Not "try again": retrying cannot help, only updating the app does.
      lines = [...SettingsCopy.newerVersionLines];
    } on Object {
      lines = [SettingsCopy.progressCopyFailed];
    }
    // The one-shot events below are only taken when they can be shown.
    if (!context.mounted) return;
    if (AccountScope.maybeOf(context)?.currentUserId == accountUserId) {
      // A damaged file was set aside while reading: say what is missing. Both
      // course files are asked, so that neither is told a second time.
      final practice = stores.practice.takeSetAside();
      final checks = stores.checks.takeSetAside();
      lines = [
        ...lines,
        if (practice || checks) SettingsCopy.progressQuarantined,
        if (stores.testParts.takeSetAside()) TestFlowCopy.partsQuarantined,
      ];
    }
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        duration: Duration(seconds: lines.length > 1 ? 10 : 4),
        content: uiLines(context, lines),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = OstinatoPalette.of(context);
    return Container(
      padding: textRoom(context, const EdgeInsets.all(OstinatoSpace.lgPlus)),
      decoration: BoxDecoration(
        color: palette.controlSurface,
        borderRadius: BorderRadius.circular(OstinatoRadius.xlMinus),
        border: Border.all(color: palette.glassBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            uiText(context, SettingsCopy.progressCopyTitle),
            style: hankenText(
              size: OstinatoType.bodyPlus,
              weight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: OstinatoSpace.xsPlus),
          Text(
            [
              SettingsCopy.progressCopyBody,
              ?OpeningCopy.copyPianoToo(),
            ].map((line) => uiText(context, line)).join('\n\n'),
            style: hankenText(
              size: OstinatoType.smallPlus,
              height: 1.55,
              color: palette.textBody,
            ),
          ),
          const SizedBox(height: OstinatoSpace.smPlus),
          OutlinedButton(
            key: const Key('settings-progress-copy'),
            onPressed: () => _copy(context),
            child: Text(uiText(context, SettingsCopy.progressCopyButton)),
          ),
        ],
      ),
    );
  }
}
