import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:motion_account/motion_account.dart';
import 'package:ostinato/app/account_connection.dart';
import 'package:ostinato/app/motion_account_bootstrap.dart';
import 'package:ostinato/main.dart' as production;
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show LocalStorage;

import 'idle_audio_owner.dart';

/// Lets the suites of `integration_test/` run without a device (O2-100).
///
/// Faked, and nothing else: the app storage folder (a new empty folder per
/// test, so a fresh install), an empty key-value store, a sign-in link stream
/// with no link, a store that never answers, and an idle native audio owner.
/// The start-up code, the screens and the asset bundle are the production
/// ones. Every other platform channel stays missing, and
/// `test/flutter_test_config.dart` turns a network attempt into an error.
///
/// [requests] is what the start may ask the closed server, by method.
void useFreshInstall({Matcher requests = isEmpty}) {
  const paths = MethodChannel('plugins.flutter.io/path_provider');
  const values = MethodChannel('plugins.flutter.io/shared_preferences');
  const links = MethodChannel('com.llfbandit.app_links/events');
  const store =
      'dev.flutter.pigeon.in_app_purchase_android.InAppPurchaseApi'
      '.startConnection';
  late Directory folder;

  setUp(() {
    _requests.clear();
    folder = Directory.systemTemp.createTempSync('ostinato_host_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      ..setMockMethodCallHandler(paths, (_) async => folder.path)
      ..setMockMethodCallHandler(
        values,
        (call) async => call.method == 'getAll' ? <String, Object>{} : true,
      )
      ..setMockMethodCallHandler(links, (_) async => null)
      ..setMockMethodCallHandler(
        IdleAudioOwner.channel,
        IdleAudioOwner().answer,
      )
      ..setMockMessageHandler(store, (_) => Completer<ByteData?>().future);
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      ..setMockMethodCallHandler(paths, null)
      ..setMockMethodCallHandler(values, null)
      ..setMockMethodCallHandler(links, null)
      ..setMockMethodCallHandler(IdleAudioOwner.channel, null)
      ..setMockMessageHandler(store, null);
    try {
      folder.deleteSync(recursive: true);
    } on FileSystemException {
      // A last write of the app can still be open; the system clears the rest.
    }
    expect(_requests, requests, reason: 'a guest start needs no server');
  });
}

/// The production start with a closed local address in place of the account
/// configuration, which a test build does not have. Only the two empty build
/// values are replaced. No server is there and a guest start asks none: a
/// request ends the test red (see [useFreshInstall]).
Future<void> bootOnHost() => runWithClient(
  () => production.startOstinato(startAccount: _hostAccount),
  () => MockClient((request) async {
    _requests.add(request.method);
    throw ClientException('No server in the device-free run');
  }),
);

final _requests = <String>[];

Future<(MotionAccountRuntime, AccountConnection)> _hostAccount() async {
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
          initialize: _withClosedServer,
        ),
  );
}

Future<MotionAccountRuntime> _withClosedServer({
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
  publishableKey: 'host-placeholder',
  app: app,
  emailRedirectTo: emailRedirectTo,
  onDeletedAccount: onDeletedAccount,
  localAccountIds: localAccountIds,
  membershipCache: membershipCache,
  sessionStorage: sessionStorage,
  lastConfirmationStore: lastConfirmationStore,
);
