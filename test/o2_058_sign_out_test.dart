// O2-058-T2: a signed-out session never comes back, and the next sign-in is
// kept. Every store has a memory and a disk here, as on a phone: a launch reads
// the disk only. The plain store is the app's real one on the real plugin; its
// platform side, the vault and the process end are fakes.
import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/session/ostinato_session_storage.dart';
import 'package:ostinato/app/session/session_install_guard.dart';
import 'package:ostinato/app/session/session_secure_store.dart';
// The plain store of supabase_flutter; tests only, no new package.
// ignore: depend_on_referenced_packages
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show LocalStorage;

const _url = 'https://abcd1234.supabase.co';
const _key = 'sb-abcd1234-auth-token';

/// The first person has the LATER expiry: nothing may be decided by it.
const _first = '{"access_token":"SENTINEL-A","expires_at":9000}';
const _second = '{"access_token":"SENTINEL-B","expires_at":3000}';
const _secondRefreshed = '{"access_token":"SENTINEL-B2","expires_at":3500}';

/// The process is gone. Not one of the errors a store reports.
class _Dead extends Error {}

/// One process. [stepsLeft] store changes still happen, then it is gone and
/// nothing it does reaches a store any more.
class _Process {
  int? stepsLeft;
  bool died = false;

  void step() {
    final left = stepsLeft;
    if (left == null) return;
    if (left <= 0) {
      died = true;
      throw _Dead();
    }
    stepsLeft = left - 1;
  }
}

/// Set: every platform call takes a random while, in order per store.
Random? _pace;

Future<void> _dawdle() async {
  for (var i = _pace?.nextInt(6) ?? 0; i > 0; i--) {
    await Future<void>.delayed(Duration.zero);
  }
}

/// A platform channel answers calls in the order they were made.
class _Channel {
  Future<void> _last = Future.value();

  Future<T> call<T>(Future<T> Function() action) {
    if (_pace == null) return action();
    final result = _last.then((_) => _dawdle()).then((_) => action());
    _last = result.then((_) {}, onError: (_) {});
    return result;
  }
}

/// The vault behind its platform channel.
class _VaultChannel implements SessionSecureStore {
  _VaultChannel(this.vault);

  final _Vault vault;
  final _channel = _Channel();

  @override
  Future<String?> read(String key) => _channel(() => vault.read(key));
  @override
  Future<void> write(String key, String value) =>
      _channel(() => vault.write(key, value));
  @override
  Future<void> delete(String key) => _channel(() => vault.delete(key));
}

class _Vault implements SessionSecureStore {
  _Process process = _Process();
  Map<String, String> memory = {};
  Map<String, String> disk = {};
  bool failRead = false;
  bool failWrite = false;
  bool failDelete = false;
  Completer<void>? holdWrite;
  Completer<void>? holdRead;

  /// The platform answers before the change is on disk.
  bool late = false;

  @override
  Future<String?> read(String key) async {
    await holdRead?.future;
    if (failRead) throw StateError('host text SENTINEL');
    return memory[key];
  }

  @override
  Future<void> write(String key, String value) async {
    process.step();
    await holdWrite?.future;
    if (failWrite) throw StateError('host text SENTINEL');
    memory[key] = value;
    if (!late) disk = {...memory};
  }

  @override
  Future<void> delete(String key) async {
    process.step();
    if (failDelete) throw StateError('host text SENTINEL');
    memory.remove(key);
    if (!late) disk = {...memory};
  }
}

/// The platform side of the plain store: its disk.
class _PlainDisk extends InMemorySharedPreferencesStore {
  _PlainDisk() : super.empty();

  final _channel = _Channel();

  _Process process = _Process();
  bool falseOnWrite = false;
  bool falseOnDelete = false;
  bool throwOnDelete = false;

  @override
  Future<bool> setValue(String valueType, String key, Object value) =>
      _channel(() async {
        process.step();
        if (falseOnWrite) return false;
        return super.setValue(valueType, key, value);
      });

  @override
  Future<bool> remove(String key) => _channel(() async {
    process.step();
    if (throwOnDelete) throw StateError('host text SENTINEL');
    if (falseOnDelete) return false;
    return super.remove(key);
  });

  Future<String?> record() async =>
      (await getAll())['flutter.$_key'] as String?;
}

class _Marker implements SessionPlainMarkerStore {
  _Marker(this.process, this.file);

  final _Process process;
  final SessionInstallMarker file;
  bool failWrite = false;
  bool failClear = false;
  Completer<void>? holdNote;
  Completer<void>? holdSettle;
  bool settling = false;

  void _change(bool fail) {
    process.step();
    if (fail) throw const FileSystemException('disk');
  }

  Future<void> _settle() async {
    settling = true;
    await holdSettle?.future;
    await _dawdle();
  }

  @override
  Future<bool> isSet() => file.isSet();
  @override
  Future<bool> isSignedOut() => file.isSignedOut();
  @override
  Future<void> markSet() async {
    await _settle();
    _change(failWrite);
    await file.markSet();
  }

  @override
  Future<void> markSignedOut() async {
    await holdNote?.future;
    await _dawdle();
    _change(failWrite);
    await file.markSignedOut();
  }

  @override
  Future<bool> isPlain() => file.isPlain();
  @override
  Future<void> markPlain() async {
    await _settle();
    _change(failWrite);
    await file.markPlain();
  }

  @override
  Future<void> clear() async {
    await _settle();
    _change(failClear);
    await file.clear();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory support;
  late _Vault vault;
  late _PlainDisk plain;
  late _Marker marker;
  late _Process process;
  late List<String> events;
  late bool durable;

  /// Ends the running process and starts the app again.
  Future<LocalStorage> launch() async {
    process = _Process();
    vault
      ..process = process
      ..memory = {...vault.disk};
    plain.process = process;
    SharedPreferences.resetStatic();
    SharedPreferencesStorePlatform.instance = plain;
    marker = _Marker(process, SessionInstallMarker(directory: support));
    final storage = (await createOstinatoSessionStorage(
      supabaseUrl: _url,
      secureStore: _VaultChannel(vault),
      marker: marker,
      secureStorePlatform: true,
      vaultIsDurable: durable,
      onEvent: events.add,
    ))!;
    await storage.initialize();
    return storage;
  }

  /// Supabase logs a store error and goes on. Any other error fails the test.
  Future<void> quietly(Future<void> Function() action) async {
    try {
      await action();
    } on SessionStoreException {
      return;
    }
  }

  void healthy() {
    vault
      ..failRead = false
      ..failWrite = false
      ..failDelete = false
      ..late = false;
    plain
      ..falseOnWrite = false
      ..falseOnDelete = false
      ..throwOnDelete = false;
  }

  Future<void> expectNobody([String? reason]) async {
    for (var i = 0; i < 2; i++) {
      final next = await launch();
      expect(await next.hasAccessToken(), isFalse, reason: reason);
      expect(await next.accessToken(), isNull, reason: reason);
    }
  }

  void reset() {
    final directory = Directory.systemTemp.createTempSync('o2058t2');
    addTearDown(() => directory.deleteSync(recursive: true));
    support = directory;
    vault = _Vault();
    plain = _PlainDisk();
    events = <String>[];
    durable = false;
  }

  setUp(reset);

  /// The first person is signed in. [moved] leaves both copies in place, as in
  /// the launch in which the session of 1.0.2 / 1.0.3 is moved.
  Future<LocalStorage> signedIn({required bool moved}) async {
    if (moved) {
      await plain.setValue('String', 'flutter.$_key', _first);
      final storage = await launch();
      expect(await plain.record(), _first);
      expect(vault.disk, {_key: _first});
      return storage;
    }
    final storage = await launch();
    await storage.persistSession(_first);
    return storage;
  }

  final faults = <String, void Function()>{
    'no fault': () {},
    'the vault refuses to delete': () => vault.failDelete = true,
    'the plain store answers a delete with false': () =>
        plain.falseOnDelete = true,
    'the plain store throws on a delete': () => plain.throwOnDelete = true,
    'both deletes fail': () {
      vault.failDelete = true;
      plain.falseOnDelete = true;
    },
    'the vault delete is not on disk yet': () => vault.late = true,
    'late vault, failed plain delete': () {
      vault.late = true;
      plain.falseOnDelete = true;
    },
  };

  for (final moved in [false, true]) {
    final start = moved ? 'both copies there' : 'vault only';
    for (final MapEntry(key: name, value: apply) in faults.entries) {
      group('$start, $name:', () {
        test('signed out for good after every step', () async {
          var steps = 0;
          for (var kill = 0; ; kill++) {
            reset();
            final storage = await signedIn(moved: moved);
            apply();
            process.stepsLeft = kill;
            await quietly(storage.removePersistedSession);
            final complete = !process.died;
            healthy();
            if (kill == 0) {
              // Nothing happened at all: the person never signed out.
              expect(await (await launch()).accessToken(), _first);
              continue;
            }
            await expectNobody('ended after step $kill');
            expect(vault.disk, isEmpty, reason: 'ended after step $kill');
            expect(await plain.record(), isNull);
            steps = kill;
            if (complete) break;
          }
          expect(steps, 3, reason: 'note, vault, plain');
        });

        test('the same fault is still there at the next launch', () async {
          final storage = await signedIn(moved: moved);
          apply();
          await quietly(storage.removePersistedSession);
          await expectNobody();
          healthy();
          await expectNobody();
          expect(vault.disk, isEmpty);
          expect(await plain.record(), isNull);
        });

        test('the next sign-in works at once and is kept', () async {
          final storage = await signedIn(moved: moved);
          apply();
          await quietly(storage.removePersistedSession);
          healthy();
          await storage.persistSession(_second);
          expect(await storage.accessToken(), _second);
          for (var i = 0; i < 2; i++) {
            expect(await (await launch()).accessToken(), _second);
          }
          expect(await marker.isSet(), isTrue);
          expect(await plain.record(), isNull);
        });

        test('the vault never gets the next sign-in to its disk: it is kept '
            'and nothing older is shown', () async {
          for (var kill = 0; ; kill++) {
            reset();
            final storage = await signedIn(moved: moved);
            apply();
            await quietly(storage.removePersistedSession);
            healthy();
            vault.late = true;
            process.stepsLeft = kill;
            await quietly(() => storage.persistSession(_second));
            final complete = !process.died;
            for (var i = 0; i < 3; i++) {
              final next = await launch();
              expect(
                await next.accessToken(),
                complete ? _second : isNull,
                reason: 'ended after step $kill, launch $i',
              );
            }
            if (!complete) continue;
            healthy();
            for (var i = 0; i < 3; i++) {
              expect(await (await launch()).accessToken(), _second);
            }
            expect(await marker.isSet(), isTrue);
            expect(await plain.record(), isNull);
            break;
          }
        });

        test('a vault that is on disk at once: signed out for good, the next '
            'sign-in stays out of the plain store', () async {
          for (var kill = 0; ; kill++) {
            reset();
            durable = true;
            final storage = await signedIn(moved: moved);
            apply();
            vault.late = false;
            await quietly(storage.removePersistedSession);
            // Core replaces a copy it could not delete.
            final copyLeft = plain.falseOnDelete || plain.throwOnDelete;
            healthy();
            process.stepsLeft = kill;
            await quietly(() => storage.persistSession(_second));
            if (process.died) {
              await expectNobody('ended after step $kill');
              continue;
            }
            expect(await marker.isSet(), isTrue);
            if (!copyLeft) expect(await plain.record(), isNull);
            expect(await (await launch()).accessToken(), _second);
            break;
          }
        });

        test('the end of the process during the next sign-in never shows the '
            'first person', () async {
          for (var kill = 0; ; kill++) {
            reset();
            final storage = await signedIn(moved: moved);
            apply();
            await quietly(storage.removePersistedSession);
            healthy();
            process.stepsLeft = kill;
            await quietly(() => storage.persistSession(_second));
            final complete = !process.died;
            for (var i = 0; i < 2; i++) {
              expect(
                await (await launch()).accessToken(),
                complete ? _second : isNull,
                reason: 'ended after step $kill',
              );
            }
            if (complete) {
              expect(kill, greaterThanOrEqualTo(2), reason: 'vault, marker');
              break;
            }
          }
        });
      });
    }
  }

  String recordOf(String person, [int turn = 1]) =>
      '{"access_token":"T-$person$turn","expires_at":${9000 - turn},'
      '"user":{"id":"$person"}}';

  final writeFaults = <String, void Function()>{
    ...faults,
    'the vault takes nothing': () => vault.failWrite = vault.failDelete = true,
    'the plain store takes nothing': () =>
        plain.falseOnWrite = plain.falseOnDelete = true,
    'no store takes anything': () {
      vault.failWrite = vault.failDelete = true;
      plain.falseOnWrite = plain.falseOnDelete = true;
    },
    'the vault cannot be read': () => vault.failRead = true,
  };

  for (final MapEntry(key: name, value: apply) in writeFaults.entries) {
    for (final onDisk in [true, false]) {
      final kind = onDisk ? 'iOS' : 'Android';
      test('restore order, next person, $name, $kind', () async {
        for (var kill = 0; ; kill++) {
          reset();
          durable = onDisk;
          await (await launch()).persistSession(recordOf('a'));
          await launch();
          final storage = await launch();
          expect(await storage.accessToken(), recordOf('a'));
          expect(await marker.isSet(), isTrue);
          apply();
          if (onDisk) vault.late = false; // By its definition.
          process.stepsLeft = kill;
          await quietly(() => storage.persistSession(recordOf('b')));
          final complete = !process.died;
          healthy();
          for (var i = 0; i < 3; i++) {
            final opened = await (await launch()).accessToken();
            expect(
              opened,
              kill == 0
                  ? recordOf('a')
                  : complete && name == 'no fault'
                  ? recordOf('b')
                  : anyOf(isNull, recordOf('b')),
              reason: 'ended after step $kill, launch $i',
            );
          }
          if (complete) break;
        }
      });

      test('restore order, same person, $name, $kind', () async {
        for (var kill = 0; ; kill++) {
          reset();
          durable = onDisk;
          await (await launch()).persistSession(recordOf('a'));
          await launch();
          final storage = await launch();
          expect(await storage.accessToken(), recordOf('a'));
          apply();
          if (onDisk) vault.late = false; // By its definition.
          process.stepsLeft = kill;
          await quietly(() => storage.persistSession(recordOf('a', 2)));
          final complete = !process.died;
          healthy();
          for (var i = 0; i < 2; i++) {
            expect(
              await (await launch()).accessToken(),
              contains('"id":"a"'),
              reason: 'ended after step $kill, launch $i',
            );
          }
          if (complete) break;
        }
      });
    }
  }

  for (final onDisk in [true, false]) {
    final kind = onDisk ? 'iOS' : 'Android';

    test('restore order, two changes of account in a slow store, '
        '$kind', () async {
      durable = onDisk;
      await (await launch()).persistSession(recordOf('a'));
      await launch();
      final storage = await launch();
      await storage.accessToken();
      final hold = vault.holdRead = Completer<void>();
      final first = quietly(() => storage.persistSession(recordOf('b')));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final second = quietly(() => storage.persistSession(recordOf('a', 2)));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      vault.holdRead = null;
      hold.complete();
      await Future.wait([first, second]);
      for (var i = 0; i < 2; i++) {
        expect(await (await launch()).accessToken(), recordOf('a', 2));
      }
    });

    test('restore order, a change of account before the marker is settled, '
        '$kind', () async {
      for (final signOutFirst in [true, false]) {
        for (final apply in writeFaults.values) {
          reset();
          durable = onDisk;
          await (await launch()).persistSession(recordOf('a'));
          await launch();
          final storage = await launch();
          await storage.accessToken();
          if (signOutFirst) await storage.removePersistedSession();
          await storage.persistSession(recordOf('b'));
          apply();
          if (onDisk) vault.late = false; // By its definition.
          await quietly(() => storage.persistSession(recordOf('a', 2)));
          healthy();
          for (var i = 0; i < 2; i++) {
            expect(
              await (await launch()).accessToken(),
              anyOf(isNull, recordOf('a', 2)),
            );
          }
        }
      }
    });

    test('restore order, the note does not wait for a slow store, '
        '$kind', () async {
      durable = onDisk;
      await (await launch()).persistSession(recordOf('a'));
      await launch();
      final storage = await launch();
      await storage.accessToken();
      final hold = vault.holdRead = vault.holdWrite = Completer<void>();
      final change = quietly(() => storage.persistSession(recordOf('b')));
      // The store is held until below, so waiting cannot hide a late note.
      for (var i = 0; i < 400 && !await marker.isSignedOut(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(await marker.isSignedOut(), isTrue);
      vault.holdRead = vault.holdWrite = null;
      hold.complete();
      await change;
      expect(await (await launch()).accessToken(), recordOf('b'));
    });
  }

  test('changes of account that overlap in any order: the last one or '
      'nobody', () async {
    addTearDown(() => _pace = null);
    for (var seed = 0; seed < 300; seed++) {
      reset();
      final random = Random(seed);
      durable = random.nextBool();
      await (await launch()).persistSession(recordOf('a'));
      await launch();
      final storage = await launch();
      await storage.accessToken();
      final faulty = random.nextBool();
      if (faulty) {
        vault
          ..failDelete = random.nextBool()
          ..failWrite = random.nextBool()
          ..failRead = random.nextInt(4) == 0;
        plain
          ..falseOnDelete = random.nextBool()
          ..falseOnWrite = random.nextBool();
      }
      _pace = random;
      final log = <String>['a1'];
      final running = <Future<void>>[];
      for (var i = 2; i < 4 + random.nextInt(4); i++) {
        await _dawdle();
        final person = 'abc'[random.nextInt(3)];
        log.add('$person$i');
        running.add(quietly(() => storage.persistSession(recordOf(person, i))));
      }
      await Future.wait(running);
      _pace = null;
      healthy();
      final opened = await (await launch()).accessToken();
      final last = recordOf(log.last[0], int.parse(log.last.substring(1)));
      if (!faulty) {
        expect(opened, last, reason: 'seed $seed: $log');
      } else if (opened != null) {
        // The same person's older record is no harm.
        expect(
          opened,
          contains('"id":"${log.last[0]}"'),
          reason: 'seed $seed: $log',
        );
      }
    }
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('two records of the next person right after each other: the last one '
      'is kept', () async {
    for (final onDisk in [true, false]) {
      reset();
      durable = onDisk;
      await (await launch()).persistSession(recordOf('a'));
      await launch();
      final storage = await launch();
      await storage.accessToken();
      await Future.wait([
        storage.persistSession(recordOf('b')),
        storage.persistSession(recordOf('b', 2)),
      ]);
      expect(await (await launch()).accessToken(), recordOf('b', 2));
    }
  });

  test('the discarding launch ends before its delete is on disk: the next one '
      'discards again', () async {
    final storage = await signedIn(moved: true);
    vault.failDelete = true;
    plain.falseOnDelete = true;
    await quietly(storage.removePersistedSession);
    healthy();
    vault.late = true;
    expect(await (await launch()).hasAccessToken(), isFalse);
    expect(vault.disk, {_key: _first});
    vault.late = false;
    await expectNobody();
    expect(vault.disk, isEmpty);
    expect(await marker.isSet(), isTrue);
  });

  test('a sign-in in the launch that discarded is kept', () async {
    final storage = await signedIn(moved: true);
    vault.failDelete = true;
    await quietly(storage.removePersistedSession);
    healthy();
    final next = await launch();
    expect(await next.hasAccessToken(), isFalse);
    expect(await marker.isSet(), isFalse);
    await next.persistSession(_second);
    expect(await marker.isSet(), isFalse, reason: 'the next launch decides');
    expect(await (await launch()).accessToken(), _second);
    expect(await marker.isSet(), isTrue);
  });

  test('a sign-in that only the plain store took is moved, the undeleted '
      'vault record is not used', () async {
    final storage = await signedIn(moved: false);
    vault
      ..failDelete = true
      ..failWrite = true;
    await quietly(storage.removePersistedSession);
    await storage.persistSession(_second);
    expect(await marker.isSet(), isFalse);
    expect(await marker.isSignedOut(), isFalse);
    healthy();
    expect(await (await launch()).accessToken(), _second);
    expect(vault.disk, {_key: _second});
  });

  test('the plain store keeps failing: the run works, the note stays until a '
      'refresh settles it', () async {
    final storage = await signedIn(moved: true);
    plain
      ..falseOnDelete = true
      ..falseOnWrite = true;
    await quietly(storage.removePersistedSession);
    await storage.persistSession(_second);
    expect(await storage.accessToken(), _second);
    expect(await marker.isSignedOut(), isTrue);
    healthy();
    await storage.persistSession(_secondRefreshed);
    expect(await marker.isSignedOut(), isFalse);
    expect(await (await launch()).accessToken(), _secondRefreshed);
    expect(await marker.isSet(), isTrue);
  });

  test(
    'the note cannot be written: the vault is purged all the same',
    () async {
      final storage = await signedIn(moved: false);
      marker.failWrite = true;
      vault.failDelete = true;
      await quietly(storage.removePersistedSession);
      expect(events, contains('signed_out_note_failed'));
      healthy();
      await expectNobody();
    },
  );

  test('no marker and a late vault: every launch looks again, the newer '
      'session is served', () async {
    final storage = await signedIn(moved: false);
    vault
      ..failDelete = true
      ..failWrite = true;
    await quietly(storage.removePersistedSession);
    await storage.persistSession(_second);
    healthy();
    vault.late = true;
    for (var i = 0; i < 3; i++) {
      final next = await launch();
      expect(await next.accessToken(), _second);
      expect(await marker.isSet(), isFalse);
    }
    healthy();
    for (var i = 0; i < 3; i++) {
      expect(await (await launch()).accessToken(), _second);
    }
    expect(await marker.isSet(), isTrue);
    expect(await plain.record(), isNull);
  });

  test('no note, no marker and a late vault: nobody is signed in', () async {
    final storage = await signedIn(moved: false);
    marker.failWrite = true;
    vault.failDelete = true;
    await quietly(storage.removePersistedSession);
    healthy();
    vault.late = true;
    await expectNobody();
    healthy();
    await expectNobody();
    expect(vault.disk, isEmpty);
  });

  test(
    'a refresh in a launch that looks again is the one that is kept',
    () async {
      final storage = await signedIn(moved: false);
      vault.failDelete = true;
      await quietly(storage.removePersistedSession);
      healthy();
      vault.late = true;
      await storage.persistSession(_second);
      final next = await launch();
      await next.persistSession(_secondRefreshed);
      healthy();
      for (var i = 0; i < 3; i++) {
        expect(await (await launch()).accessToken(), _secondRefreshed);
      }
    },
  );

  for (final volatile in [false, true]) {
    final where = volatile ? 'in memory only' : 'normal launch';
    test('no room for a new file, and a delete fails ($where): nobody is '
        'signed in', () async {
      var storage = await signedIn(moved: true);
      if (volatile) {
        // An unreadable vault on top of an undecided marker.
        await marker.clear();
        vault.failRead = true;
        storage = await launch();
        await storage.persistSession(_second);
        await SessionInstallMarker(directory: support).markSet();
        vault.failRead = false;
      }
      // The temporary file cannot be created, the marker itself is writable.
      final blocked = Directory(
        '${support.path}/ostinato.session_install.v1.json.tmp',
      )..createSync();
      plain.falseOnDelete = true;
      await quietly(storage.removePersistedSession);
      expect(await marker.isSignedOut(), isTrue);
      blocked.deleteSync();
      healthy();
      await expectNobody();
    });
  }

  test('memory only: the note is tried again after a failed delete', () async {
    await signedIn(moved: true);
    await marker.clear();
    vault.failRead = true;
    final storage = await launch();
    await storage.persistSession(_second);
    marker.failWrite = true;
    plain.falseOnDelete = true;
    final signOut = storage.removePersistedSession();
    while (!events.contains('signed_out_note_failed')) {
      await Future<void>.delayed(Duration.zero);
    }
    marker.failWrite = false;
    await signOut;
    healthy();
    await expectNobody();
  });

  test('a second sign-out while the marker is being settled', () async {
    final storage = await signedIn(moved: true);
    await storage.removePersistedSession();
    marker.holdSettle = Completer<void>();
    final signIn = storage.persistSession(_second);
    while (!marker.settling) {
      await Future<void>.delayed(Duration.zero);
    }
    final signOut = quietly(storage.removePersistedSession);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    vault.failDelete = true;
    marker.holdSettle!.complete();
    await Future.wait([signIn, signOut]);
    expect(await marker.isSignedOut(), isTrue);
    healthy();
    await expectNobody();
  });

  test(
    'sign-outs and sign-ins that overlap in any order: the last one counts',
    () async {
      addTearDown(() => _pace = null);
      for (var seed = 0; seed < 150; seed++) {
        reset();
        final random = Random(seed);
        durable = random.nextBool();
        final storage = await signedIn(moved: random.nextBool());
        vault
          ..failDelete = random.nextBool()
          ..failWrite = random.nextInt(4) == 0;
        plain.falseOnDelete = random.nextBool();
        _pace = random;
        final log = <String>['out'];
        String? last;
        final running = [quietly(storage.removePersistedSession)];
        for (var i = 0; i < 2 + random.nextInt(4); i++) {
          await _dawdle();
          if (random.nextBool()) {
            log.add('out');
            last = null;
            running.add(quietly(storage.removePersistedSession));
          } else {
            final record = '{"access_token":"T$i","expires_at":${100 + i}}';
            log.add('in');
            last = record;
            running.add(quietly(() => storage.persistSession(record)));
          }
        }
        await Future.wait(running);
        _pace = null;
        healthy();
        expect(
          await (await launch()).accessToken(),
          last,
          reason: 'seed $seed: $log',
        );
      }
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );

  test(
    'two refreshes that overlap after a sign-in: the last one is kept',
    () async {
      final storage = await signedIn(moved: true);
      await storage.removePersistedSession();
      await Future.wait([
        storage.persistSession(_second),
        storage.persistSession(_secondRefreshed),
      ]);
      for (var i = 0; i < 2; i++) {
        expect(await (await launch()).accessToken(), _secondRefreshed);
      }
    },
  );

  test('the marker cannot be changed at all: the deletes still run', () async {
    final storage = await signedIn(moved: true);
    marker
      ..failWrite = true
      ..failClear = true;
    await quietly(storage.removePersistedSession);
    await expectNobody();
  });

  test('the note fails once and a delete fails: it is tried again', () async {
    final storage = await signedIn(moved: true);
    marker.failWrite = true;
    plain.falseOnDelete = true;
    final signOut = quietly(storage.removePersistedSession);
    while (!events.contains('signed_out_note_failed')) {
      await Future<void>.delayed(Duration.zero);
    }
    marker.failWrite = false;
    await signOut;
    expect(await marker.isSignedOut(), isTrue);
    healthy();
    await expectNobody();
  });

  test('a sign-in that does not wait for the sign-out is kept', () async {
    final storage = await signedIn(moved: true);
    marker.holdNote = Completer<void>();
    final signOut = storage.removePersistedSession();
    final signIn = storage.persistSession(_second);
    await Future<void>.delayed(Duration.zero);
    marker.holdNote!.complete();
    await Future.wait([signOut, signIn]);
    expect(await (await launch()).accessToken(), _second);
  });

  test('a refresh that is still running is ended by the sign-out', () async {
    final storage = await signedIn(moved: true);
    await Future.wait([
      storage.persistSession(_secondRefreshed),
      storage.removePersistedSession(),
    ]);
    await expectNobody();
  });

  test('a sign-in that ends after the next sign-out has begun does not touch '
      'its note', () async {
    final storage = await signedIn(moved: true);
    await storage.removePersistedSession();
    final hold = vault.holdWrite = Completer<void>();
    final signIn = quietly(() => storage.persistSession(_second));
    while (await plain.record() != _second) {
      await Future<void>.delayed(Duration.zero);
    }
    vault.failDelete = true;
    plain.falseOnDelete = true;
    marker.holdNote = Completer<void>();
    final signOut = quietly(storage.removePersistedSession);
    hold.complete();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    marker.holdNote!.complete();
    await Future.wait([signIn, signOut]);
    expect(await marker.isSignedOut(), isTrue);
    healthy();
    await expectNobody();
  });

  test('sign-out, sign-in and sign-out again without waiting', () async {
    final storage = await signedIn(moved: true);
    await Future.wait([
      storage.removePersistedSession(),
      storage.persistSession(_second),
      storage.removePersistedSession(),
    ]);
    expect(await marker.isSet(), isFalse);
    await expectNobody();
  });

  test(
    'a sign-out in a launch that could not decide leaves the note',
    () async {
      await signedIn(moved: true);
      support.listSync().forEach((f) => f.deleteSync());
      vault.failRead = true;
      final storage = await launch(); // memory only
      expect(await storage.hasAccessToken(), isFalse);
      await storage.persistSession(_second);
      vault.failDelete = true;
      plain.falseOnDelete = true;
      await storage.removePersistedSession();
      healthy();
      await expectNobody();
    },
  );

  test('normal launches never write the note or lose a session', () async {
    await signedIn(moved: true);
    for (var i = 0; i < 3; i++) {
      final storage = await launch();
      expect(await storage.accessToken(), _first);
      expect(await marker.isSet(), isTrue);
    }
    expect(await plain.record(), isNull);
  });

  test('events are fixed codes', () async {
    final all = <String>[];
    for (final apply in faults.values) {
      reset();
      final storage = await signedIn(moved: true);
      apply();
      marker.failWrite = true;
      await quietly(storage.removePersistedSession);
      await launch();
      all.addAll(events);
    }
    expect(
      all,
      containsAll(['signed_out_note_failed', 'primary_remove_failed']),
    );
    expect(all, everyElement(matches(RegExp(r'^[a-z_]+$'))));
  });

  test('only the Android vault answers before its change is on disk', () {
    expect(sessionVaultIsDurable('android'), isFalse);
    expect(sessionVaultIsDurable('ios'), isTrue);
  });

  group('plain store', () {
    late PlainSessionStorage store;
    setUp(() async {
      SharedPreferences.resetStatic();
      SharedPreferencesStorePlatform.instance = plain;
      store = PlainSessionStorage(_key);
      await store.initialize();
    });

    Matcher failsWith(String operation) => throwsA(
      isA<SessionStoreException>()
          .having((e) => e.operation, 'operation', operation)
          .having((e) => '$e', 'text', isNot(contains('SENTINEL'))),
    );

    test('reads and writes the record of Supabase', () async {
      expect(await store.hasAccessToken(), isFalse);
      await store.persistSession(_first);
      expect(await plain.record(), _first);
      expect(await store.accessToken(), _first);
      await store.removePersistedSession();
      expect(await plain.record(), isNull);
    });

    test('false is a failure, and so is a throw', () async {
      plain.falseOnWrite = true;
      await expectLater(store.persistSession(_first), failsWith('write'));
      plain.falseOnDelete = true;
      await expectLater(store.removePersistedSession(), failsWith('delete'));
      plain.throwOnDelete = true;
      await expectLater(store.removePersistedSession(), failsWith('delete'));
    });
  });

  group('marker file', () {
    test('the three states follow each other; no personal data', () async {
      final file = SessionInstallMarker(directory: support);
      Future<(bool, bool)> state() async =>
          (await file.isSet(), await file.isSignedOut());
      expect(await state(), (false, false));
      await file.markSet();
      expect(await state(), (true, false));
      await file.markSignedOut();
      expect(await state(), (false, true));
      expect(
        support.listSync().whereType<File>().single.readAsStringSync(),
        '{"schemaVersion":1,"signedOut":true}',
      );
      await file.markSet();
      expect(await state(), (true, false));
      await file.clear();
      expect(await state(), (false, false));
    });

    test('damaged content asks for a new sign-in, then heals', () async {
      await signedIn(moved: false);
      support.listSync().whereType<File>().single.writeAsBytesSync([0xff, 0]);
      expect(await (await launch()).hasAccessToken(), isFalse);
      final storage = await launch();
      expect(await marker.isSet(), isTrue);
      await storage.persistSession(_second);
      expect(await (await launch()).accessToken(), _second);
    });
  });
}
