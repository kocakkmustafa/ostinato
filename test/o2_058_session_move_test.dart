// O2-058 (OST-058 / OST-197): the session move proven across launches, with
// the app's REAL plain store on shared_preferences,
// the real install marker file and Core's real migrating store. Only the
// Keychain/Keystore is a fake. In-memory legacy fakes hid a defect here: the
// real store may be initialized only once per instance.
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motion_account/motion_account.dart'
    show MotionMigratingSessionStorage, MotionSessionMigrationOutcome;
import 'package:ostinato/app/motion_account_bootstrap.dart'
    show logSessionStoreEvent;
import 'package:ostinato/app/session/ostinato_session_storage.dart';
import 'package:ostinato/app/session/session_install_guard.dart';
import 'package:ostinato/app/session/session_secure_store.dart';
// The plain store of supabase_flutter; tests only, no new package.
// ignore: depend_on_referenced_packages
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show LocalStorage, SharedPreferencesLocalStorage;

const _url = 'https://abcd1234.supabase.co';
const _key = 'sb-abcd1234-auth-token';
const _old =
    '{"access_token":"SENTINEL-A","refresh_token":"SENTINEL-AR","expires_at":2000}';
const _new =
    '{"access_token":"SENTINEL-B","refresh_token":"SENTINEL-BR","expires_at":3000}';

/// Stands for the process ending at this step.
class _Killed extends Error {}

/// The vault outlives an uninstall, as the iOS Keychain does.
class _Vault implements SessionSecureStore {
  final Map<String, String> values = {};
  bool failRead = false;
  bool failWrite = false;
  bool failDelete = false;

  @override
  Future<String?> read(String key) async {
    if (failRead) throw StateError('host text SENTINEL');
    return values[key];
  }

  @override
  Future<void> write(String key, String value) async {
    if (failWrite) throw StateError('host text SENTINEL');
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    if (failDelete) throw StateError('host text SENTINEL');
    values.remove(key);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory support;
  late _Vault vault;
  late List<String> events;

  Future<String?> plain() async =>
      (await SharedPreferences.getInstance()).getString(_key);

  File marker() => File('${support.path}/ostinato.session_install.v1.json');

  /// One app launch, up to the point where Supabase has its store ready.
  Future<LocalStorage> launch({
    SessionInstallMarkerStore? markerStore,
    LocalStorage Function(String key)? legacyFactory,
  }) async {
    final storage = (await createOstinatoSessionStorage(
      supabaseUrl: _url,
      secureStore: vault,
      marker: markerStore ?? SessionInstallMarker(directory: support),
      secureStorePlatform: true,
      legacyFactory: legacyFactory,
      onEvent: events.add,
    ))!;
    await storage.initialize();
    return storage;
  }

  setUp(() {
    support = Directory.systemTemp.createTempSync('o2058');
    vault = _Vault();
    events = <String>[];
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(() => support.deleteSync(recursive: true));

  group('a session of 1.0.2 / 1.0.3', () {
    test(
      'moves on the FIRST launch, once; the second removes the plain copy',
      () async {
        SharedPreferences.setMockInitialValues({_key: _old});

        final first = await launch();
        expect(await first.accessToken(), _old);
        expect(vault.values, {_key: _old});
        expect(await plain(), _old, reason: 'kept until the next launch');
        expect(events, ['migrated']);

        final second = await launch();
        expect(await second.accessToken(), _old);
        expect(
          (second as MotionMigratingSessionStorage).outcome,
          MotionSessionMigrationOutcome.alreadyMigrated,
        );
        expect(await plain(), isNull);
        expect(events, ['migrated']);
      },
    );

    test(
      'the vault refuses writes on the first launch: signed in, moved later',
      () async {
        SharedPreferences.setMockInitialValues({_key: _old});
        vault.failWrite = true;
        final first = await launch();
        expect(await first.accessToken(), _old);
        expect(await plain(), _old);

        vault.failWrite = false;
        final second = await launch();
        expect(await second.accessToken(), _old);
        expect(vault.values, {_key: _old});
        await launch();
        expect(await plain(), isNull);
      },
    );
  });

  test('the vault cannot be read on the first launch: nothing lost, moved '
      'on the next one', () async {
    SharedPreferences.setMockInitialValues({_key: _old});
    vault.failRead = true;
    final first = await launch();
    expect(await first.hasAccessToken(), isFalse); // in doubt: memory only
    expect(await plain(), _old);

    vault.failRead = false;
    expect(await (await launch()).accessToken(), _old);
    expect(vault.values, {_key: _old});
    await launch();
    expect(await plain(), isNull);
  });

  test('a vault that refuses writes and deletes keeps serving the plain '
      'session on every launch', () async {
    await SessionInstallMarker(directory: support).markSet();
    SharedPreferences.setMockInitialValues({_key: _old});
    vault
      ..failWrite = true
      ..failDelete = true;
    for (var i = 0; i < 3; i++) {
      expect(await (await launch()).accessToken(), _old);
    }
    expect(marker().existsSync(), isTrue);
  });

  // Every place the process can die between "nothing done" and "move done".
  // After the kill a normal launch must have exactly the old session; once a
  // later launch has read it from the vault, it is there only.
  group('the move is interrupted', () {
    Future<void> expectMovedOnNextLaunch() async {
      final next = await launch();
      expect(await next.accessToken(), _old);
      expect(vault.values, {_key: _old});
      await launch();
      expect(await plain(), isNull);
      expect(marker().existsSync(), isTrue);
    }

    setUp(() => SharedPreferences.setMockInitialValues({_key: _old}));

    test('before the install marker is written', () async {
      await launch(markerStore: _UnwritableMarker(support));
      expect(await plain(), _old);
      expect(marker().existsSync(), isFalse);
      await expectMovedOnNextLaunch();
    });

    test('after the marker, before the copy', () async {
      await SessionInstallMarker(directory: support).markSet();
      await expectMovedOnNextLaunch();
    });

    test('after the copy, before the old copy is removed', () async {
      LocalStorage dying(String key) => _UndeletablePlain(key);
      final first = await launch(legacyFactory: dying);
      expect(await first.accessToken(), _old);
      expect(vault.values, {_key: _old});
      expect(await plain(), _old, reason: 'two copies at this moment');
      // The next launch cannot remove it either: nothing is lost.
      expect(await (await launch(legacyFactory: dying)).accessToken(), _old);
      expect(await plain(), _old);
      expect(events, contains('legacy_cleanup_failed'));

      expect(await (await launch()).accessToken(), _old);
      expect(vault.values, {_key: _old});
      expect(await plain(), isNull, reason: 'removed by this very launch');
    });

    test(
      'after a refresh with the old copy still there: the newer one stays',
      () async {
        LocalStorage dying(String key) => _UndeletablePlain(key);
        await launch(legacyFactory: dying);
        final second = await launch(legacyFactory: _FrozenPlain.new);
        await second.persistSession(_new);
        expect(vault.values, {_key: _new});
        expect(await plain(), _old, reason: 'the older one is still there');

        final next = await launch();
        expect(await next.accessToken(), _new);
        expect(vault.values, {_key: _new});
        expect(await plain(), isNull);
      },
    );
  });

  group('re-install', () {
    test('a session left in the Keychain is deleted, not revived', () async {
      final before = await launch();
      await before.persistSession(_old);
      expect(vault.values, {_key: _old});

      // Deleting the app removes its files and preferences, not the Keychain.
      support.listSync().forEach((f) => f.deleteSync(recursive: true));
      SharedPreferences.setMockInitialValues({});

      final after = await launch();
      expect(await after.hasAccessToken(), isFalse);
      expect(await after.accessToken(), isNull);
      expect(vault.values, isEmpty);
    });

    test(
      'the Keychain refuses to delete: signed out, and purged later',
      () async {
        vault.values[_key] = _old;
        vault.failDelete = true;
        final after = await launch();
        expect(await after.hasAccessToken(), isFalse);

        vault.failDelete = false;
        final later = await launch();
        expect(await later.hasAccessToken(), isFalse);
        expect(vault.values, isEmpty);
      },
    );
  });

  group('sign-out', () {
    Future<void> expectSignedOutForGood() async {
      expect(vault.values, isEmpty);
      expect(await plain(), isNull);
      final next = await launch();
      expect(await next.hasAccessToken(), isFalse);
    }

    test('clears both stores after a normal move', () async {
      SharedPreferences.setMockInitialValues({_key: _old});
      final storage = await launch();
      await storage.removePersistedSession();
      await expectSignedOutForGood();
    });

    test(
      'clears both stores when an old copy is still in the plain store',
      () async {
        final storage = await launch();
        await storage.persistSession(_new);
        await (await SharedPreferences.getInstance()).setString(_key, _old);
        await storage.removePersistedSession();
        await expectSignedOutForGood();
      },
    );

    test('clears both stores while the plain store is the fallback', () async {
      SharedPreferences.setMockInitialValues({_key: _old});
      vault.failWrite = true;
      final storage = await launch();
      await storage.removePersistedSession();
      vault.failWrite = false;
      await expectSignedOutForGood();
    });

    test(
      'the vault refuses to delete: the session is not back next launch',
      () async {
        final storage = await launch();
        await storage.persistSession(_old);
        vault.failDelete = true;
        await expectLater(
          storage.removePersistedSession(),
          throwsA(isA<SessionStoreException>()),
        );

        vault.failDelete = false;
        final next = await launch();
        expect(await next.hasAccessToken(), isFalse);
        expect(vault.values, isEmpty);
      },
    );

    test('a new sign-in after such a failed delete is kept', () async {
      final storage = await launch();
      await storage.persistSession(_old);
      vault.failDelete = true;
      await expectLater(storage.removePersistedSession(), throwsA(anything));
      await storage.persistSession(_new);

      vault.failDelete = false;
      final next = await launch();
      expect(await next.accessToken(), _new);
    });

    test('a new sign-in that only reached the plain store is kept too, the '
        'undeleted record is not', () async {
      final storage = await launch();
      await storage.persistSession(_new); // later expiry than the next one
      vault
        ..failDelete = true
        ..failWrite = true;
      await expectLater(storage.removePersistedSession(), throwsA(anything));
      await storage.persistSession(_old);

      vault
        ..failDelete = false
        ..failWrite = false;
      final next = await launch();
      expect(await next.accessToken(), _old);
      expect(vault.values, {_key: _old});
    });

    test(
      'in a launch that could not decide: the stored session is cleared too',
      () async {
        SharedPreferences.setMockInitialValues({_key: _old});
        final storage = await launch(markerStore: _UnwritableMarker(support));
        expect(await storage.hasAccessToken(), isFalse);
        await storage.persistSession(_new);
        await storage.removePersistedSession();
        expect(await storage.hasAccessToken(), isFalse);
        await expectSignedOutForGood();
      },
    );

    test('in such a launch without a sign-in nothing is deleted', () async {
      SharedPreferences.setMockInitialValues({_key: _old});
      final storage = await launch(markerStore: _UnwritableMarker(support));
      await storage.removePersistedSession();
      expect(await plain(), _old);
      expect(await (await launch()).accessToken(), _old);
    });
  });

  group('no token in logs', () {
    test('every path prints fixed codes only', () async {
      final printed = <String>[];
      final original = debugPrint;
      debugPrint = (message, {wrapWidth}) => printed.add(message ?? '');
      addTearDown(() => debugPrint = original);

      Future<void> logged() async {
        final storage = (await createOstinatoSessionStorage(
          supabaseUrl: _url,
          secureStore: vault,
          marker: SessionInstallMarker(directory: support),
          secureStorePlatform: true,
          onEvent: logSessionStoreEvent,
        ))!;
        await storage.initialize();
        try {
          await storage.persistSession(_new);
          await storage.accessToken();
          await storage.removePersistedSession();
        } on SessionStoreException catch (error) {
          printed.add('$error');
        }
      }

      for (final fail in <void Function(bool)>[
        (on) => vault.failRead = on,
        (on) => vault.failWrite = on,
        (on) => vault.failDelete = on,
        (_) {},
      ]) {
        SharedPreferences.setMockInitialValues({_key: _old});
        vault.values[_key] = _old;
        fail(true);
        await logged();
        await SessionInstallMarker(directory: support).markSet();
        await logged();
        fail(false);
      }

      expect(printed, isNotEmpty);
      for (final line in printed) {
        expect(
          line,
          matches(
            RegExp(
              r'^(session_store: [a-z_]+|SessionStoreException\([a-z]+\))$',
            ),
          ),
        );
      }
    });
  });
}

/// The marker file of [directory], but writing it fails.
class _UnwritableMarker implements SessionInstallMarkerStore {
  _UnwritableMarker(Directory directory)
    : _file = SessionInstallMarker(directory: directory);

  final SessionInstallMarker _file;

  @override
  Future<bool> isSet() => _file.isSet();

  @override
  Future<bool> isSignedOut() => _file.isSignedOut();

  @override
  Future<void> markSet() async => throw const FileSystemException('disk');

  @override
  Future<void> markSignedOut() => markSet();

  @override
  Future<void> clear() => _file.clear();
}

/// The real plain store, but the process "dies" before its record is removed.
class _UndeletablePlain extends SharedPreferencesLocalStorage {
  _UndeletablePlain(String key) : super(persistSessionKey: key);

  @override
  Future<void> removePersistedSession() async => throw _Killed();
}

class _FrozenPlain extends _UndeletablePlain {
  _FrozenPlain(super.key);

  @override
  Future<void> persistSession(String persistSessionString) async =>
      throw _Killed();
}
