// The account start of the measuring and trial apps in `tool/`: no server is
// asked and no real key is needed. Not part of Ostinato.
// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'package:motion_account/motion_account.dart';
import 'package:ostinato/app/account_connection.dart';
import 'package:ostinato/app/motion_account_bootstrap.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show LocalStorage;

/// The production account start with a closed local address: no server is
/// asked, no real key is in this app.
Future<(MotionAccountRuntime, AccountConnection)> closedAccount() async {
  final supportRoot = await getApplicationSupportDirectory();
  return initializeMotionAccount(
    supportDirectory: supportRoot,
    startRuntime:
        ({
          required onDeletedAccount,
          required localAccountIds,
          required membershipCache,
        }) => startMotionRuntime(
          supportRoot: supportRoot,
          onDeletedAccount: onDeletedAccount,
          localAccountIds: localAccountIds,
          membershipCache: membershipCache,
          initialize: _closedServer,
        ),
  );
}

Future<MotionAccountRuntime> _closedServer({
  required String url,
  required String publishableKey,
  required MotionApp app,
  required String emailRedirectTo,
  required Future<void> Function(String userId) onDeletedAccount,
  required Future<Iterable<String>> Function() localAccountIds,
  MotionMembershipCache? membershipCache,
  LocalStorage? sessionStorage,
  MotionLastConfirmationStore? lastConfirmationStore,
}) => MotionAccountRuntime.initialize(
  url: 'http://127.0.0.1:9',
  publishableKey: 'closed-placeholder',
  app: app,
  emailRedirectTo: emailRedirectTo,
  onDeletedAccount: onDeletedAccount,
  localAccountIds: localAccountIds,
  membershipCache: membershipCache,
  sessionStorage: sessionStorage,
  lastConfirmationStore: lastConfirmationStore,
);
