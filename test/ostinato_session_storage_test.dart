// OST-058: the launch-time choice of the Supabase session store, end to end
// with Core's real MotionMigratingSessionStorage and in-memory fakes (no
// device). Sentinel session values must never appear in any event code.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:motion_account/motion_account.dart'
    show
        MotionMigratingSessionStorage,
        MotionSessionMigrationOutcome,
        MotionSignOutNote;
import 'package:ostinato/app/session/ostinato_session_storage.dart';
import 'package:ostinato/app/session/session_install_guard.dart';
import 'package:ostinato/app/session/session_secure_store.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show LocalStorage;

const _url = 'https://abcd1234.supabase.co';
const _key = 'sb-abcd1234-auth-token'; // Supabase's default key for that URL
const _session =
    '{"access_token":"SENTINEL-AAA","refresh_token":"SENTINEL-RRR","expires_at":2000}';
const _leftover =
    '{"access_token":"SENTINEL-OLD","refresh_token":"SENTINEL-OLDR","expires_at":1000}';

class _Secure implements SessionSecureStore {
  final Map<String, String> values = {};
  Object? failWrite;

  /// While set, a write waits for it before it changes anything.
  Completer<void>? hold;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    if (failWrite != null) throw failWrite!;
    await hold?.future;
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async => values.remove(key);
}

class _Legacy extends LocalStorage {
  _Legacy(this.key, [this.value]);
  final String key;
  String? value;

  @override
  Future<void> initialize() async {}
  @override
  Future<bool> hasAccessToken() async => value != null;
  @override
  Future<String?> accessToken() async => value;
  @override
  Future<void> persistSession(String s) async => value = s;
  @override
  Future<void> removePersistedSession() async => value = null;
}

class _Marker implements SessionInstallMarkerStore {
  bool set = false;
  bool signedOut = false;
  Object? failSet;

  @override
  Future<bool> isSet() async => set;

  @override
  Future<void> markSet() async {
    if (failSet != null) throw failSet!;
    set = true;
    signedOut = false;
  }

  @override
  Future<bool> isSignedOut() async => signedOut;

  @override
  Future<void> markSignedOut() async {
    if (failSet != null) throw failSet!;
    set = false;
    signedOut = true;
  }

  @override
  Future<void> clear() async => set = signedOut = false;
}

/// The first note reaches the disk only when the test says so.
class _SlowFirstNote extends _Marker {
  final landed = Completer<void>();
  int notes = 0;

  @override
  Future<void> markSignedOut() async {
    if (++notes == 1) await landed.future;
    await super.markSignedOut();
  }
}

class _ThrowingMarker extends _Marker {
  @override
  Future<bool> isSet() async => throw StateError('unreadable');
}

void main() {
  late _Secure secure;
  late _Marker marker;
  late _Legacy legacy;
  late List<String> events;
  late String? seenKey;

  Future<LocalStorage?> choose({bool platform = true, String url = _url}) =>
      createOstinatoSessionStorage(
        supabaseUrl: url,
        secureStore: secure,
        marker: marker,
        secureStorePlatform: platform,
        legacyFactory: (key) {
          seenKey = key;
          legacy = _Legacy(key, legacy.value);
          return legacy;
        },
        onEvent: events.add,
      );

  setUp(() {
    secure = _Secure();
    marker = _Marker();
    legacy = _Legacy(_key);
    events = <String>[];
    seenKey = null;
  });

  test(
    'platform without a secure store: Supabase default, nothing touched',
    () async {
      legacy.value = _session;
      expect(await choose(platform: false), isNull);
      expect(marker.set, isFalse);
      expect(seenKey, isNull);
      expect(legacy.value, _session);
    },
  );

  test('empty Supabase URL: Supabase default', () async {
    expect(await choose(url: ''), isNull);
    expect(marker.set, isFalse);
  });

  test('upgrade: session moves to the secure store under the Supabase key, '
      'the second launch removes the old copy', () async {
    legacy.value = _session;
    final storage = await choose();
    expect(storage, isA<MotionMigratingSessionStorage>());
    expect(seenKey, _key);
    await storage!.initialize();

    expect(secure.values, {_key: _session});
    expect(legacy.value, _session, reason: 'kept until the next launch');
    expect(marker.set, isTrue);
    expect(await storage.accessToken(), _session);

    // Second launch.
    final second = await choose();
    await second!.initialize();
    expect(secure.values, {_key: _session});
    expect(legacy.value, isNull);
    expect(
      (second as MotionMigratingSessionStorage).outcome,
      MotionSessionMigrationOutcome.alreadyMigrated,
    );
  });

  test(
    'new or re-install: the previous install\'s Keychain session is gone',
    () async {
      secure.values[_key] = _leftover;
      final storage = await choose();
      expect(storage, isNotNull);
      await storage!.initialize();

      expect(secure.values, isEmpty);
      expect(marker.set, isTrue);
      expect(await storage.hasAccessToken(), isFalse);
      expect(events, contains('stale_keychain_session_removed'));
    },
  );

  test(
    'a person signing in after a re-install keeps the new session',
    () async {
      secure.values[_key] = _leftover;
      final storage = (await choose())!;
      await storage.initialize();
      await storage.persistSession(_session);

      final next = (await choose())!; // next launch: marker present
      await next.initialize();
      expect(await next.accessToken(), _session);
    },
  );

  test(
    'migration interrupted (secure write fails): the session is NOT lost',
    () async {
      legacy.value = _session;
      secure.failWrite = StateError('platform said SENTINEL-AAA');
      final storage = await choose();
      await storage!.initialize();

      expect(
        (storage as MotionMigratingSessionStorage).outcome,
        MotionSessionMigrationOutcome.fellBackToLegacy,
      );
      expect(legacy.value, _session); // still there
      expect(await storage.accessToken(), _session); // and still served
      expect(secure.values, isEmpty);
    },
  );

  test(
    'marker cannot be written: not the Supabase default, session untouched',
    () async {
      legacy.value = _session;
      marker.failSet = StateError('disk');
      expect(await choose(), isNotNull);
      expect(legacy.value, _session);
      expect(secure.values, isEmpty);
    },
  );

  test('YENİ-16: doubt never falls back to the plain SDK store; a session '
      'written in that launch reaches no plain store', () async {
    legacy.value = _session;
    marker.failSet = StateError('disk');
    final storage = await choose();
    // Null would hand Supabase its own SharedPreferences store.
    expect(storage, isNotNull);
    await storage!.initialize();
    await storage.persistSession(_leftover);

    expect(legacy.value, _session); // plain store: neither read nor written
    expect(secure.values, isEmpty); // and the vault is not trusted either
    expect(events, contains('marker_write_failed'));
  });

  test('YENİ-16: unreadable marker also yields a non-plain store', () async {
    marker = _ThrowingMarker();
    final storage = await choose();
    expect(storage, isNotNull);
    await storage!.initialize();
    expect(await storage.hasAccessToken(), isFalse);
    await storage.persistSession(_session);
    expect(legacy.value, isNull);
    expect(await storage.hasAccessToken(), isTrue);
    expect(await storage.accessToken(), _session);
    await storage.removePersistedSession();
    expect(await storage.hasAccessToken(), isFalse);
    expect(await storage.accessToken(), isNull);
  });

  test('a note is left at once in a launch in doubt, but only when somebody '
      'was signed in there', () async {
    marker = _ThrowingMarker()..set = true;
    final storage = (await choose())!;
    final note = storage as MotionSignOutNote;
    await storage.initialize();
    await note.noteSignedOut();
    expect(marker.signedOut, isFalse, reason: 'nobody signed in here');
    await storage.persistSession(_session);
    await note.noteSignedOut();
    expect(marker.signedOut, isTrue);
    expect(await storage.accessToken(), _session, reason: 'removed later');
    await storage.removePersistedSession();
    expect(await storage.accessToken(), isNull);
    expect(marker.signedOut, isTrue);
  });

  test('a slow note never lands after a newer sign-in', () async {
    final slow = _SlowFirstNote()..set = true;
    marker = slow;
    final storage = (await choose())!;
    await storage.initialize();
    await storage.persistSession(_leftover);
    final note = (storage as MotionSignOutNote).noteSignedOut();
    final removal = storage.removePersistedSession();
    final signIn = storage.persistSession(_session);
    await pumpEventQueue();
    slow.landed.complete();
    await Future.wait([note, removal, signIn]);
    expect(marker.signedOut, isFalse);
    expect(marker.set, isTrue);
    expect(secure.values[_key], _session);
  });

  test('a sign-in still being stored does not lift a newer note', () async {
    marker.set = true;
    final storage = (await choose())!;
    await storage.initialize();
    await storage.persistSession(_leftover);
    await storage.removePersistedSession();
    final held = secure.hold = Completer<void>();
    final signIn = storage.persistSession(_session);
    await pumpEventQueue();
    await (storage as MotionSignOutNote).noteSignedOut();
    held.complete();
    await signIn;
    // The process may end here, before the removal.
    expect(marker.signedOut, isTrue);
    expect(marker.set, isFalse);
  });

  test('a second note that fails does not cost the first', () async {
    marker.set = true;
    final storage = (await choose())!;
    await storage.initialize();
    await storage.persistSession(_session);
    await (storage as MotionSignOutNote).noteSignedOut();
    marker.failSet = StateError('disk');
    await storage.removePersistedSession();
    expect(marker.signedOut, isTrue);
    expect(secure.values, isEmpty);
    expect(events, isNot(contains('signed_out_note_failed')));
  });

  test('events never carry a session value', () async {
    legacy.value = _session;
    secure.failWrite = StateError('platform said SENTINEL-AAA');
    await (await choose())!.initialize();
    expect(events, isNotEmpty);
    for (final e in events) {
      expect(e, matches(RegExp(r'^[a-z_]+$')));
    }
  });
}
