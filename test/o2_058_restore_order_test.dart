// Session restore ordering in the app (O2-058). The production account start
// and the app's own session store run with Core's real runtime; only the
// secure store and the server are replaced, nothing reaches a network. The test
// decides when the second read of the store ends.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:motion_account/motion_account.dart';
import 'package:ostinato/app/account_connection.dart';
import 'package:ostinato/app/motion_account_bootstrap.dart';
import 'package:ostinato/app/session/ostinato_session_storage.dart';
import 'package:ostinato/app/session/session_install_guard.dart';
import 'package:ostinato/app/session/session_secure_store.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _url = 'http://127.0.0.1:9';
const _alice = '00000000-0000-4000-8000-000000000001';
const _bob = '00000000-0000-4000-8000-000000000002';

Map<String, Object> _user(String id) => {
  'id': id,
  'aud': 'authenticated',
  'created_at': '2026-09-24T00:00:00Z',
  'app_metadata': <String, Object>{},
};

String _session(String id) => jsonEncode({
  'access_token': 'access $id',
  'refresh_token': 'refresh $id',
  'token_type': 'bearer',
  'expires_in': 3600,
  'expires_at': 4102444800,
  'user': _user(id),
});

class _Vault implements SessionSecureStore {
  final values = <String, String>{};

  /// While set, a write waits for it before it changes anything.
  Completer<void>? hold;
  int waiting = 0;

  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async {
    final held = hold;
    if (held != null) {
      waiting++;
      await held.future;
    }
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async => values.remove(key);
}

/// The app's marker file; its disk can be made to take long.
class _Marker implements SessionPlainMarkerStore {
  _Marker(Directory directory)
    : _file = SessionInstallMarker(directory: directory);

  final SessionInstallMarker _file;

  /// While set, the signed-out note waits for it before it is written.
  Completer<void>? hold;

  @override
  Future<void> markSignedOut() async {
    await hold?.future;
    await _file.markSignedOut();
  }

  @override
  Future<bool> isSet() => _file.isSet();
  @override
  Future<bool> isSignedOut() => _file.isSignedOut();
  @override
  Future<bool> isPlain() => _file.isPlain();
  @override
  Future<void> markSet() => _file.markSet();
  @override
  Future<void> markPlain() => _file.markPlain();
  @override
  Future<void> clear() => _file.clear();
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

/// The app's store; the second read has its record and hands it over late.
class _LateSecondRead extends LocalStorage {
  _LateSecondRead(this._store);
  final LocalStorage _store;
  final _gate = Completer<void>();
  int reads = 0;
  String? handedOver;

  void release() {
    if (!_gate.isCompleted) _gate.complete();
  }

  @override
  Future<void> initialize() => _store.initialize();
  @override
  Future<bool> hasAccessToken() => _store.hasAccessToken();
  @override
  Future<String?> accessToken() async {
    final second = ++reads == 2;
    final record = await _store.accessToken();
    if (!second) return record;
    await _gate.future;
    return handedOver = record;
  }

  @override
  Future<void> persistSession(String persistSessionString) =>
      _store.persistSession(persistSessionString);
  @override
  Future<void> removePersistedSession() => _store.removePersistedSession();
}

Future<void> _until(bool Function() condition) async {
  final clock = Stopwatch()..start();
  while (!condition()) {
    if (clock.elapsed > const Duration(seconds: 10)) fail('not reached');
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

/// Long enough for a late event to arrive.
Future<void> _settle() =>
    Future<void>.delayed(const Duration(milliseconds: 250));

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const channels = {
    'com.llfbandit.app_links/messages': null,
    'com.llfbandit.app_links/events': null,
    'plugins.flutter.io/shared_preferences': <String, Object>{},
  };

  late Directory root;
  late _Vault vault;
  late _Marker marker;
  late _LateSecondRead store;
  late MotionAccountRuntime runtime;
  late AccountConnection connection;
  late List<String?> opened;
  late bool logoutFails;
  late bool renewsAlice;

  Future<http.Response> answer(http.Request request) async {
    final path = request.url.path;
    Object body = false;
    var status = 200;
    if (path.endsWith('/user')) {
      final token = request.headers.entries
          .firstWhere((e) => e.key.toLowerCase() == 'authorization')
          .value;
      body = _user(token.endsWith(_bob) ? _bob : _alice);
    } else if (path.endsWith('/token')) {
      body = jsonDecode(_session(renewsAlice ? _alice : _bob)) as Object;
    } else if (path.endsWith('/logout') && logoutFails) {
      status = 500;
    }
    return http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json'},
      request: request,
    );
  }

  setUp(() async {
    for (final MapEntry(:key, :value) in channels.entries) {
      messenger.setMockMethodCallHandler(
        MethodChannel(key),
        (call) async => call.method == 'getAll' || value == null ? value : true,
      );
    }
    root = Directory.systemTemp.createTempSync('ostinato_o2_058_');
    marker = _Marker(root);
    await marker.markSet();
    vault = _Vault();
    vault.values[motionLegacySessionKey(_url)] = _session(_alice);
    logoutFails = false;
    renewsAlice = false;
    opened = [];
  });

  tearDown(() async {
    vault.hold?.complete();
    marker.hold?.complete();
    store.release();
    connection.disposeBinding!();
    await Supabase.instance.dispose();
    for (final name in channels.keys) {
      messenger.setMockMethodCallHandler(MethodChannel(name), null);
    }
    root.deleteSync(recursive: true);
  });

  /// Starts as Alice; the second read of her record is still on its way.
  /// [bare]: Core gets the app's own store itself, as in the app. [left]: as
  /// after a sign-out of these accounts that the last run could not finish.
  Future<void> startAsAlice({
    bool durable = true,
    bool bare = false,
    Iterable<String> left = const [],
  }) async {
    final chosen = await createOstinatoSessionStorage(
      supabaseUrl: _url,
      secureStore: vault,
      marker: marker,
      secureStorePlatform: true,
      vaultIsDurable: durable,
      legacyFactory: (_) => _NoPlainRecord(),
    );
    store = _LateSecondRead(chosen!);
    (runtime, connection) = await initializeMotionAccount(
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
            leftSessions: left,
            storage: bare ? chosen : store,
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
    await _until(
      () => runtime.isCurrentSessionVerified && (bare || store.reads == 2),
    );
    expect(connection.userId.value, _alice);
    connection.userId.addListener(() => opened.add(connection.userId.value));
  }

  Future<void> secondReadEnds() async {
    store.release();
    await _until(() => store.handedOver != null);
    expect(store.handedOver, contains(_alice));
    await _settle();
  }

  Future<void> expectNobody() async {
    await secondReadEnds();
    expect(connection.userId.value, isNull);
    expect(opened.whereType<String>(), isEmpty);
    expect(runtime.account.currentUser, isNull);
    expect(runtime.isCurrentSessionVerified, isFalse);
    // The next launch finds nobody either.
    await _until(() => vault.values.isEmpty);
    final clock = Stopwatch()..start();
    while (!await marker.isSignedOut()) {
      if (clock.elapsed > const Duration(seconds: 10)) fail('no note');
    }
  }

  void run(String name, Future<void> Function() body) =>
      test(name, () => http.runWithClient(body, () => MockClient(answer)));

  run('restore order: sign-out', () async {
    await startAsAlice();
    await runtime.account.signOut();
    await expectNobody();
  });

  run('restore order: sign-out without the server', () async {
    logoutFails = true;
    await startAsAlice();
    await expectLater(runtime.account.signOut(), throwsA(anything));
    await expectNobody();
  });

  run('restore order: guest choice', () async {
    await startAsAlice();
    await runtime.continueAsGuest();
    await expectNobody();
  });

  // The note of the sign-out goes to the disk first, then the old record is
  // deleted, then the new one is written. How long the disk takes is not known.
  for (final slowDisk in [false, true]) {
    for (final durable in [true, false]) {
      final kind = durable ? 'iOS' : 'Android';
      final disk = slowDisk ? ', a disk that takes long' : '';
      run(
        'restore order: the next person stays signed in, $kind store$disk',
        () async {
          await startAsAlice(durable: durable);
          if (slowDisk) marker.hold = Completer<void>();
          await runtime.account.signOut();
          await runtime.account.supabase.auth.signInWithPassword(
            email: 'b@example.invalid',
            password: 'synthetic',
          );
          await _until(() => runtime.isCurrentSessionVerified);
          await secondReadEnds();
          if (slowDisk) {
            expect(vault.values.values.single, contains(_alice));
            marker.hold!.complete();
            marker.hold = null;
          }
          await _until(() => vault.values.values.join().contains(_bob));
          await _settle(); // Nothing late may replace it.
          expect(connection.userId.value, _bob);
          expect(opened.whereType<String>(), [_bob]);
          expect(runtime.account.currentUser?.id, _bob);
          expect(vault.values.values.single, contains(_bob));
        },
      );
    }
  }

  run('restore order: an untouched start stays signed in', () async {
    await startAsAlice();
    final first = runtime.account.supabase.auth.currentSession;
    await secondReadEnds();
    // The record is a new Session object: Core checks it again, page open.
    final second = runtime.account.supabase.auth.currentSession;
    expect(second, isNotNull);
    expect(identical(first, second), isFalse);
    await _until(() => runtime.isCurrentSessionVerified);
    expect(connection.userId.value, _alice);
    expect(opened, isEmpty);
    expect(vault.values.values.single, contains(_alice));
  });

  // Core tells the store at once that somebody signed out; the removal waits
  // for a running write. The process may end before that write does.
  for (final left in [
    const <String>[],
    const [_bob],
  ]) {
    for (final durable in [true, false]) {
      final kind = durable ? 'iOS' : 'Android';
      final start = left.isEmpty ? '' : ', a start with an unfinished sign-out';
      run('restore order: sign-out during a store write that does not end, '
          'then a new start, $kind store$start', () async {
        await startAsAlice(durable: durable, bare: true, left: left);
        await _settle(); // The SDK's own second read is over.
        renewsAlice = true;
        vault.hold = Completer<void>();
        await runtime.account.supabase.auth.refreshSession();
        await _until(() => vault.waiting > 0);

        await runtime.account.signOut();
        final clock = Stopwatch()..start();
        while (!await marker.isSignedOut()) {
          // Core waits 5 seconds for the write; the note must not.
          if (clock.elapsed > const Duration(seconds: 4)) fail('no note');
          await Future<void>.delayed(const Duration(milliseconds: 5));
        }
        expect(vault.values.values.single, contains(_alice));

        // The process ends here: only what is on the disk goes on.
        final next = await createOstinatoSessionStorage(
          supabaseUrl: _url,
          secureStore: _Vault()..values.addAll(vault.values),
          marker: marker,
          secureStorePlatform: true,
          vaultIsDurable: durable,
          legacyFactory: (_) => _NoPlainRecord(),
        );
        await next!.initialize();
        expect(await next.accessToken(), isNull);

        // Should the process live on, the late write does not lift the note.
        vault.hold!.complete();
        vault.hold = null;
        await _until(() => vault.values.isEmpty);
        await _settle();
        expect(await marker.isSignedOut(), isTrue);
      });
    }
  }

  run('restore order: a sign-in after such a sign-out stays', () async {
    await startAsAlice(bare: true);
    await _settle();
    renewsAlice = true;
    vault.hold = Completer<void>();
    await runtime.account.supabase.auth.refreshSession();
    await _until(() => vault.waiting > 0);
    await runtime.account.signOut();
    renewsAlice = false;
    await runtime.account.supabase.auth.signInWithPassword(
      email: 'b@example.invalid',
      password: 'synthetic',
    );
    vault.hold!.complete();
    vault.hold = null;
    await _until(() => vault.values.values.join().contains(_bob));
    final clock = Stopwatch()..start();
    while (!await marker.isSet()) {
      if (clock.elapsed > const Duration(seconds: 10)) fail('not trusted');
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(vault.values.values.single, contains(_bob));
    await _until(() => runtime.isCurrentSessionVerified);
    expect(runtime.account.currentUser?.id, _bob);
  });
}
