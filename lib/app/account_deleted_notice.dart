import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:motion_account/motion_account.dart';

import 'app_locale.dart';
import 'auth_callback_failure_notice.dart';

/// The server confirmed that the learner's own request deleted the account.
enum AccountDeleted {
  /// The files on this device are erased too.
  done,

  /// Core tries the files on this device again at a later start.
  localFilesPending,
}

/// O2-096: says that the account is deleted. The account page that asked is
/// gone by then (the app starts again signed out), so the sentence sits above
/// the app until it is closed. Nothing shows while no deletion was confirmed.
final class AccountDeletedNotice extends StatelessWidget {
  const AccountDeletedNotice({
    super.key,
    required this.deleted,
    required this.child,
  });

  final ValueNotifier<AccountDeleted?> deleted;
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
        child: ValueListenableBuilder<AccountDeleted?>(
          valueListenable: deleted,
          builder: (context, value, _) => value == null
              ? const SizedBox.shrink()
              : TopNotice(
                  error: value != AccountDeleted.done,
                  onDismiss: () => deleted.value = null,
                  message: (context) => switch (value) {
                    AccountDeleted.done => localized(
                      context,
                      'Your Yula Lab account is deleted.',
                      'Yula Lab hesabın silindi.',
                    ),
                    AccountDeleted.localFilesPending =>
                      MotionAccountLocalizations.of(
                        context,
                      ).text(MotionAccountString.cleanupPending),
                  },
                ),
        ),
      ),
    ],
  );
}
