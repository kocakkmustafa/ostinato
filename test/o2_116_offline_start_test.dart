// The app is started without a network (O2-116). The production start of the
// app, its own session store, its own files and Core's real runtime run here,
// twice in a row on the same "phone"; only the secure store and the server are
// replaced. Nothing reaches a network.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:motion_account/motion_account.dart';
import 'package:ostinato/app/account_connection.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/design/app_scope.dart';
import 'package:ostinato/app/membership_record_store.dart';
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

/// The SDK reads the end of a session from the token alone.
String _token(DateTime end) => [
  for (final part in [
    {'alg': 'none'},
    {'sub': _alice, 'exp': end.millisecondsSinceEpoch ~/ 1000},
  ])
    base64Url.encode(utf8.encode(jsonEncode(part))).replaceAll('=', ''),
  'x',
].join('.');

Map<String, Object> _session({bool ended = false}) => {
  'access_token': _token(DateTime.now().add(Duration(hours: ended ? -2 : 24))),
  'refresh_token': 'synthetic refresh',
  'token_type': 'bearer',
  'expires_in': 3600,
  'user': _user,
};

class _Vault implements SessionSecureStore {
  final values = {motionLegacySessionKey(_url): jsonEncode(_session())};
  void end() =>
      values[motionLegacySessionKey(_url)] = jsonEncode(_session(ended: true));

  /// The phone does not let the app read it today.
  bool locked = false;
  @override
  Future<String?> read(String key) async =>
      locked ? throw PlatformException(code: 'locked') : values[key];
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

class _Server {
  bool offline = false;
  bool gone = false;

  Future<http.Response> answer(http.Request request) async {
    if (offline) throw const SocketException('synthetic: no network');
    final path = request.url.path;
    if (gone && (path.endsWith('/user') || path.endsWith('/token'))) {
      return _json({'code': 'session_not_found', 'message': 'synthetic'}, 403);
    }
    if (path.endsWith('/user')) return _json(_user);
    if (path.endsWith('/token')) return _json(_session());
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
    await ContentRepository.load();
    await CueTextResolver.load();
  });

  late Directory phone;
  late _Vault vault;
  late _Server server;
  late MotionAccountRuntime runtime;
  late AccountConnection connection;
  late bool ranBefore;

  File record() => File('${phone.path}/device_only/ostinato.confirmed.v1.json');

  setUp(() {
    phone = Directory.systemTemp.createTempSync('ostinato_o2_116_start_');
    vault = _Vault();
    ranBefore = false;
    server = _Server();
  });
  tearDown(() => phone.deleteSync(recursive: true));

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

  // The app's own pages stand under this one; the account page does not.
  bool open() => find
      .descendant(
        of: find.byType(ContentRepositoryScope),
        matching: find.byType(Navigator),
      )
      .evaluate()
      .isNotEmpty;

  Future<void> start(WidgetTester tester) async {
    final idle = IdleAudioOwner();
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      IdleAudioOwner.channel,
      idle.answer,
    );
    await tester.runAsync(
      () => http.runWithClient(
        () => production.startOstinato(
          startAccount: () async {
            final marker = SessionInstallMarker(directory: phone);
            // An install that ran before. Later starts find what the app left.
            if (!ranBefore) await marker.markSet();
            ranBefore = true;
            final started = await initializeMotionAccount(
              supportDirectory: phone,
              // The real one opens where the app opens it: in the start.
              sessionStorage: _NoPlainRecord(),
              initializeRuntime:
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
                  }) async => MotionAccountRuntime.initialize(
                    url: _url,
                    publishableKey: 'test-placeholder',
                    app: app,
                    emailRedirectTo: emailRedirectTo,
                    onDeletedAccount: onDeletedAccount,
                    localAccountIds: localAccountIds,
                    membershipCache: membershipCache,
                    sessionStorage: await createOstinatoSessionStorage(
                      supabaseUrl: _url,
                      secureStore: vault,
                      marker: marker,
                      secureStorePlatform: true,
                      vaultIsDurable: true,
                      legacyFactory: (_) => _NoPlainRecord(),
                    ),
                    lastConfirmationStore: lastConfirmationStore,
                  ),
            );
            (runtime, connection) = started;
            return started;
          },
        ),
        () => MockClient(server.answer),
      ),
    );
    await rounds(tester, 10);
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await rounds(tester);
    await tester.pump(const Duration(seconds: 4));
    await tester.runAsync(Supabase.instance.dispose);
  }

  Future<void> confirmedOnce(WidgetTester tester) async {
    await start(tester);
    await until(tester, 'open online', () => open() && record().existsSync());
    await rounds(tester, 40); // the SDK's second restore
    await close(tester);
  }

  /// Settings, account, "Sign out", and the data stays on the phone.
  Future<void> signOut(WidgetTester tester) async {
    final navigator = find.descendant(
      of: find.byType(ContentRepositoryScope),
      matching: find.byType(Navigator),
    );
    unawaited(
      tester
          .state<NavigatorState>(navigator.first)
          .push(MaterialPageRoute<void>(builder: connection.pageBuilder)),
    );
    await rounds(tester, 15);
    final leave = find.text('Sign out');
    await tester.scrollUntilVisible(
      leave,
      200,
      scrollable: find
          .descendant(
            of: find.byType(MotionAccountPage),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await rounds(tester, 5);
    await tester.tap(leave);
    await rounds(tester, 10);
    await tester.tap(find.byKey(const Key('sign-out-keep')));
    await rounds(tester, 20);
  }

  final notice = find.byKey(const Key('removal-receipt'));
  const filesLeft =
      'Some files are still on this phone. Open the app again with an internet '
      'connection, and it removes them by itself.';

  testWidgets('signed out while the key-value store of the phone fails: the '
      'next start without a network is closed', (tester) async {
    await confirmedOnce(tester);
    await start(tester);
    await until(tester, 'open online', open);
    // The SDK fails here before it tells anybody about the sign-out.
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/shared_preferences'),
      (call) async => call.method == 'remove'
          ? throw PlatformException(code: 'synthetic: storage')
          : call.method == 'getAll'
          ? <String, Object>{}
          : true,
    );
    await signOut(tester);
    // What the person reads must hold at the next start.
    expect(find.textContaining('Signed out on this device.'), findsOneWidget);
    expect(vault.values, isNotEmpty, reason: 'the session is still stored');
    await close(tester);

    server.offline = true;
    await start(tester);
    await rounds(tester, 20);
    expect(open(), isFalse);
    expect(record().existsSync(), isFalse);
    await close(tester);
  });

  testWidgets('the confirmation cannot be deleted at the sign-out: the person '
      'hears it, the next start without a network is closed, and the file goes '
      'then', (tester) async {
    await confirmedOnce(tester);
    await start(tester);
    await until(tester, 'open online', open);
    await rounds(tester, 40);
    final folder = record().parent.path;
    Process.runSync('chmod', ['a-w', folder]);
    addTearDown(() => Process.runSync('chmod', ['u+w', folder]));
    await signOut(tester);
    expect(connection.userId.value, isNull);
    expect(record().existsSync(), isTrue);
    expect(
      find.descendant(of: notice, matching: find.text(filesLeft)),
      findsOneWidget,
    );
    expect(find.byKey(const Key('removal-receipt-copy')), findsNothing);
    await tester.tap(find.byKey(const Key('removal-receipt-close')));
    await rounds(tester);
    expect(notice, findsNothing);
    await close(tester);
    expect(vault.values, isEmpty);

    Process.runSync('chmod', ['u+w', folder]);
    server.offline = true;
    await start(tester);
    await until(tester, 'the file is gone', () => !record().existsSync());
    expect(connection.userId.value, isNull);
    await close(tester);
  });

  testWidgets('the session cannot be read at one start: the confirmation '
      'stays for the next one', (tester) async {
    await confirmedOnce(tester);
    vault.locked = true;
    await start(tester);
    await rounds(tester, 20);
    expect(connection.userId.value, isNull);
    expect(record().existsSync(), isTrue);
    await close(tester);
    vault.locked = false;
    server.offline = true;
    await start(tester);
    await until(tester, 'open without a network', open);
    await close(tester);
  });

  for (final ended in [false, true]) {
    testWidgets(
      'confirmed before, now offline${ended ? ', session ended' : ''}: '
      'the app opens, and the paid lessons with it',
      (tester) async {
        await confirmedOnce(tester);
        if (ended) vault.end();
        await tester.runAsync(
          () => OstinatoMembershipRecordStore(directory: phone).write(
            MotionMembershipRecord(
              userId: _alice,
              app: 'ostinato',
              active: true,
              anyActive: true,
              // Older than "fresh", so the server is asked.
              verifiedAt: DateTime.now().subtract(const Duration(days: 2)),
            ),
          ),
        );
        server.offline = true;
        await start(tester);
        await until(tester, 'open offline', open);
        final session = Supabase.instance.client.auth.currentSession!;
        expect(session.isExpired, ended);
        expect(connection.userId.value, _alice);
        for (var i = 0; i < 2; i++) {
          final status = await tester.runAsync(
            runtime.account.membershipStatus,
          );
          expect(status!.active, isTrue);
          expect(status.fromCache, isTrue);
        }
        await rounds(tester, 20);
        expect(open(), isTrue);
        expect(record().existsSync(), isTrue);
        await close(tester);
      },
    );
  }

  testWidgets('never confirmed on this phone: closed as before', (
    tester,
  ) async {
    server.offline = true;
    await start(tester);
    await until(
      tester,
      'no answer',
      () => runtime.phase.value == MotionIdentityPhase.unavailable,
    );
    expect(open(), isFalse);
    expect(record().existsSync(), isFalse);
    await close(tester);
  });

  testWidgets('seven days later it is closed', (tester) async {
    await confirmedOnce(tester);
    final file = record();
    final json = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    (json['record'] as Map<String, dynamic>)['confirmedAt'] = DateTime.now()
        .toUtc()
        .subtract(const Duration(days: 7))
        .toIso8601String();
    file.writeAsStringSync(jsonEncode(json));
    server.offline = true;
    await start(tester);
    await until(
      tester,
      'no answer',
      () => runtime.phase.value == MotionIdentityPhase.unavailable,
    );
    expect(open(), isFalse);
    await close(tester);
  });

  testWidgets('the server ended the session: closed, and the record goes', (
    tester,
  ) async {
    await confirmedOnce(tester);
    server.gone = true;
    await start(tester);
    await until(tester, 'the record is gone', () => !record().existsSync());
    expect(open(), isFalse);
    await close(tester);
    server
      ..gone = false
      ..offline = true;
    await start(tester);
    await rounds(tester, 20);
    expect(open(), isFalse);
    await close(tester);
  });

  testWidgets('the file holds the id and the time, nothing else', (
    tester,
  ) async {
    await confirmedOnce(tester);
    final json = jsonDecode(record().readAsStringSync()) as Map;
    expect(json.keys, unorderedEquals(['schemaVersion', 'record']));
    expect(
      (json['record'] as Map).keys,
      unorderedEquals(['userId', 'confirmedAt']),
    );
    expect((json['record'] as Map)['userId'], _alice);
  });
}
