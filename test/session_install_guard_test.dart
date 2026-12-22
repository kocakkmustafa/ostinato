// OST-058: install marker + the three launch cases that decide whether the
// Keychain session store may be used, and what happens to a leftover Keychain
// session. Everything is an in-memory fake except the marker file test.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/session/session_install_guard.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show LocalStorage;

const _session = '{"access_token":"SENTINEL-SESSION-5d1c"}';

class _Mem extends LocalStorage {
  String? value;
  int removeCalls = 0;
  int initializeCalls = 0;
  Object? failInitialize;
  Object? failRead;
  Object? failRemove;

  @override
  Future<void> initialize() async {
    initializeCalls++;
    if (failInitialize != null) throw failInitialize!;
  }

  @override
  Future<bool> hasAccessToken() async {
    if (failRead != null) throw failRead!;
    return value != null;
  }

  @override
  Future<String?> accessToken() async => value;

  @override
  Future<void> persistSession(String s) async => value = s;

  @override
  Future<void> removePersistedSession() async {
    removeCalls++;
    if (failRemove != null) throw failRemove!;
    value = null;
  }
}

class _Marker implements SessionInstallMarkerStore {
  bool set = false;
  bool signedOut = false;
  int setCalls = 0;
  Object? failRead;
  Object? failSet;

  @override
  Future<bool> isSet() async {
    if (failRead != null) throw failRead!;
    return set;
  }

  @override
  Future<void> markSet() async {
    setCalls++;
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

void main() {
  late _Mem keychain;
  late _Mem legacy;
  late _Marker marker;
  late List<String> events;

  SessionInstallGuard guard() => SessionInstallGuard(
    vaultIsDurable: true,
    marker: marker,
    legacy: legacy,
    primary: keychain,
    onEvent: events.add,
  );

  setUp(() {
    keychain = _Mem();
    legacy = _Mem();
    marker = _Marker();
    events = <String>[];
  });

  group('marker present', () {
    test('nothing is touched', () async {
      marker.set = true;
      keychain.value = _session;
      expect(await guard().decide(), SessionStorageMode.keychain);
      expect(keychain.value, _session);
      expect(keychain.removeCalls, 0);
      expect(marker.setCalls, 0);
      expect(legacy.initializeCalls, 0);
    });
  });

  group('marker absent + old session in legacy = upgrade', () {
    test(
      'keep both, write the marker, allow the Keychain (migration follows)',
      () async {
        legacy.value = _session;
        keychain.value = null;
        expect(await guard().decide(), SessionStorageMode.keychain);
        expect(marker.set, isTrue);
        expect(
          legacy.value,
          _session,
        ); // the migration, not the guard, moves it
        expect(keychain.value, isNull);
      },
    );

    // Security review (OST-058): this build never ran before, so a Keychain
    // session found now is a leftover of a previous install, not this one's.
    test(
      'a leftover Keychain session is purged on upgrade, legacy is kept',
      () async {
        legacy.value = _session;
        keychain.value = '{"access_token":"SENTINEL-OLD-INSTALL"}';
        expect(await guard().decide(), SessionStorageMode.keychain);
        expect(keychain.value, isNull);
        expect(keychain.removeCalls, 1);
        expect(legacy.value, _session);
        expect(marker.set, isTrue);
        expect(events, contains('stale_keychain_session_removed'));
      },
    );

    test(
      'upgrade: Keychain purge fails: legacy only, NO marker, legacy kept',
      () async {
        legacy.value = _session;
        keychain.value = _session;
        keychain.failRemove = StateError('locked');
        expect(await guard().decide(), SessionStorageMode.legacyOnly);
        expect(marker.set, isFalse);
        expect(legacy.value, _session);
        expect(events, contains('keychain_purge_failed'));
      },
    );

    test(
      'upgrade: Keychain cannot initialize: legacy only, NO marker',
      () async {
        legacy.value = _session;
        keychain.failInitialize = StateError('no keychain');
        expect(await guard().decide(), SessionStorageMode.legacyOnly);
        expect(marker.set, isFalse);
        expect(legacy.value, _session);
        expect(events, contains('keychain_unavailable'));
      },
    );

    test('marker cannot be written: legacy only, session kept', () async {
      legacy.value = _session;
      marker.failSet = StateError('disk');
      expect(await guard().decide(), SessionStorageMode.legacyOnly);
      expect(legacy.value, _session);
      expect(events, contains('marker_write_failed'));
    });
  });

  group('marker absent + no legacy session = new or re-install', () {
    test(
      'a leftover Keychain session is deleted, then the marker is written',
      () async {
        keychain.value = _session;
        expect(await guard().decide(), SessionStorageMode.keychain);
        expect(keychain.value, isNull);
        expect(marker.set, isTrue);
        expect(events, contains('stale_keychain_session_removed'));
      },
    );

    test(
      'fresh install, nothing there: marker written, no event noise',
      () async {
        expect(await guard().decide(), SessionStorageMode.keychain);
        expect(marker.set, isTrue);
        expect(keychain.removeCalls, 1);
      },
    );

    test(
      'Keychain purge fails: legacy only, NO marker, retried next launch',
      () async {
        keychain.value = _session;
        keychain.failRemove = StateError('locked');
        expect(await guard().decide(), SessionStorageMode.legacyOnly);
        expect(marker.set, isFalse);
        expect(events, contains('keychain_purge_failed'));
      },
    );

    test('Keychain store cannot initialize: legacy only, NO marker', () async {
      keychain.failInitialize = StateError('no keychain');
      expect(await guard().decide(), SessionStorageMode.legacyOnly);
      expect(marker.set, isFalse);
      expect(events, contains('keychain_unavailable'));
    });

    test('marker write fails after the purge: legacy only', () async {
      marker.failSet = StateError('disk');
      expect(await guard().decide(), SessionStorageMode.legacyOnly);
      expect(events, contains('marker_write_failed'));
    });
  });

  group('uncertain legacy', () {
    test('legacy cannot initialize: legacy only, nothing deleted', () async {
      keychain.value = _session;
      legacy.failInitialize = StateError('prefs down');
      expect(await guard().decide(), SessionStorageMode.legacyOnly);
      expect(keychain.value, _session);
      expect(marker.set, isFalse);
      expect(events, contains('legacy_unavailable'));
    });

    test('legacy read fails: legacy only, nothing deleted', () async {
      keychain.value = _session;
      legacy.failRead = StateError('prefs down');
      expect(await guard().decide(), SessionStorageMode.legacyOnly);
      expect(keychain.value, _session);
      expect(marker.set, isFalse);
      expect(events, contains('legacy_read_failed'));
    });

    test('marker unreadable: legacy only, nothing deleted', () async {
      keychain.value = _session;
      marker.failRead = StateError('disk');
      expect(await guard().decide(), SessionStorageMode.legacyOnly);
      expect(keychain.value, _session);
      expect(events, contains('marker_read_failed'));
    });

    test(
      'marker unreadable: an existing Keychain session stays untouched',
      () async {
        keychain.value = _session;
        legacy.value = _session;
        marker.failRead = StateError('disk');
        final mode = await guard().decide();
        expect(mode, SessionStorageMode.legacyOnly);
        expect(keychain.value, _session);
        expect(keychain.removeCalls, 0);
      },
    );
  });

  test('events are fixed codes, never a session value', () async {
    keychain.value = _session;
    keychain.failRemove = StateError('x $_session');
    await guard().decide();
    for (final e in events) {
      expect(e, matches(RegExp(r'^[a-z_]+$')));
    }
  });

  test('a throwing onEvent callback does not change the decision', () async {
    keychain.value = _session;
    final g = SessionInstallGuard(
      vaultIsDurable: true,
      marker: marker,
      legacy: legacy,
      primary: keychain,
      onEvent: (_) => throw StateError('host callback'),
    );
    expect(await g.decide(), SessionStorageMode.keychain);
    expect(keychain.value, isNull);
  });

  group('SessionInstallMarker (file)', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('ost058_marker'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('absent, then set, then still set for a new instance', () async {
      final a = SessionInstallMarker(directory: dir);
      expect(await a.isSet(), isFalse);
      await a.markSet();
      expect(await a.isSet(), isTrue);
      expect(await SessionInstallMarker(directory: dir).isSet(), isTrue);
    });

    test('setting twice is fine and the file holds no personal data', () async {
      final m = SessionInstallMarker(directory: dir);
      await m.markSet();
      await m.markSet();
      final files = dir.listSync().whereType<File>().toList();
      expect(files, hasLength(1));
      expect(files.single.readAsStringSync(), '{"schemaVersion":1}');
    });

    test('a missing parent directory is created', () async {
      final nested = Directory('${dir.path}/a/b');
      await SessionInstallMarker(directory: nested).markSet();
      expect(await SessionInstallMarker(directory: nested).isSet(), isTrue);
    });
  });
}
