import 'package:flutter/material.dart';

import '../app_locale.dart';
import '../design/ostinato_tokens.dart';
import '../ui_copy.dart';
import 'account_removal.dart';
import 'account_removal_copy.dart';

/// Null: the person stays signed in.
Future<SignOutChoice?> askSignOutChoice(
  BuildContext context, {
  required bool syncOffered,
}) async {
  if (!context.mounted) return null;
  return showDialog<SignOutChoice>(
    context: context,
    builder: (dialog) => AlertDialog(
      scrollable: true,
      title: Text(uiText(dialog, AccountRemovalCopy.askTitle)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: OstinatoSpace.md,
        children: [
          Text(
            uiText(
              dialog,
              syncOffered
                  ? AccountRemovalCopy.askHistorySync
                  : AccountRemovalCopy.askHistory,
            ),
          ),
          Text(uiText(dialog, AccountRemovalCopy.askKeep)),
          FilledButton.tonal(
            key: const Key('sign-out-keep'),
            onPressed: () => Navigator.pop(dialog, SignOutChoice.keepData),
            child: Text(
              uiText(dialog, AccountRemovalCopy.keepData),
              textAlign: TextAlign.center,
            ),
          ),
          OutlinedButton(
            key: const Key('sign-out-remove'),
            onPressed: () => Navigator.pop(dialog, SignOutChoice.removeData),
            child: Text(
              uiText(dialog, AccountRemovalCopy.removeData),
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          key: const Key('sign-out-cancel'),
          onPressed: () => Navigator.pop(dialog),
          child: Text(localized(dialog, 'Cancel', 'Vazgeç')),
        ),
      ],
    ),
  );
}

/// OST-093: the server wants a recent sign-in before it changes a password.
/// The form for a new password has no way out, so this offers one.
Future<void> showRecentSignInNeeded(
  BuildContext context, {
  required Future<void> Function() signOut,
}) async {
  if (!context.mounted) return;
  final leave = await showDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      scrollable: true,
      title: Text(uiText(dialog, AccountRemovalCopy.recentTitle)),
      content: Text(uiText(dialog, AccountRemovalCopy.recentBody)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog),
          child: Text(localized(dialog, 'Close', 'Kapat')),
        ),
        FilledButton(
          key: const Key('recent-sign-in-sign-out'),
          onPressed: () => Navigator.pop(dialog, true),
          child: Text(uiText(dialog, AccountRemovalCopy.recentSignOut)),
        ),
      ],
    ),
  );
  if (leave == true) await signOut();
}
