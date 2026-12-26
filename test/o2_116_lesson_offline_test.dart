// A running lesson without a network (O2-116). The production start of the app
// (`startOstinato`), its own session store and Core's real runtime run here;
// only the secure store, the server and the native audio owner are replaced.
// Nothing reaches a network.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:motion_account/motion_account.dart';
import 'package:ostinato/app/account_connection.dart';
import 'package:ostinato/app/account_ownership_epoch.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/design/app_scope.dart';
import 'package:ostinato/app/motion_account_bootstrap.dart';
import 'package:ostinato/app/session/ostinato_session_storage.dart';
import 'package:ostinato/app/session/session_install_guard.dart';
import 'package:ostinato/app/session/session_secure_store.dart';
import 'package:ostinato/main.dart' as production;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'integration_host/support/host_platform.dart';
import 'integration_host/support/idle_audio_owner.dart';

const _url = 'http://127.0.0.1:9';
const _alice = '00000000-0000-4000-8000-000000000001';

const _user = {
  'id': _alice,
  'aud': 'authenticated',
  'created_at': '2026-09-24T00:00:00Z',
  'app_metadata': <String, Object>{},
};

Map<String, Object> _session(int turn) => {
  'access_token': 'access $turn',
  'refresh_token': 'refresh $turn',
  'token_type': 'bearer',
  'expires_in': 3600,
  'expires_at': 4102444800,
  'user': _user,
};

class _Vault implements SessionSecureStore {
  final values = {motionLegacySessionKey(_url): jsonEncode(_session(0))};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async => values[key] = value;
  @override
  Future<void> delete(String key) async => values.remove(key);
}

class _NoPlainRecord extends LocalStorage {
  @override
  Future<void> initialize() async {}
  @override
  Future<bool> hasAccessToken() async => false;
  @override
  Future<String?> accessToken() async => null;
  @override
  Future<void> persistSession(String persistSessionString) async {}
  @override
  Future<void> removePersistedSession() async {}
}

/// The server of the test, with a switch for the network of the phone.
class _Server {
  bool offline = false;
  bool checksAnswer = true;
  bool refuses = false;
  int renewals = 0;

  Future<http.Response> answer(http.Request request) async {
    final path = request.url.path;
    if (offline || (!checksAnswer && path.endsWith('/user'))) {
      throw const SocketException('synthetic: no network');
    }
    if (path.endsWith('/token') && refuses) {
      return _json({
        'code': 'refresh_token_not_found',
        'message': 'synthetic refusal',
      }, 400);
    }
    if (path.endsWith('/user')) return _json(_user);
    if (path.endsWith('/token')) return _json(_session(++renewals));
    return _json(false);
  }

  http.Response _json(Object body, [int status = 200]) => http.Response(
    jsonEncode(body),
    status,
    headers: {
      'content-type': 'application/json',
      'x-supabase-api-version': '2024-01-01',
    },
  );
}

void main() {
  useFreshInstall();

  setUpAll(() async {
    // Keep cached asset futures outside each widget test's fake-async zone.
    await ContentRepository.load();
    await CueTextResolver.load();
  });

  late _Server server;
  late MotionAccountRuntime runtime;
  late AccountConnection connection;
  late List<Object?> fences;

  Future<(MotionAccountRuntime, AccountConnection)> account() async {
    final root = Directory.systemTemp.createTempSync('ostinato_o2_116_');
    addTearDown(() => root.deleteSync(recursive: true));
    final marker = SessionInstallMarker(directory: root);
    await marker.markSet();
    final store = await createOstinatoSessionStorage(
      supabaseUrl: _url,
      secureStore: _Vault(),
      marker: marker,
      secureStorePlatform: true,
      vaultIsDurable: true,
      legacyFactory: (_) => _NoPlainRecord(),
    );
    return initializeMotionAccount(
      supportDirectory: root,
      startRuntime:
          ({
            required onDeletedAccount,
            required localAccountIds,
            required membershipCache,
          }) => startMotionRuntime(
            supportRoot: root,
            onDeletedAccount: onDeletedAccount,
            localAccountIds: localAccountIds,
            membershipCache: membershipCache,
            storage: store,
            initialize:
                ({
                  required url,
                  required publishableKey,
                  required app,
                  required emailRedirectTo,
                  required onDeletedAccount,
                  required localAccountIds,
                  membershipCache,
                  sessionStorage,
                  lastConfirmationStore,
                }) => MotionAccountRuntime.initialize(
                  url: _url,
                  publishableKey: 'test-placeholder',
                  app: app,
                  emailRedirectTo: emailRedirectTo,
                  onDeletedAccount: onDeletedAccount,
                  localAccountIds: localAccountIds,
                  membershipCache: membershipCache,
                  sessionStorage: sessionStorage,
                  lastConfirmationStore: lastConfirmationStore,
                ),
          ),
    );
  }

  Future<void> rounds(WidgetTester tester, [int count = 5]) async {
    for (var i = 0; i < count; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> until(
    WidgetTester tester,
    String what,
    bool Function() condition,
  ) async {
    for (var i = 0; i < 300 && !condition(); i++) {
      await rounds(tester, 1);
    }
    expect(condition(), isTrue, reason: what);
  }

  /// Renews the session as the SDK does by itself before it ends.
  Future<Object?> renew(WidgetTester tester) async {
    final failure = await tester.runAsync<Object?>(() async {
      try {
        await runtime.account.supabase.auth.refreshSession();
        return null;
      } on Object catch (error) {
        return error;
      }
    });
    await rounds(tester);
    return failure;
  }

  final page = find.text('OPEN_LESSON');
  int accountFences() => fences.where((r) => r == 'accountChange').length;
  int epoch() =>
      (connection.identityBoundary! as AccountOwnershipEpoch).revision;

  /// Starts the app as Alice and opens a page above the stage.
  Future<NavigatorState> openLesson(WidgetTester tester) async {
    server = _Server();
    fences = [];
    final idle = IdleAudioOwner();
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      IdleAudioOwner.channel,
      (call) {
        if (call.method == 'fenceContext') {
          fences.add((call.arguments as Map)['reason']);
        }
        return idle.answer(call);
      },
    );
    await tester.runAsync(
      () => http.runWithClient(
        () => production.startOstinato(
          startAccount: () async {
            final started = await account();
            (runtime, connection) = started;
            return started;
          },
        ),
        () => MockClient(server.answer),
      ),
    );
    // The loading page of the app has a navigator of its own; this one exists
    // only when the courses are there.
    final navigators = find.descendant(
      of: find.byType(ContentRepositoryScope),
      matching: find.byType(Navigator),
    );
    await until(
      tester,
      'the app is open for the confirmed person',
      () =>
          runtime.isCurrentSessionVerified && navigators.evaluate().isNotEmpty,
    );
    // The SDK's second restore replaces the session once after a start.
    await rounds(tester, 40);
    final navigator = tester.state<NavigatorState>(navigators.first);
    unawaited(
      navigator.push<void>(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('OPEN_LESSON')),
        ),
      ),
    );
    await rounds(tester, 10);
    expect(page, findsOneWidget);
    expect(connection.userId.value, _alice);
    fences.clear();
    return navigator;
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    // The last fence of the audio root has its own time limit.
    await rounds(tester);
    await tester.pump(const Duration(seconds: 4));
    await tester.runAsync(Supabase.instance.dispose);
  }

  void expectOpen(NavigatorState lesson, int before) {
    expect(runtime.isCurrentSessionVerified, isTrue);
    expect(connection.resourceAdmission!.value, isTrue);
    expect(lesson.mounted, isTrue);
    expect(page, findsOneWidget);
    expect(accountFences(), 0, reason: 'the audio of the lesson stays');
    expect(epoch(), before);
  }

  testWidgets('without a network the lesson and its audio stay, also when the '
      'network is back', (tester) async {
    final lesson = await openLesson(tester);
    final before = epoch();

    server.offline = true;
    expect(await renew(tester), isA<AuthRetryableFetchException>());
    expectOpen(lesson, before);

    // Half a network: the renewal gets through, the check does not.
    server
      ..offline = false
      ..checksAnswer = false;
    expect(await renew(tester), isNull);
    await until(tester, 'open', () => runtime.isCurrentSessionVerified);
    await rounds(tester);
    expectOpen(lesson, before);

    server.checksAnswer = true;
    expect(await renew(tester), isNull);
    await until(tester, 'open', () => runtime.isCurrentSessionVerified);
    await rounds(tester);
    expectOpen(lesson, before);
    expect(server.renewals, 2);
    await close(tester);
  });

  testWidgets('a refused renewal closes the lesson and fences the audio', (
    tester,
  ) async {
    final lesson = await openLesson(tester);
    final before = epoch();
    server.offline = true;
    expect(await renew(tester), isA<AuthRetryableFetchException>());
    expectOpen(lesson, before);

    server
      ..offline = false
      ..refuses = true;
    expect(await renew(tester), isA<AuthException>());
    await until(tester, 'signed out', () => connection.userId.value == null);
    await rounds(tester);
    expect(lesson.mounted, isFalse);
    expect(page, findsNothing);
    await until(tester, 'the audio is fenced', () => accountFences() > 0);
    expect(epoch(), greaterThan(before));

    // Nobody is confirmed now: the same error ends the epoch, as before.
    final signedOut = epoch();
    await tester.runAsync(() async {
      // ignore: invalid_use_of_internal_member
      runtime.account.supabase.auth.notifyException(
        AuthRetryableFetchException(message: 'synthetic'),
      );
    });
    await until(tester, 'the epoch ends', () => epoch() > signedOut);
    await close(tester);
  });

  testWidgets('another error of the account closes the lesson as before', (
    tester,
  ) async {
    final lesson = await openLesson(tester);
    final before = epoch();
    await tester.runAsync(() async {
      // ignore: invalid_use_of_internal_member
      runtime.account.supabase.auth.notifyException(StateError('synthetic'));
    });
    await until(tester, 'the lesson is closed', () => !lesson.mounted);
    // Nothing had sounded yet, so the owner is retired without a native call.
    expect(epoch(), greaterThan(before));
    await close(tester);
  });
}
