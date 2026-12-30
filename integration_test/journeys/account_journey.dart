import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motion_account/motion_account.dart';
import 'package:ostinato/app/screens/settings_screen.dart';
import 'package:ostinato/app/stage/stage_home_screen.dart';

import '../support/journey.dart';

/// The made-up person of `test/support/account_delete_fixture.dart`.
const _email = 'local-fixture@example.invalid';
const _password = 'made-up-password';

Future<void> _openFromSettings(Journey j, Finder button, String what) async {
  await j.until(find.byType(StageHomeScreen), 'the stage is open');
  await j.openSettings();
  await j.scrollTo(button, find.byType(SettingsScreen));
  await j.tap(button, what);
}

Finder get _accountButton => find.widgetWithText(OutlinedButton, 'Account');

Finder get _fields => find.descendant(
  of: find.byType(MotionAccountPage),
  matching: find.byType(TextField),
);

/// Signs in on the account page; the app then starts again on the stage.
Future<void> signIn(Journey j) async {
  await _openFromSettings(j, _accountButton, 'the account page');
  await j.until(_fields, 'the sign-in form');
  await j.picture('account-1-sign-in');
  await j.tester.enterText(_fields.at(0), _email);
  await j.tester.enterText(_fields.at(1), _password);
  await j.tap(find.widgetWithText(FilledButton, 'Sign in'), 'sign in');
  await j.settle(30);
}

void accountJourneys() {
  journey('account: sign in and see the account', (j) async {
    await j.start(welcomed: true);
    await signIn(j);
    await _openFromSettings(j, _accountButton, 'the account page again');
    await j.until(find.text(_email), 'the account page names the person');
    await j.picture('account-2-signed-in');
  });

  journey('membership: the membership page opens', (j) async {
    await j.start(welcomed: true);
    await _openFromSettings(
      j,
      find.byKey(const Key('settings-membership')),
      'the membership page',
    );
    await j.until(find.text('Restore purchases'), 'the membership page');
    await j.picture('membership-1-page');
  });

  journey('account deletion, against the made-up server', (j) async {
    await j.start(welcomed: true);
    await signIn(j);
    await _openFromSettings(j, _accountButton, 'the account page again');
    final delete = find.text('Delete Yula Lab account');
    await j.scrollTo(delete, find.byType(MotionAccountPage));
    await j.tap(delete, 'delete the account');
    final dialog = find.byType(AlertDialog);
    await j.until(dialog, 'the confirmation asks for the password');
    await j.picture('deletion-1-confirm');
    await j.tester.enterText(
      find.descendant(of: dialog, matching: find.byType(TextField)),
      _password,
    );
    await j.settle(3);
    await j.tap(
      find.descendant(of: dialog, matching: find.byType(FilledButton)),
      'confirm the deletion',
    );
    await j.settle(60);
    expect(j.server.deleteCalls, 1, reason: 'the server is asked to delete');
    await j.until(find.text('Your account is deleted'), 'the receipt');
    await j.picture('deletion-2-receipt');
  });
}
