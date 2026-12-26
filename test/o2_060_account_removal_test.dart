// O2-060: after a sign-out that removes the data, or after an account deletion,
// nothing of that person is left on this phone and nothing of anybody else is
// touched, also when the connection or the process ends in the middle. The real
// wiring runs (`initializeMotionAccount`); the network is a local stub.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:motion_account/motion_account.dart';
import 'package:ostinato/app/account_connection.dart';
import 'package:ostinato/app/account_data_directory.dart';
import 'package:ostinato/app/account_data_operations.dart';
import 'package:ostinato/app/account_ownership_epoch.dart';
import 'package:ostinato/app/account_removal/account_removal.dart';
import 'package:ostinato/app/account_removal/removal_receipt.dart';
import 'package:ostinato/app/membership_record_store.dart';
import 'package:ostinato/app/motion_account_bootstrap.dart';
import 'package:ostinato/app/ownership_guarded_account_client.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _alice = '00000000-0000-4000-8000-0000000000a1';
const _bob = '00000000-0000-4000-8000-0000000000b2';

Map<String, Object> _user(String id) => {
  'id': id,
  'aud': 'authenticated',
  'email': 'person@example.invalid',
  'created_at': '2026-09-24T00:00:00Z',
  'app_metadata': <String, Object>{},
};

Map<String, Object> _session(String id) => {
  'access_token': 'token-$id',
  'refresh_token': 'refresh-$id',
  'token_type': 'bearer',
  'expires_in': 3600,
  'user': _user(id),
};

http.Response _json(Object? body, {int status = 200}) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

/// The server, and the connection to it.
class _Server {
  bool offline = false;
  bool deletionReplyLost = false;
  bool receiptUnreadable = false;
  Completer<void>? holdLogout;
  final Set<String> deleted = {};
  final List<String> calls = [];

  Future<http.Response> handle(http.Request request) async {
    final path = request.url.path.split('/').last;
    calls.add(path);
    if (offline) throw const SocketException('offline');
    final bearer = (request.headers['Authorization'] ?? '').replaceFirst(
      'Bearer token-',
      '',
    );
    switch (path) {
      case 'logout':
        await holdLogout?.future;
        if (offline) throw const SocketException('offline');
        return http.Response('', 204);
      case 'user':
        return deleted.contains(bearer)
            ? _json({'error_code': 'user_not_found', 'msg': 'x'}, status: 403)
            : _json(_user(bearer));
      case 'token':
        final body = jsonDecode(request.body) as Map;
        final refresh = body['refresh_token'] as String?;
        return _json(_session(refresh?.replaceFirst('refresh-', '') ?? _alice));
      case 'motion-delete-account':
        deleted.add(bearer);
        if (deletionReplyLost) throw const SocketException('cut');
        return _json({'deleted': true, 'userId': bearer});
    }
    return _json(<String, Object>{});
  }

  Future<bool> wasDeleted(String id) async {
    if (offline || receiptUnreadable) throw const SocketException('offline');
    return deleted.contains(id);
  }
}

/// One start of the app over [root].
class _Launch {
  _Launch(
    this.root,
    this.server,
    this.client,
    this.runtime,
    this.connection,
    this.membershipCache,
  );

  final Directory root;
  final _Server server;
  final SupabaseClient client;
  final MotionAccountRuntime runtime;
  final AccountConnection connection;
  final MotionMembershipCache membershipCache;

  RemovalReceipts get receipts => connection.removalReceipts!;
  String? get signedInAs => client.auth.currentUser?.id;

  /// The start does not wait for the files an earlier run left, and shows the
  /// receipt when it comes: this waits for the same notification.
  Future<void> firstReceipt() async {
    final came = Completer<void>();
    void look() {
      if (receipts.value != null && !came.isCompleted) came.complete();
    }

    receipts.addListener(look);
    look();
    await came.future;
    receipts.removeListener(look);
  }

  /// The same for somebody else's leftover, of which no receipt is shown.
  Future<void> leftoverGone(String name) async {
    while (Directory('${root.path}/accounts/$name').existsSync()) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
  }

  /// The sign-out has reached the server, which holds its answer.
  Future<void> logoutAsked() async {
    while (!server.calls.contains('logout')) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
  }

  /// The data stands aside under [name].
  Future<void> movedTo(String name) async {
    while (!Directory('${root.path}/accounts/$name').existsSync()) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
  }

  static Future<_Launch> start(
    Directory root, {
    _Server? server,
    String? signedInAs = _alice,
  }) async {
    final stub = server ?? _Server();
    final client = SupabaseClient(
      'https://motion.example.invalid',
      'public-test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient(stub.handle),
    );
    if (signedInAs != null) {
      await client.auth.setInitialSession(jsonEncode(_session(signedInAs)));
    }
    late MotionMembershipCache cache;
    final (runtime, connection) = await initializeMotionAccount(
      supportDirectory: root,
      startRuntime:
          ({
            required Future<void> Function(String userId) onDeletedAccount,
            required Future<Iterable<String>> Function() localAccountIds,
            required MotionMembershipCache membershipCache,
          }) async {
            cache = membershipCache;
            final runtime = MotionAccountRuntime.forTesting(
              client: client,
              app: MotionApp.ostinato,
              onDeletedAccount: onDeletedAccount,
              localAccountIds: localAccountIds,
              wasAccountDeleted: stub.wasDeleted,
              membershipCache: membershipCache,
            );
            await runtime.refreshIdentity();
            // Core does the same at its start: offline is not a failure there.
            await runtime.reconcileDeletedLocalAccounts().onError((_, _) {});
            return runtime;
          },
    );
    final launch = _Launch(root, stub, client, runtime, connection, cache);
    await launch.settle();
    return launch;
  }

  /// The client of an open account page, with the person's answer.
  OwnershipGuardedAccountClient page(
    SignOutChoice? answer, {
    AccountRemoval? removal,
    void Function()? whileAsked,
  }) {
    final ownership = connection.identityBoundary! as AccountOwnershipEpoch;
    return OwnershipGuardedAccountClient(
      delegate: runtime.account,
      ownership: ownership,
      pageOwnership: ownership.capturePage(),
      removal: removal ?? this.removal,
      askSignOut: () async {
        whileAsked?.call();
        return answer;
      },
    );
  }

  late final AccountRemoval removal = AccountRemoval(
    root: root,
    receipts: receipts,
    membershipCache: membershipCache,
    sweepRecordings: () async => sweeps++,
  )..follow(runtime.userId);
  int sweeps = 0;

  Future<void> signIn() async {
    await runtime.account.signIn(email: 'a@example.invalid', password: 'x' * 9);
    await settle();
  }

  Future<void> settle() async {
    for (var i = 0; i < 40; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
  }

  Future<void> close() async {
    removal.dispose();
    connection.disposeBinding!();
    await client.dispose();
  }
}

final class _MemorySession extends LocalStorage {
  _MemorySession(this.session, {this.locked = false});
  String? session;
  final bool locked;
  @override
  Future<void> initialize() async {}
  @override
  Future<bool> hasAccessToken() async => session != null;
  @override
  Future<String?> accessToken() async => session;
  @override
  Future<void> persistSession(String value) async => session = value;
  @override
  Future<void> removePersistedSession() async =>
      locked ? throw StateError('locked') : session = null;
}

Future<void> _write(String path, String text) async {
  await File(path).parent.create(recursive: true);
  await File(path).writeAsString(text);
}

const _phoneFiles = {
  'ostinato.locale.v1.json': 'phone language',
  'v1_practice_progress.v1.json': 'practice without an account',
};

Future<void> _seed(Directory root) async {
  for (final id in [_alice, _bob]) {
    await _write('${root.path}/accounts/$id/sessions.jsonl', 'history of $id');
    await _write('${root.path}/accounts/$id/deep/goal.json', 'goal of $id');
  }
  for (final MapEntry(:key, :value) in _phoneFiles.entries) {
    await _write('${root.path}/$key', value);
  }
}

Future<void> _seedMembership(Directory root, String id) =>
    OstinatoMembershipRecordStore(directory: root).write(
      MotionMembershipRecord(
        userId: id,
        app: MotionApp.ostinato.name,
        active: true,
        anyActive: true,
        verifiedAt: DateTime.now(),
      ),
    );

/// Every path and content below [root].
Future<Map<String, String>> _all(Directory root) async => {
  await for (final entry in root.list(recursive: true))
    entry.path.substring(root.path.length + 1): entry is File
        ? await entry.readAsString()
        : '',
};

/// O2-078: at the start, every `sessions.jsonl` of an older build leaves its
/// account folder for the one that no backup takes.
Map<String, String> _summaryMoved(Map<String, String> before) => {
  for (final MapEntry(:key, :value) in before.entries)
    if (!key.endsWith('/sessions.jsonl')) key: value,
  'camera_summaries': '',
  for (final id in [_alice, _bob])
    'camera_summaries/$id.jsonl': 'history of $id',
};

Future<void> _expectOnlyOthersLeft(Directory root) async {
  final all = await _all(root);
  expect(all.keys.where((path) => path.contains(_alice)), isEmpty);
  expect(all.values.where((text) => text.contains(_alice)), isEmpty);
  expect(all['camera_summaries/$_bob.jsonl'], 'history of $_bob');
  expect(all['accounts/$_bob/deep/goal.json'], 'goal of $_bob');
  for (final MapEntry(:key, :value) in _phoneFiles.entries) {
    expect(all[key], value, reason: key);
  }
}

AccountDataOperations _store(Directory root, String id) =>
    AccountDataOperations(() async => accountDataDirectory(root, id));

Future<void> _save(Directory root, String id) => _store(root, id).run(
  (directory) => _write('${directory.path}/late.json', 'late of $id'),
  writing: true,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory root;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('ostinato-removal-');
    await _seed(root);
  });
  tearDown(() async {
    await Process.run('chmod', ['-R', 'u+rwx', root.path]);
    await root.delete(recursive: true);
  });

  group('sign-out', () {
    test('with removal: this person is gone, everybody else stays', () async {
      await _seedMembership(root, _alice);
      final launch = await _Launch.start(root);
      addTearDown(launch.close);
      await launch.page(SignOutChoice.removeData).signOut();
      await launch.settle();
      expect(launch.signedInAs, isNull);
      await _expectOnlyOthersLeft(root);
      expect(launch.sweeps, 1);
      final receipt = launch.receipts.value!;
      expect(receipt.kind, RemovalKind.signedOut);
      expect(receipt.finished, isTrue);
      expect(receipt.number, isNull);
    });

    test('keeping the data, or no answer, removes nothing', () async {
      final before = await _all(root);
      final launch = await _Launch.start(root);
      addTearDown(launch.close);
      await launch.page(null).signOut();
      expect(launch.signedInAs, _alice);
      expect(launch.server.calls, isNot(contains('logout')));
      await launch.page(SignOutChoice.keepData).signOut();
      await launch.settle();
      expect(launch.signedInAs, isNull);
      expect(await _all(root), _summaryMoved(before));
      expect(launch.receipts.value, isNull);
    });

    // O2-116: the confirmation that opens the app without a network.
    for (final choice in SignOutChoice.values) {
      for (final outcome in ['forgotten', 'fails', 'hangs']) {
        test('${choice.name}: the confirmation goes before the sign-out '
            '($outcome)', () async {
          final launch = await _Launch.start(root);
          addTearDown(launch.close);
          final asked = <String>[];
          final removal = AccountRemoval(
            root: root,
            receipts: launch.receipts,
            membershipCache: launch.membershipCache,
            sweepRecordings: () async {},
            forgetConfirmation: (id) {
              asked.add('$id ${launch.server.calls.contains('logout')}');
              return switch (outcome) {
                'forgotten' => Future.value(),
                'fails' => Future.error(const FileSystemException('full')),
                _ => Completer<void>().future,
              };
            },
          );
          await launch.page(choice, removal: removal).signOut();
          await launch.settle();
          expect(asked, ['$_alice false']);
          expect(launch.signedInAs, isNull, reason: 'nobody is kept in');
          final receipt = launch.receipts.value;
          if (choice == SignOutChoice.removeData) {
            expect(receipt!.kind, RemovalKind.signedOut);
            expect(receipt.finished, outcome == 'forgotten');
          } else if (outcome == 'forgotten') {
            expect(receipt, isNull);
          } else {
            expect(receipt!.kind, RemovalKind.fileLeft);
          }
        });
      }
    }

    test('somebody else signed in while the confirmation was forgotten: they '
        'keep their session', () async {
      final launch = await _Launch.start(root);
      addTearDown(launch.close);
      final removal = AccountRemoval(
        root: root,
        receipts: launch.receipts,
        forgetConfirmation: (_) =>
            launch.client.auth.setInitialSession(jsonEncode(_session(_bob))),
      );
      await removal.signOutAndKeep(launch.runtime.account);
      expect(launch.signedInAs, _bob);
      expect(launch.server.calls, isNot(contains('logout')));
    });

    test('an answer for a session that ended meanwhile does nothing', () async {
      final before = await _all(root);
      final launch = await _Launch.start(root);
      addTearDown(launch.close);
      await launch
          .page(
            SignOutChoice.removeData,
            whileAsked: () => unawaited(launch.runtime.account.signOut()),
          )
          .signOut();
      await launch.settle();
      expect(await _all(root), _summaryMoved(before));
    });

    test('a session that ends by itself never removes data', () async {
      final before = await _all(root);
      final launch = await _Launch.start(root);
      addTearDown(launch.close);
      await launch.client.auth.signOut(scope: SignOutScope.local);
      await launch.settle();
      expect(await _all(root), _summaryMoved(before));
      expect(launch.receipts.value, isNull);
    });

    test(
      'offline: signed out and removed here, and the page is told',
      () async {
        final launch = await _Launch.start(root);
        addTearDown(launch.close);
        launch.server.offline = true;
        await expectLater(
          launch.page(SignOutChoice.removeData).signOut(),
          throwsA(isA<MotionOperationUnknown>()),
        );
        expect(launch.signedInAs, isNull);
        await _expectOnlyOthersLeft(root);
        expect(launch.receipts.value!.finished, isTrue);
      },
    );

    test('nothing was saved yet: signed out, nothing to fail on', () async {
      await accountDataDirectory(root, _alice).delete(recursive: true);
      final launch = await _Launch.start(root);
      addTearDown(launch.close);
      await launch.page(SignOutChoice.removeData).signOut();
      expect(launch.signedInAs, isNull);
      await _expectOnlyOthersLeft(root);
    });

    test('the data cannot be set aside: nothing has happened', () async {
      final before = await _all(root);
      final launch = await _Launch.start(root);
      addTearDown(launch.close);
      final accounts = '${root.path}/accounts';
      await Process.run('chmod', ['a-w', accounts]);
      await expectLater(
        launch.page(SignOutChoice.removeData).signOut(),
        throwsA(isA<FileSystemException>()),
      );
      await Process.run('chmod', ['u+w', accounts]);
      expect(launch.signedInAs, _alice);
      expect(await _all(root), _summaryMoved(before));
      expect(launch.receipts.value, isNull);
      await _save(root, _alice); // Results are saved again.
    });

    test('a refused sign-out gives the data back', () async {
      final before = await _all(root);
      final launch = await _Launch.start(root);
      addTearDown(launch.close);
      await expectLater(
        launch.removal.signOutAndRemove(
          accountUserId: _alice,
          signOut: () async => throw StateError('refused'),
          sameSession: () => true,
        ),
        throwsStateError,
      );
      expect(await _all(root), _summaryMoved(before));
      expect(launch.receipts.value, isNull);
      await _save(root, _alice);
    });

    test(
      'a late save cannot bring the data back; a new sign-in can save',
      () async {
        final launch = await _Launch.start(root);
        addTearDown(launch.close);
        final hold = Completer<void>();
        // Admitted before the sign-out: it ends first and goes with the rest.
        final admitted = _store(root, _alice).run((directory) async {
          await hold.future;
          await _write('${directory.path}/late.json', 'late of $_alice');
        }, writing: true);
        final signOut = launch.page(SignOutChoice.removeData).signOut();
        await launch.settle();
        expect(launch.signedInAs, _alice);
        await expectLater(_save(root, _alice), throwsStateError);
        await _save(root, _bob);
        hold.complete();
        await admitted;
        await signOut;
        await expectLater(_save(root, _alice), throwsStateError);
        await _expectOnlyOthersLeft(root);

        await launch.signIn();
        expect(launch.signedInAs, _alice);
        await _save(root, _alice);
        expect((await _all(root)).keys.where((path) => path.contains(_alice)), [
          'accounts/$_alice',
          'accounts/$_alice/late.json',
        ]);
      },
    );

    test(
      'signed in again while the sign-out hangs: only the old is gone',
      () async {
        final launch = await _Launch.start(root);
        launch.server.holdLogout = Completer();
        final signOut = launch.page(SignOutChoice.removeData).signOut();
        final told = expectLater(
          signOut,
          throwsA(isA<MotionOperationUnknown>()),
        );
        await launch.logoutAsked();
        await launch.settle();
        expect(launch.signedInAs, isNull);
        await launch.runtime.refreshIdentity();
        await launch.signIn();
        expect(launch.signedInAs, _alice);
        // The process could end here: the next start must not end this session.
        expect(
          (await _all(root)).keys,
          allOf(
            contains('accounts/$_alice.removed-1'),
            isNot(contains('accounts/$_alice.removing-1')),
          ),
        );
        await _save(root, _alice);
        launch.server
          ..offline = true
          ..holdLogout!.complete();
        await told;
        expect(launch.signedInAs, _alice);
        expect((await _all(root)).keys.where((path) => path.contains(_alice)), [
          'accounts/$_alice',
          'accounts/$_alice/late.json',
        ]);
        await launch.close();
      },
    );

    test('a membership answer that stays is said and tried again', () async {
      await _seedMembership(root, _alice);
      final launch = await _Launch.start(root);
      // Nothing can be deleted from the folder itself.
      await Process.run('chmod', ['a-w', root.path]);
      await launch.page(SignOutChoice.removeData).signOut();
      expect(launch.receipts.value!.finished, isFalse);
      await launch.close();
      await Process.run('chmod', ['u+w', root.path]);

      final next = await _Launch.start(root, signedInAs: null);
      addTearDown(next.close);
      await next.settle();
      await next.firstReceipt();
      expect(next.receipts.value!.finished, isTrue);
      await _expectOnlyOthersLeft(root);
    });

    test('the membership answer of another person stays', () async {
      await _seedMembership(root, _bob);
      await accountDataDirectory(
        root,
        _alice,
      ).rename('${root.path}/accounts/$_alice.removing-1');
      final next = await _Launch.start(root, signedInAs: _bob);
      addTearDown(next.close);
      await next.leftoverGone('$_alice.removing-1');
      await next.settle();
      expect(
        (await OstinatoMembershipRecordStore(directory: root).read())!.userId,
        _bob,
      );
      await _expectOnlyOthersLeft(root);
    });

    test('files that cannot be deleted go at the next start', () async {
      final locked = '${root.path}/accounts/$_alice/deep';
      final launch = await _Launch.start(root);
      await Process.run('chmod', ['a-w', locked]);
      await launch.page(SignOutChoice.removeData).signOut();
      expect(launch.receipts.value!.finished, isFalse);
      expect(accountDataDirectory(root, _alice).existsSync(), isFalse);
      // The same person is back before that start: they stay signed in.
      await launch.signIn();
      await launch.close();
      await Process.run('chmod', ['-R', 'u+rwx', root.path]);

      final next = await _Launch.start(root);
      addTearDown(next.close);
      await next.firstReceipt();
      expect(next.signedInAs, _alice);
      expect(next.receipts.value!.finished, isTrue);
      await _expectOnlyOthersLeft(root);
    });

    test('a second leftover does not block the next removal', () async {
      await Directory(
        '${root.path}/accounts/$_alice.removing-1',
      ).create(recursive: true);
      final launch = await _Launch.start(root, signedInAs: _bob);
      addTearDown(launch.close);
      await Directory('${root.path}/accounts/$_bob.removing-1').create();
      await launch.page(SignOutChoice.removeData).signOut();
      final all = await _all(root);
      expect(all.keys.where((path) => path.contains('$_bob/')), isEmpty);
      expect(all.keys, isNot(contains('camera_summaries/$_bob.jsonl')));
      expect(all['camera_summaries/$_alice.jsonl'], 'history of $_alice');
    });
  });

  group('the process ends', () {
    test('before the sign-out: the next start finishes both', () async {
      final launch = await _Launch.start(root);
      unawaited(
        launch.removal.signOutAndRemove(
          accountUserId: _alice,
          signOut: () => Completer<void>().future,
          sameSession: () => true,
        ),
      );
      await launch.movedTo('$_alice.removing-1');
      await launch.settle();
      await launch.close();
      expect((await _all(root)).keys, contains('accounts/$_alice.removing-1'));

      final next = await _Launch.start(root);
      addTearDown(next.close);
      await next.settle();
      await next.firstReceipt();
      expect(next.signedInAs, isNull);
      await _expectOnlyOthersLeft(root);
      expect(next.receipts.value!.finished, isTrue);
    });

    test('before the sign-out, and the next start is offline', () async {
      await accountDataDirectory(
        root,
        _alice,
      ).rename('${root.path}/accounts/$_alice.removing-1');
      final server = _Server()..offline = true;
      final next = await _Launch.start(root, server: server);
      addTearDown(next.close);
      await next.settle();
      await next.firstReceipt();
      expect(next.signedInAs, isNull);
      await _expectOnlyOthersLeft(root);
    });

    test('after the sign-out: another person who is signed in stays', () async {
      await accountDataDirectory(
        root,
        _alice,
      ).rename('${root.path}/accounts/$_alice.removing-1');
      final next = await _Launch.start(root, signedInAs: _bob);
      addTearDown(next.close);
      await next.leftoverGone('$_alice.removing-1');
      await next.settle();
      expect(next.signedInAs, _bob);
      expect(next.server.calls, isNot(contains('logout')));
      await _expectOnlyOthersLeft(root);
      expect(next.receipts.value, isNull, reason: 'it is not for Bob');
    });

    test('names that are not ours are never deleted', () async {
      for (final name in ['notes.removing-1', '$_alice.removing-x', 'x']) {
        await _write('${root.path}/accounts/$name/file', name);
      }
      await _write('${root.path}/accounts/$_alice.removing-1', 'a file');
      final before = await _all(root);
      final next = await _Launch.start(root);
      addTearDown(next.close);
      expect(await _all(root), _summaryMoved(before));
      expect(next.signedInAs, _alice);
      expect(next.receipts.value, isNull);
    });
  });

  group('the stored session of a sign-out that was cut', () {
    test('is deleted instead of restored', () async {
      final store = _MemorySession(jsonEncode(_session(_alice)));
      final left = LeftSessionStorage(store, [_alice]);
      await left.initialize();
      expect(await left.hasAccessToken(), isFalse);
      expect(await left.accessToken(), isNull);
      expect(store.session, isNull);
    });

    test('is not restored when it cannot be deleted either', () async {
      final store = _MemorySession(jsonEncode(_session(_alice)), locked: true);
      final left = LeftSessionStorage(store, [_alice]);
      expect(await left.hasAccessToken(), isFalse);
      expect(await left.accessToken(), isNull);
    });

    test('of another person, or an unreadable one, passes unchanged', () async {
      for (final session in [jsonEncode(_session(_bob)), 'x', '{}']) {
        final store = _MemorySession(session);
        final left = LeftSessionStorage(store, [_alice]);
        expect(await left.hasAccessToken(), isTrue);
        expect(await left.accessToken(), session);
        expect(store.session, session);
      }
    });

    test('a new sign-in of the same person is kept', () async {
      final store = _MemorySession(jsonEncode(_session(_alice)));
      final left = LeftSessionStorage(store, [_alice]);
      expect(await left.accessToken(), isNull);
      final again = jsonEncode(_session(_alice));
      await left.persistSession(again);
      expect(await left.accessToken(), again);
      await left.removePersistedSession();
      expect(store.session, isNull);
    });
  });

  test('a store without a sign-out note is asked for none', () async {
    final store = _MemorySession(jsonEncode(_session(_bob)));
    final left = LeftSessionStorage(store, [_alice]);
    await left.noteSignedOut();
    expect(store.session, isNotNull);
  });

  group('account deletion', () {
    test('this person is gone, everybody else stays, one receipt', () async {
      final launch = await _Launch.start(root);
      addTearDown(launch.close);
      // What an earlier sign-out could not delete goes too.
      await _write('${root.path}/accounts/$_alice.removed-1/file', 'old');
      await launch
          .page(null)
          .deleteCommonAccount(
            afterRemoteDelete: (id) => launch.receipts.forDeletion(
              id,
              () => launch.removal.eraseDeleted(
                id,
                () => deleteAccountData(root, id),
              ),
            ),
          );
      await launch.settle();
      expect(launch.signedInAs, isNull);
      await _expectOnlyOthersLeft(root);
      final receipt = launch.receipts.value!;
      expect(receipt.kind, RemovalKind.accountDeleted);
      expect(receipt.finished, isTrue);
      expect(receipt.number, deletionReceiptNumber(_alice));
      launch.receipts.dismiss();
      expect(launch.receipts.value, isNull);
    });

    test('a leftover that stays holds up nothing and is not taken for a '
        'sign-out', () async {
      final launch = await _Launch.start(root, signedInAs: null);
      const name = 'accounts/$_alice.deleted-1/deep';
      final deep = '${root.path}/accounts/$_alice.removed-1/deep';
      await _write('$deep/file', 'old');
      await Process.run('chmod', ['a-w', deep]);
      launch.server.deleted.add(_alice);
      await expectLater(
        launch.runtime.reconcileDeletedLocalAccounts(),
        throwsA(anything),
      );
      expect(launch.receipts.value!.kind, RemovalKind.accountDeleted);
      expect(launch.receipts.value!.finished, isFalse);
      expect(accountDataDirectory(root, _alice).existsSync(), isFalse);
      expect(File('${root.path}/$name/file').existsSync(), isTrue);
      await launch.close();
      await Process.run('chmod', ['u+w', '${root.path}/$name']);

      final next = await _Launch.start(root, signedInAs: null);
      addTearDown(next.close);
      await next.firstReceipt();
      expect(next.receipts.value!.kind, RemovalKind.accountDeleted);
      expect(next.receipts.value!.finished, isTrue);
      await _expectOnlyOthersLeft(root);
    });

    test('the account is denied at once, whatever the clean-up does', () async {
      final sweep = Completer<void>();
      final receipts = RemovalReceipts();
      addTearDown(receipts.dispose);
      final removal = AccountRemoval(
        root: root,
        receipts: receipts,
        sweepRecordings: () => sweep.future,
      );
      await _write('${root.path}/accounts/$_alice.removed-1/file', 'old');
      var denied = false;
      final both = [
        for (var i = 0; i < 2; i++)
          removal.eraseDeleted(_alice, () async => denied = true),
      ];
      expect(denied, isTrue);
      expect(
        Directory('${root.path}/accounts/$_alice.deleted-1').existsSync(),
        isTrue,
      );
      sweep.complete();
      await Future.wait(both);
      expect(
        (await _all(root)).keys.where((path) => path.contains('.deleted-')),
        isEmpty,
      );
    });

    test('offline, its own folder still there: not called finished', () async {
      await _write('${root.path}/accounts/$_alice.deleted-1/file', 'old');
      final launch = await _Launch.start(
        root,
        server: _Server()..offline = true,
        signedInAs: null,
      );
      addTearDown(launch.close);
      await launch.firstReceipt();
      expect(launch.receipts.value!.kind, RemovalKind.accountDeleted);
      expect(launch.receipts.value!.finished, isFalse);
      launch.server
        ..offline = false
        ..deleted.add(_alice);
      await launch.runtime.reconcileDeletedLocalAccounts();
      expect(launch.receipts.value!.finished, isTrue);
      await _expectOnlyOthersLeft(root);
    });

    test(
      'the reply is lost: the next start with a connection finishes',
      () async {
        final launch = await _Launch.start(root);
        launch.server
          ..deletionReplyLost = true
          ..receiptUnreadable = true;
        await expectLater(
          launch.page(null).deleteCommonAccount(),
          throwsA(isA<MotionOperationUnknown>()),
        );
        final server = launch.server;
        expect(launch.receipts.value, isNull);
        await launch.close();
        expect(accountDataDirectory(root, _alice).existsSync(), isTrue);

        final offline = await _Launch.start(
          root,
          server: server..offline = true,
        );
        expect(offline.receipts.value, isNull);
        await offline.close();
        expect(accountDataDirectory(root, _alice).existsSync(), isTrue);

        server
          ..offline = false
          ..receiptUnreadable = false;
        final next = await _Launch.start(
          root,
          server: server,
          signedInAs: _bob,
        );
        addTearDown(next.close);
        await next.settle();
        await _expectOnlyOthersLeft(root);
        expect(next.signedInAs, _bob);
        expect(next.receipts.value, isNull, reason: 'it is not for Bob');
      },
    );
  });

  group('receipt', () {
    test('two reports of one deletion are one receipt', () async {
      final receipts = RemovalReceipts();
      addTearDown(receipts.dispose);
      await expectLater(
        receipts.forDeletion(_alice, () async => throw StateError('disk')),
        throwsStateError,
      );
      expect(receipts.value!.finished, isFalse);
      await receipts.forDeletion(_alice.toUpperCase(), () async {});
      expect(receipts.value!.finished, isTrue);
      await receipts.forDeletion(_bob, () async {});
      receipts.dismiss();
      expect(receipts.value!.number, deletionReceiptNumber(_bob));
      receipts
        ..dismiss()
        ..dismiss();
      expect(receipts.value, isNull);
      // The check reports it again while a file cannot be deleted.
      await receipts.forDeletion(_alice, () async {});
      expect(receipts.value, isNull, reason: 'read once');
    });

    test('it is for nobody but the person it is about', () {
      final receipts = RemovalReceipts();
      addTearDown(receipts.dispose);
      void add(String id) => receipts.add(
        RemovalKind.signedOut,
        accountUserId: id,
        finished: true,
      );
      add(_alice);
      receipts.signedIn(null);
      expect(receipts.value, isNotNull);
      receipts.signedIn(_alice.toUpperCase());
      expect(receipts.value, isNotNull);
      receipts.signedIn(_bob);
      expect(receipts.value, isNull);
      add(_alice);
      expect(receipts.value, isNull);
      add(_bob);
      expect(receipts.value, isNotNull);
    });

    test('the number is the start of the server code, not the id', () {
      // sha256 of the id, as in motion_deleted_account_receipts.user_id_digest.
      expect(
        deletionReceiptNumber(_alice).replaceAll('-', '').toLowerCase(),
        '8bf0ba5bdf79ac3e',
      );
      expect(_alice, isNot(contains(deletionReceiptNumber(_alice))));
    });

    test('nothing of the person is logged', () async {
      final logged = <String>[];
      final original = debugPrint;
      debugPrint = (message, {wrapWidth}) => logged.add('$message');
      addTearDown(() => debugPrint = original);
      await runZoned(
        () async {
          final launch = await _Launch.start(root);
          await launch.page(SignOutChoice.removeData).signOut();
          await launch.close();
        },
        zoneSpecification: ZoneSpecification(
          print: (_, _, _, line) => logged.add(line),
        ),
      );
      debugPrint = original;
      for (final secret in [_alice, 'token-', 'example.invalid']) {
        expect(logged.where((line) => line.contains(secret)), isEmpty);
      }
    });
  });
}
