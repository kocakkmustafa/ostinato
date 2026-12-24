import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/account_data_directory.dart';
import 'package:ostinato/app/account_data_operations.dart';
import 'package:ostinato/app/account_root_files.dart';
import 'package:ostinato/app/age_gate_store.dart';
import 'package:ostinato/app/parental_consent/consent_token_store.dart';

// OST-044 (C), decision H-28 "1 + minimal marker": account deletion removes the
// personal root files; only an under-13 result leaves one minimal marker.
// Real File IO in a synthetic support root; no network, no secure storage.
const _user = '3f2b8a54-0c1d-4e7a-9b66-2d5c1f0a7e11';
const _other = '9a1c7e30-55b2-4d08-8f3a-6b2e4c9d1a22';
const _marker = '{"schemaVersion":1,"blocked":true}';
// Shape is irrelevant here; the file content is not read as a secret.
final _token = 'a' * 43;
const _settingsFiles = <String>[
  'ostinato.theme.v1.json',
  'ostinato.locale.v1.json',
  'ostinato.practice_display.v1.json',
  'ostinato.own_recording.v1.json',
  'device_only/setup_profile.v1.json',
  'tuner_check.v1.json',
  'onboarding-v1.done',
  'stage-settings-hint.muted',
];

void main() {
  late Directory root;
  var deletions = 0;
  setUp(() {
    root = Directory.systemTemp.createTempSync('ostinato_ost044_');
    deletions = 0;
  });
  tearDown(() => root.deleteSync(recursive: true));

  File ageGate() => File('${root.path}/ostinato.age_gate.v1.json');
  File token() => File('${root.path}/ostinato.parental_consent_token.v1.json');

  Map<String, dynamic> decode(File f) =>
      jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;

  void seedAccount(String id) {
    Directory('${root.path}/accounts/$id').createSync(recursive: true);
    File('${root.path}/accounts/$id/sessions.jsonl').writeAsStringSync('{}\n');
  }

  // One deletion per account id and process: a repeated call for the same id
  // joins the finished attempt (AccountDataOperations). So the first call in a
  // test deletes _user and every later call deletes a fresh account id.
  Future<void> deleteAccount() {
    final id = deletions == 0
        ? _user
        : '3f2b8a54-0c1d-4e7a-9b66-2d5c1f0a7e${deletions.toRadixString(16).padLeft(2, '0')}';
    deletions++;
    seedAccount(id);
    return deleteAccountData(root, id);
  }

  group('age gate marker', () {
    test(
      'keeps exactly {schemaVersion, blocked}: extra keys do not survive',
      () async {
        ageGate().writeAsStringSync(
          jsonEncode({
            'schemaVersion': 1,
            'blocked': true,
            'birthYear': 2015,
            'birthMonth': 4,
            'age': 9,
            'accountId': _user,
            'country': 'TR',
          }),
        );
        await deleteAccount();
        expect(ageGate().existsSync(), isTrue);
        expect(decode(ageGate()).keys.toSet(), {'schemaVersion', 'blocked'});
        expect(ageGate().readAsStringSync(), _marker);
        expect(File('${ageGate().path}.tmp').existsSync(), isFalse);
      },
    );

    test(
      'a restricted user stays restricted after deleting the account',
      () async {
        await AgeGateStore(directory: root).markBlocked();
        await deleteAccount();
        expect(await AgeGateStore(directory: root).read(), isTrue);
        expect(ageGate().readAsStringSync(), _marker);
      },
    );

    test(
      'an unreadable or changed marker becomes the canonical marker (still restricted)',
      () async {
        for (final bytes in [
          '{broken',
          '[]',
          '{"schemaVersion":2,"blocked":false}',
          '{"schemaVersion":1}',
        ]) {
          ageGate().writeAsStringSync(bytes);
          await deleteAccount();
          expect(ageGate().readAsStringSync(), _marker, reason: bytes);
          expect(
            await AgeGateStore(directory: root).read(),
            isTrue,
            reason: bytes,
          );
        }
      },
    );

    test('an adult leaves no age gate file at all', () async {
      ageGate().writeAsStringSync('{"schemaVersion":1,"blocked":false}');
      await deleteAccount();
      expect(ageGate().existsSync(), isFalse);
      expect(await AgeGateStore(directory: root).read(), isFalse);
    });

    test(
      'an adult file plus a denied token still ends as the marker',
      () async {
        final store = ConsentTokenStore(
          directory: root,
          generate: () => _token,
        );
        await store.readOrCreate();
        await store.markDenied();
        ageGate().writeAsStringSync('{"schemaVersion":1,"blocked":false}');
        await deleteAccount();
        expect(ageGate().readAsStringSync(), _marker);
        expect(token().existsSync(), isFalse);
      },
    );

    test('an adult answer leaves no temp file behind either', () async {
      ageGate().writeAsStringSync('{"schemaVersion":1,"blocked":false}');
      File('${ageGate().path}.tmp').writeAsStringSync('{}');
      await deleteAccount();
      expect(ageGate().existsSync(), isFalse);
      expect(File('${ageGate().path}.tmp').existsSync(), isFalse);
    });

    test('no file stays no file (no marker is invented)', () async {
      await deleteAccount();
      expect(ageGate().existsSync(), isFalse);
      expect(File('${ageGate().path}.tmp').existsSync(), isFalse);
    });
  });

  group('parental consent token', () {
    test('a plain token is always deleted (and its temp file)', () async {
      await ConsentTokenStore(
        directory: root,
        generate: () => _token,
      ).readOrCreate();
      File('${token().path}.tmp').writeAsStringSync('{}');
      expect(token().existsSync(), isTrue);
      await deleteAccount();
      expect(token().existsSync(), isFalse);
      expect(File('${token().path}.tmp').existsSync(), isFalse);
    });

    test(
      'a denied token is turned into the marker first, then deleted',
      () async {
        final store = ConsentTokenStore(
          directory: root,
          generate: () => _token,
        );
        await store.readOrCreate();
        await store.markDenied();
        expect(ageGate().existsSync(), isFalse);
        await deleteAccount();
        expect(token().existsSync(), isFalse);
        expect(ageGate().readAsStringSync(), _marker);
        expect(await AgeGateStore(directory: root).read(), isTrue);
      },
    );
  });

  group('what must stay', () {
    test(
      'device settings, the guest root and other accounts are untouched',
      () async {
        final before = <String, String>{};
        for (final name in [
          ..._settingsFiles,
          'sessions.jsonl',
          'weekly_goal.v1.json',
        ]) {
          final f = File('${root.path}/$name')
            ..parent.createSync(recursive: true)
            ..writeAsStringSync('keep:$name');
          before[f.path] = f.readAsStringSync();
        }
        seedAccount(_other);
        final otherFile = File('${root.path}/accounts/$_other/sessions.jsonl');
        before[otherFile.path] = otherFile.readAsStringSync();
        await ConsentTokenStore(
          directory: root,
          generate: () => _token,
        ).readOrCreate();
        await AgeGateStore(directory: root).markBlocked();

        await deleteAccount();

        before.forEach((path, content) {
          expect(File(path).existsSync(), isTrue, reason: path);
          expect(File(path).readAsStringSync(), content, reason: path);
        });
        expect(Directory('${root.path}/accounts/$_user').existsSync(), isFalse);
        expect(token().existsSync(), isFalse);
      },
    );

    test('deleting twice gives the same result', () async {
      await ConsentTokenStore(
        directory: root,
        generate: () => _token,
      ).readOrCreate();
      await AgeGateStore(directory: root).markBlocked();
      await deleteAccount();
      await deleteAccountData(root, _user);
      expect(token().existsSync(), isFalse);
      expect(ageGate().readAsStringSync(), _marker);
    });
  });

  group('crash safety (independent review m5)', () {
    // A deleted account directory is no longer listed by localAccountIds, so a
    // permanent receipt would not replay the cleanup. The root cleanup must
    // therefore finish BEFORE the account directory goes: a crash in between
    // leaves the directory, and the replay runs everything again.
    test(
      'the root cleanup runs while the account directory still exists',
      () async {
        seedAccount(_user);
        final account = accountDataDirectory(root, _user);
        var existedDuringCleanup = false;
        await AccountDataOperations.delete(
          account,
          beforeDirectoryDelete: () async {
            existedDuringCleanup = account.existsSync();
          },
        );
        expect(existedDuringCleanup, isTrue);
        expect(account.existsSync(), isFalse);
      },
    );

    // Review #2 m2: the root cleanup succeeded, the directory delete failed
    // (a read-only parent), then a retry. The failed attempt is replaced, the
    // root cleanup runs again without harm, and the directory finally goes.
    test(
      'root cleanup done, directory delete fails, the retry completes',
      () async {
        await AgeGateStore(directory: root).markBlocked();
        await ConsentTokenStore(
          directory: root,
          generate: () => _token,
        ).readOrCreate();
        seedAccount(_user);
        final accounts = Directory('${root.path}/accounts');
        void chmod(String mode) =>
            Process.runSync('chmod', [mode, accounts.path]);
        addTearDown(() => chmod('755'));
        chmod('555');
        await expectLater(
          deleteAccountData(root, _user),
          throwsA(isA<FileSystemException>()),
        );
        expect(token().existsSync(), isFalse, reason: 'root cleanup ran first');
        expect(ageGate().readAsStringSync(), _marker);
        chmod('755');
        await deleteAccountData(root, _user);
        expect(Directory('${accounts.path}/$_user').existsSync(), isFalse);
        expect(token().existsSync(), isFalse);
        expect(ageGate().readAsStringSync(), _marker);
      },
      // A superuser ignores the read-only parent, so the failure cannot be made.
      skip:
          Platform.isWindows ||
              Process.runSync('id', ['-u']).stdout.toString().trim() == '0'
          ? 'cannot make the directory delete fail here'
          : false,
    );
  });

  group('fail-closed (H-28 add-on A)', () {
    // A directory where the temp file must go makes the atomic marker write fail.
    void blockMarkerWrite() =>
        Directory('${ageGate().path}.tmp').createSync(recursive: true);
    void unblockMarkerWrite() =>
        Directory('${ageGate().path}.tmp').deleteSync(recursive: true);

    test(
      'a failing marker write does not fail the deletion and keeps the old file',
      () async {
        const old = '{"schemaVersion":1,"blocked":true,"birthYear":2015}';
        ageGate().writeAsStringSync(old);
        blockMarkerWrite();
        await deleteAccount(); // must complete without an error
        expect(
          ageGate().readAsStringSync(),
          old,
          reason: 'never deleted or emptied',
        );
        expect(await AgeGateStore(directory: root).read(), isTrue);
        expect(Directory('${root.path}/accounts/$_user').existsSync(), isFalse);
      },
    );

    test('a denied token is kept while the marker cannot be written', () async {
      final store = ConsentTokenStore(directory: root, generate: () => _token);
      await store.readOrCreate();
      await store.markDenied();
      blockMarkerWrite();
      await deleteAccount();
      expect(token().existsSync(), isTrue, reason: 'the refusal is not lost');
      expect(await store.deniedSeen(), isTrue);
    });

    test(
      'the next start retries: the old file becomes the canonical marker',
      () async {
        ageGate().writeAsStringSync(
          '{"schemaVersion":1,"blocked":true,"age":9}',
        );
        blockMarkerWrite();
        await deleteAccount();
        unblockMarkerWrite();
        await settleDeviceRestriction(root);
        expect(ageGate().readAsStringSync(), _marker);
      },
    );

    test(
      'the next start turns a kept denied token into the marker and drops the token',
      () async {
        final store = ConsentTokenStore(
          directory: root,
          generate: () => _token,
        );
        await store.readOrCreate();
        await store.markDenied();
        blockMarkerWrite();
        await deleteAccount();
        unblockMarkerWrite();
        await settleDeviceRestriction(root);
        expect(ageGate().readAsStringSync(), _marker);
        expect(token().existsSync(), isFalse);
      },
    );

    test(
      'start-up settle never invents a marker and never touches an adult file',
      () async {
        await settleDeviceRestriction(root);
        expect(ageGate().existsSync(), isFalse);
        ageGate().writeAsStringSync('{"schemaVersion":1,"blocked":false}');
        await settleDeviceRestriction(root);
        expect(
          ageGate().readAsStringSync(),
          '{"schemaVersion":1,"blocked":false}',
        );
      },
    );
  });
}
