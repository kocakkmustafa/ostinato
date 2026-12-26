// Session restore ordering over several starts (O2-116). The production account
// start and the app's own session store run with Core's real runtime; only the
// secure store, the plain store, the marker's reads and the server are
// replaced. A start reads only what an earlier one left behind.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:motion_account/motion_account.dart';
import 'package:ostinato/app/account_connection.dart';
import 'package:ostinato/app/account_removal/account_removal.dart';
import 'package:ostinato/app/account_removal/removal_receipt.dart';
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

/// Alice's record always has the later expiry: nothing may be decided by it.
String _session(String id) => jsonEncode({
  'access_token': 'access $id',
  'refresh_token': 'refresh $id',
  'token_type': 'bearer',
  'expires_in': 3600,
  'expires_at': id == _alice ? 4102444800 : 4102440000,
  'user': _user(id),
});

/// What is on the disk of the phone, and what fails on it.
class _Disk {
  String? vault;
  String? plain;
  bool vaultReadFails = false;
  bool vaultWriteFails = false;
  bool vaultDeleteFails = false;
  bool plainWriteFails = false;
  bool markerReadFails = false;
  bool markerWriteFails = false;

  /// While set, a vault write waits for it before it changes anything.
  Completer<void>? holdWrite;
  int waiting = 0;

  /// Store and marker changes that have started and not ended.
  int running = 0;

  Future<T> track<T>(Future<T> Function() change) async {
    running++;
    try {
      return await change();
    } finally {
      running--;
    }
  }

  /// Nothing has been running for a while; a held write does not count.
  Future<void> quiet() async {
    final clock = Stopwatch()..start();
    var calm = 0;
    while (calm < 10) {
      if (clock.elapsed > const Duration(seconds: 10)) fail('not quiet');
      await Future<void>.delayed(const Duration(milliseconds: 5));
      calm = running == 0 ? calm + 1 : 0;
    }
  }

  void healthy() {
    vaultReadFails = vaultWriteFails = vaultDeleteFails = false;
    plainWriteFails = markerReadFails = markerWriteFails = false;
  }
}

class _Vault implements SessionSecureStore {
  _Vault(this.disk);
  final _Disk disk;

  /// The process this store belongs to is over.
  bool ended = false;

  @override
  Future<String?> read(String key) async {
    if (disk.vaultReadFails) throw StateError('vault');
    return disk.vault;
  }

  @override
  Future<void> write(String key, String value) async {
    if (disk.holdWrite case final held?) {
      disk.waiting++;
      await held.future;
    }
    if (disk.vaultWriteFails) throw StateError('vault');
    if (!ended) disk.vault = value;
  }

  @override
  Future<void> delete(String key) async {
    if (disk.vaultDeleteFails) throw StateError('vault');
    if (!ended) disk.vault = null;
  }
}

class _Plain extends LocalStorage {
  _Plain(this.disk);
  final _Disk disk;

  @override
  Future<void> initialize() async {}
  @override
  Future<bool> hasAccessToken() async => disk.plain != null;
  @override
  Future<String?> accessToken() async => disk.plain;
  @override
  Future<void> persistSession(String persistSessionString) async {
    if (disk.plainWriteFails) throw SessionStoreException('write');
    disk.plain = persistSessionString;
  }

  @override
  Future<void> removePersistedSession() async => disk.plain = null;
}

class _Marker implements SessionPlainMarkerStore {
  _Marker(this.disk, Directory root)
    : file = SessionInstallMarker(directory: root);
  final _Disk disk;
  final SessionInstallMarker file;

  Future<T> _read<T>(Future<T> Function() read) async {
    if (disk.markerReadFails) throw const FileSystemException('marker');
    return disk.track(read);
  }

  Future<void> _write(Future<void> Function() write) async {
    if (disk.markerWriteFails) throw const FileSystemException('marker');
    await disk.track(write);
  }

  @override
  Future<bool> isSet() => _read(file.isSet);
  @override
  Future<bool> isSignedOut() => _read(file.isSignedOut);
  @override
  Future<bool> isPlain() => _read(file.isPlain);
  @override
  Future<void> markPlain() => _write(file.markPlain);
  @override
  Future<void> markSet() => _write(file.markSet);
  @override
  Future<void> markSignedOut() => _write(file.markSignedOut);
  @override
  Future<void> clear() => _write(file.clear);
}

Future<void> _until(bool Function() condition) async {
  final clock = Stopwatch()..start();
  while (!condition()) {
    if (clock.elapsed > const Duration(seconds: 10)) fail('not reached');
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

/// Long enough for a late event or a store change to arrive.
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
  late _Disk disk;
  late bool durable;
  _Vault? vault;
  AccountConnection? connection;
  late MotionAccountRuntime runtime;

  Future<http.Response> answer(http.Request request) async {
    final path = request.url.path;
    Object body = false;
    if (path.endsWith('/user')) {
      final token = request.headers.entries
          .firstWhere((e) => e.key.toLowerCase() == 'authorization')
          .value;
      body = _user(token.endsWith(_bob) ? _bob : _alice);
    } else if (path.endsWith('/token')) {
      final forAlice =
          request.body.contains('a@example') || request.body.contains(_alice);
      body = jsonDecode(_session(forAlice ? _alice : _bob)) as Object;
    }
    return http.Response(
      jsonEncode(body),
      200,
      headers: {'content-type': 'application/json'},
      request: request,
    );
  }

  /// The process ends: nothing it still does reaches the disk.
  Future<void> end() async {
    vault?.ended = true;
    final open = connection;
    connection = null;
    if (open == null) return;
    open.disposeBinding!();
    await Supabase.instance.dispose();
  }

  /// The app starts, with all it does by itself.
  Future<void> start() async {
    await end();
    vault = _Vault(disk);
    final chosen = await createOstinatoSessionStorage(
      supabaseUrl: _url,
      secureStore: vault!,
      marker: _Marker(disk, root),
      secureStorePlatform: true,
      vaultIsDurable: durable,
      legacyFactory: (_) => _Plain(disk),
    );
    (runtime, connection) = await initializeMotionAccount(
      supportDirectory: root,
      sessionStorage: chosen,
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
    );
    await _settle();
  }

  String? person() => runtime.account.currentUser?.id;

  Future<void> signIn(String id) async {
    await runtime.account.supabase.auth.signInWithPassword(
      email: '${id == _alice ? 'a' : 'b'}@example.invalid',
      password: 'synthetic',
    );
    await _until(() => connection!.userId.value == id);
    await _settle();
    await disk.quiet();
  }

  Directory accounts() => Directory('${root.path}/accounts');
  List<String> folders() => [
    if (accounts().existsSync())
      for (final entry in accounts().listSync()) entry.path.split('/').last,
  ];

  /// The first start of the restore order cases.
  Future<void> cutRemoval() async {
    File('${accounts().path}/$_alice/results.json')
      ..createSync(recursive: true)
      ..writeAsStringSync('{}');
    final reached = Completer<void>();
    unawaited(
      AccountRemoval(
        root: root,
        receipts: RemovalReceipts(),
        sweepRecordings: () async {},
      ).signOutAndRemove(
        accountUserId: _alice,
        signOut: () {
          reached.complete();
          return Completer<void>().future;
        },
        sameSession: () => true,
      ),
    );
    await reached.future;
    expect(folders(), ['$_alice.removing-1']);
  }

  setUp(() async {
    for (final MapEntry(:key, :value) in channels.entries) {
      messenger.setMockMethodCallHandler(
        MethodChannel(key),
        (call) async => call.method == 'getAll' || value == null ? value : true,
      );
    }
    root = Directory.systemTemp.createTempSync('ostinato_o2_116_');
    await SessionInstallMarker(directory: root).markSet();
    disk = _Disk()..vault = _session(_alice);
    durable = true;
  });

  tearDown(() async {
    disk.holdWrite?.complete();
    await end();
    for (final name in channels.keys) {
      messenger.setMockMethodCallHandler(MethodChannel(name), null);
    }
    root.deleteSync(recursive: true);
  });

  void run(String name, Future<void> Function() body) {
    for (final kind in ['iOS', 'Android']) {
      test('$name, $kind store', () {
        durable = kind == 'iOS';
        return http.runWithClient(body, () => MockClient(answer));
      });
    }
  }

  group('restore order, several starts:', () {
    for (final (name, fault) in <(String, void Function())>[
      ('marker', () => disk.markerReadFails = true),
      ('vault', () => disk.vaultReadFails = true),
      (
        'marker and vault',
        () => disk.markerReadFails = disk.vaultReadFails = true,
      ),
      (
        'marker and vault, read and change',
        () => disk.markerReadFails = disk.vaultReadFails =
            disk.markerWriteFails = disk.vaultDeleteFails = true,
      ),
      (
        'marker and vault, change',
        () => disk.markerWriteFails = disk.vaultDeleteFails = true,
      ),
    ]) {
      run(name, () async {
        await start();
        expect(person(), _alice);
        await cutRemoval();

        fault();
        await start();
        expect(person(), isNull);

        disk.healthy();
        await start();
        expect(person(), isNull);
        await start();
        expect(person(), isNull);
        expect(disk.vault, isNull);
        expect(folders(), isEmpty, reason: 'finished in the end');
      });
    }

    run('the receipt comes at the end', () async {
      await start();
      await cutRemoval();
      disk
        ..markerReadFails = true
        ..vaultReadFails = true;
      await start();
      expect(connection!.removalReceipts!.value, isNull);
      expect(folders(), ['$_alice.removing-1']);

      disk.healthy();
      await start();
      expect(connection!.removalReceipts!.value, isNotNull);
      expect(folders(), isEmpty);
    });

    run('the next person', () async {
      await start();
      await cutRemoval();
      disk.vaultReadFails = true;
      await start();
      await signIn(_bob);
      disk.healthy();
      for (var i = 0; i < 2; i++) {
        await start();
        expect(person(), isNot(_alice));
      }
      expect(folders(), isEmpty);
    });

    run('the same person signs in again and stays signed in', () async {
      await start();
      await cutRemoval();
      disk.vaultReadFails = true;
      await start();
      expect(person(), isNull);
      disk.vaultReadFails = false;
      await signIn(_alice);
      for (var i = 0; i < 2; i++) {
        await start();
        expect(person(), _alice);
      }
      expect(
        folders().where((name) => name.contains('.remov')),
        isEmpty,
        reason: 'the files that were set aside are gone',
      );
    });

    run('the record of another person is not touched', () async {
      await start();
      await cutRemoval();
      await end();
      disk
        ..vault = _session(_bob)
        ..markerReadFails = true;
      await start();
      expect(person(), isNull);
      expect(disk.vault, contains(_bob));
      disk.healthy();
      await start();
      expect(person(), _bob);
      expect(folders(), isEmpty);
    });
  });

  group('restore order, next person:', () {
    run('writes', () async {
      await start();
      expect(person(), _alice);
      disk
        ..vaultWriteFails = true
        ..plainWriteFails = true;
      await signIn(_bob);
      expect(person(), _bob, reason: 'the running app goes on');
      disk.healthy();
      await start();
      expect(person(), isNot(_alice));
    });

    run('a slow write', () async {
      await start();
      disk
        ..holdWrite = Completer<void>()
        ..plainWriteFails = true;
      await signIn(_bob);
      await _until(() => disk.waiting > 0);
      await end();
      disk
        ..holdWrite!.complete()
        ..holdWrite = null
        ..healthy();
      await start();
      expect(person(), isNot(_alice));
    });

    for (final (name, fault) in <(String, void Function())>[
      ('marker', () => disk.markerReadFails = true),
      (
        'marker and vault',
        () => disk.markerReadFails = disk.vaultReadFails = true,
      ),
    ]) {
      run('start, $name', () async {
        fault();
        await start();
        expect(person(), isNull);
        await signIn(_bob);
        disk.healthy();
        await start();
        expect(person(), isNot(_alice));
      });
    }

    run('the new person stays', () async {
      await start();
      await signIn(_bob);
      for (var i = 0; i < 3; i++) {
        await start();
        expect(person(), _bob);
      }
      expect(disk.vault, contains(_bob));
      expect(disk.plain, isNull);
    });
  });

  group('the vault stays unreadable:', () {
    for (final (name, id) in [('the same', _alice), ('the next', _bob)]) {
      run('$name person stays signed in', () async {
        disk.vaultReadFails = true;
        await start();
        expect(person(), isNull);
        await signIn(id);
        for (var i = 0; i < 3; i++) {
          await start();
          expect(person(), id);
          await disk.quiet();
        }
        disk.healthy();
        for (var i = 0; i < 3; i++) {
          await start();
          expect(person(), id);
          await disk.quiet();
        }
        expect(disk.vault, contains(id));
        expect(disk.plain, isNull);
      });
    }

    run('a sign-out stays', () async {
      disk.vaultReadFails = disk.vaultDeleteFails = disk.vaultWriteFails = true;
      await start();
      await signIn(_bob);
      await start();
      expect(person(), _bob);
      await runtime.account.signOut();
      await _settle();
      await disk.quiet();
      for (var i = 0; i < 4; i++) {
        if (i == 2) disk.healthy();
        await start();
        expect(person(), isNull);
        await disk.quiet();
      }
    });

    run('and cannot be changed', () async {
      disk.vaultReadFails = disk.vaultDeleteFails = disk.vaultWriteFails = true;
      await start();
      await signIn(_bob);
      for (var i = 0; i < 2; i++) {
        await start();
        expect(person(), _bob);
        await disk.quiet();
      }
      disk.healthy();
      for (var i = 0; i < 2; i++) {
        await start();
        expect(person(), _bob);
        await disk.quiet();
      }
    });

    run('the vault answers again during a start', () async {
      disk.vaultReadFails = disk.vaultDeleteFails = disk.vaultWriteFails = true;
      await start();
      await signIn(_bob);
      await start();
      disk.healthy();
      expect(disk.vault, contains(_alice));
      await runtime.account.supabase.auth.refreshSession();
      await _settle();
      await disk.quiet();
      expect(person(), _bob);
      await start();
      expect(person(), _bob);
      await runtime.account.signOut();
      await _settle();
      await disk.quiet();
      await start();
      expect(person(), isNull);
    });
  });

  group('the same person stays signed in:', () {
    run('a renewal whose writes fail', () async {
      await start();
      disk
        ..vaultWriteFails = true
        ..plainWriteFails = true;
      await runtime.account.supabase.auth.refreshSession();
      await _settle();
      disk.healthy();
      await start();
      expect(person(), _alice);
    });

    run('a start, marker', () async {
      disk.markerReadFails = true;
      await start();
      expect(person(), isNull);
      disk.healthy();
      await start();
      expect(person(), _alice);
    });

    run('signing in again in such a start', () async {
      disk.markerReadFails = true;
      await start();
      await signIn(_alice);
      disk.healthy();
      await start();
      expect(person(), _alice);
    });
  });
}
