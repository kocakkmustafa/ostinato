// OST-083 (DEN-KT-03 addendum): Ostinato opts into Core's membership cache,
// keeps the last server-verified answer in a file on the device, forgets it
// when the account signs out, changes or is deleted, and opens paid content
// from that remembered answer while the server is asked in the background.
// These tests start the real production wiring (`initializeMotionAccount`)
// with Core's runtime on a local HTTP stub; nothing reaches a network.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:motion_account/motion_account.dart';
import 'package:ostinato/app/account_connection.dart';
import 'package:ostinato/app/membership_record_store.dart';
import 'package:ostinato/app/motion_account_bootstrap.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _alice = '00000000-0000-4000-8000-0000000000a1';
const _bob = '00000000-0000-4000-8000-0000000000b2';

String _session(String id) => jsonEncode({
  'access_token': 'token-$id',
  'token_type': 'bearer',
  'user': {
    'id': id,
    'aud': 'authenticated',
    'created_at': '2026-09-24T00:00:00Z',
    'app_metadata': <String, dynamic>{},
  },
});

http.Response _json(Object body, {int status = 200}) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

/// The server as Core's client sees it: identity plus the membership endpoint.
class _Server {
  int membershipCalls = 0;
  bool active = true;
  bool failing = false;

  /// The status a failing answer carries (500 = the server is down; 401/403 =
  /// the server refuses this account).
  int failStatus = 500;

  /// While set, the membership answer waits for it.
  Completer<void>? gate;

  Future<http.Response> handle(http.Request request) async {
    final path = request.url.path;
    if (path.endsWith('/user')) {
      final bearer = request.headers['Authorization'] ?? '';
      return _json({
        'id': bearer.replaceFirst('Bearer token-', ''),
        'aud': 'authenticated',
        'created_at': '2026-09-24T00:00:00Z',
        'app_metadata': <String, dynamic>{},
      });
    }
    if (path.endsWith('/motion-check-membership')) {
      membershipCalls++;
      final wait = gate;
      if (wait != null) await wait.future;
      if (failing) return _json({'error': 'down'}, status: failStatus);
      return _json({
        'active': active,
        'anyActive': active,
        'motionPlusTrialAvailable': false,
      });
    }
    return _json(<String, dynamic>{});
  }
}

/// A context for gates that must not use one.
final class _NoContext implements BuildContext {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('the remembered-answer path used the context');
}

MotionMembershipRecord _record({
  String user = _alice,
  bool active = true,
  required DateTime at,
}) => MotionMembershipRecord(
  userId: user,
  app: 'ostinato',
  active: active,
  anyActive: active,
  verifiedAt: at,
);

/// A store whose forget waits for [gate]; counts the forgets it saw.
final class _SlowClearStore implements MotionMembershipStore {
  _SlowClearStore(this.gate);

  final Completer<void> gate;
  int cleared = 0;

  @override
  Future<MotionMembershipRecord?> read() async => null;

  @override
  Future<void> write(MotionMembershipRecord record) async {}

  @override
  Future<void> clear() async {
    await gate.future;
    cleared++;
  }
}

/// One launch of the app's real account wiring over [dir].
class _Launch {
  _Launch._(
    this.dir,
    this.server,
    this.client,
    this.runtime,
    this.connection,
    this.onDeletedAccount,
  );

  final Directory dir;
  final _Server server;
  final SupabaseClient client;
  final MotionAccountRuntime runtime;
  final AccountConnection connection;

  /// What the wiring handed Core for "a deleted account was found".
  final Future<void> Function(String userId) onDeletedAccount;

  File get file => File('${dir.path}/ostinato.membership.v1.json');

  static Future<_Launch> start(
    Directory dir, {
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
      await client.auth.setInitialSession(_session(signedInAs));
    }
    late Future<void> Function(String) deleted;
    final (runtime, connection) = await initializeMotionAccount(
      supportDirectory: dir,
      startRuntime:
          ({
            required Future<void> Function(String userId) onDeletedAccount,
            required Future<Iterable<String>> Function() localAccountIds,
            required MotionMembershipCache membershipCache,
          }) async {
            deleted = onDeletedAccount;
            return MotionAccountRuntime.forTesting(
              client: client,
              app: MotionApp.ostinato,
              onDeletedAccount: onDeletedAccount,
              localAccountIds: localAccountIds,
              membershipCache: membershipCache,
            );
          },
    );
    return _Launch._(dir, stub, client, runtime, connection, deleted);
  }

  Future<MotionMembershipRecord?> stored() =>
      OstinatoMembershipRecordStore(directory: dir).read();

  Future<void> close() async {
    connection.disposeBinding!();
    await client.dispose();
  }
}

/// The background check renewed the remembered time on the device.
Future<void> _untilRenewed(_Launch launch) => _until(() async {
  final r = await launch.stored();
  return r != null &&
      DateTime.now().difference(r.verifiedAt) < const Duration(minutes: 1);
});

Future<void> _until(Future<bool> Function() done) async {
  final deadline = DateTime.now().add(const Duration(seconds: 3));
  while (!await done()) {
    if (DateTime.now().isAfter(deadline)) fail('condition not reached in 3 s');
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late OstinatoMembershipRecordStore disk;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('ostinato-membership-wire-');
    disk = OstinatoMembershipRecordStore(directory: dir);
  });
  tearDown(() async {
    // A background write may still be finishing when a test ends.
    for (var attempt = 0; attempt < 10; attempt++) {
      try {
        if (await dir.exists()) await dir.delete(recursive: true);
        return;
      } on FileSystemException {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    }
  });

  group('the cache behind Core\'s runtime', () {
    test('a server answer is kept in the file on the device', () async {
      final launch = await _Launch.start(dir);
      final status = await launch.runtime.account.membershipStatus();
      expect(status.active, isTrue);
      await _until(() async => (await launch.stored()) != null);
      final record = (await launch.stored())!;
      expect(record.userId, _alice);
      expect(record.app, 'ostinato');
      expect(record.active, isTrue);
      await launch.close();
    });

    test(
      'a second launch shows the remembered answer without asking',
      () async {
        final first = await _Launch.start(dir);
        await first.runtime.account.membershipStatus();
        await _until(() async => (await first.stored()) != null);
        await first.close();

        final second = await _Launch.start(dir);
        final remembered = await second.runtime.account
            .cachedMembershipStatus();
        expect(remembered, isNotNull);
        expect(remembered!.active, isTrue);
        expect(second.server.membershipCalls, 0);
        await second.close();
      },
    );

    test('signing out forgets the answer, also the file', () async {
      final launch = await _Launch.start(dir);
      await disk.write(_record(at: DateTime.now()));
      await launch.client.auth.signOut(scope: SignOutScope.local);
      await _until(() async => (await launch.stored()) == null);
      expect(await launch.file.exists(), isFalse);
      await launch.close();
    });

    test(
      'another account signing in forgets the first one\'s answer',
      () async {
        final launch = await _Launch.start(dir);
        await disk.write(_record(at: DateTime.now()));
        await launch.client.auth.setInitialSession(_session(_bob));
        await _until(() async => (await launch.stored()) == null);
        await launch.close();
      },
    );

    test('the same account\'s token refresh keeps the answer', () async {
      final launch = await _Launch.start(dir);
      await disk.write(_record(at: DateTime.now()));
      await launch.client.auth.setInitialSession(_session(_alice));
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(await launch.stored(), isNotNull);
      await launch.close();
    });

    // O2-116: the sign-out that follows a deletion clears it as well, but an
    // app closed in between must not open the deleted account offline.
    Future<OstinatoLastConfirmationStore> confirmedBefore([
      String userId = _alice,
    ]) async {
      final store = OstinatoLastConfirmationStore(supportRoot: dir);
      await store.write(
        MotionLastConfirmation(userId: userId, confirmedAt: DateTime.now()),
      );
      expect(await store.read(), isNotNull);
      return store;
    }

    test('a deleted account found by Core forgets the answer', () async {
      final launch = await _Launch.start(dir);
      await disk.write(_record(at: DateTime.now()));
      final confirmed = await confirmedBefore();
      await launch.onDeletedAccount(_alice);
      expect(await launch.file.exists(), isFalse);
      expect(await confirmed.read(), isNull);
      await launch.close();
    });

    test('and it is forgotten even when the local erase fails', () async {
      final launch = await _Launch.start(dir);
      await disk.write(_record(at: DateTime.now()));
      final confirmed = await confirmedBefore('not-a-uuid');
      // A user ID that is not a UUID makes the local erase refuse.
      await launch
          .onDeletedAccount('not-a-uuid')
          .then<void>((_) {}, onError: (Object _) {});
      expect(await launch.file.exists(), isFalse);
      expect(await confirmed.read(), isNull);
      await launch.close();
    });

    test('another person\'s deleted account keeps the confirmation', () async {
      final launch = await _Launch.start(dir);
      final confirmed = await confirmedBefore();
      await launch.onDeletedAccount(_bob);
      expect((await confirmed.read())?.userId, _alice);
      await launch.close();
    });

    test('a sign-out with removal that was cut is forgotten at the next start, '
        'nobody else is', () async {
      await Directory(
        '${dir.path}/accounts/$_bob.removing-1',
      ).create(recursive: true);
      final confirmed = await confirmedBefore();
      final first = await _Launch.start(dir);
      await first.close();
      // The start does not wait for its clear.
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect((await confirmed.read())?.userId, _alice);

      await Directory(
        '${dir.path}/accounts/$_alice.removing-1',
      ).create(recursive: true);
      final second = await _Launch.start(dir, signedInAs: null);
      await _until(() async => (await confirmed.read()) == null);
      await second.close();
    });

    testWidgets('account deletion from the account page forgets it too', (
      tester,
    ) async {
      final launch = (await tester.runAsync(() => _Launch.start(dir)))!;
      await tester.runAsync(() => disk.write(_record(at: DateTime.now())));
      await tester.pumpWidget(
        MaterialApp(home: Builder(builder: launch.connection.pageBuilder)),
      );
      await tester.pumpAndSettle();
      final page = tester.widget<MotionAccountPage>(
        find.byType(MotionAccountPage),
      );
      final confirmed = (await tester.runAsync(confirmedBefore))!;
      await tester.runAsync(() => page.clearLocalData!(_alice));
      expect(await tester.runAsync(() => launch.file.exists()), isFalse);
      expect(await tester.runAsync(confirmed.read), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(launch.close);
    });
  });

  group('forgetting before an account erase', () {
    test('the erase starts at once and is never delayed by the file', () async {
      final gate = Completer<void>();
      final cache = MotionMembershipCache(store: _SlowClearStore(gate));
      var erased = false;
      final done = forgetMembershipThen<void>(cache, () async {
        erased = true;
      });
      expect(
        erased,
        isTrue,
        reason: 'Core\'s erase publishes its denial synchronously',
      );
      var finished = false;
      unawaited(done.then((_) => finished = true));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(
        finished,
        isFalse,
        reason: 'still waits for the remembered answer to be forgotten',
      );
      gate.complete();
      await done;
      expect(finished, isTrue);
    });

    test('a failing erase still reaches the caller after the forget', () async {
      final gate = Completer<void>()..complete();
      final store = _SlowClearStore(gate);
      final cache = MotionMembershipCache(store: store);
      await expectLater(
        forgetMembershipThen<void>(cache, () async => throw StateError('x')),
        throwsA(isA<StateError>()),
      );
      expect(store.cleared, 1);
    });
  });

  test(
    'a confirmation that cannot be cleared does not stop the erase',
    () async {
      var erased = false;
      await forgetMembershipThen<void>(
        MotionMembershipCache(store: _SlowClearStore(Completer()..complete())),
        () async => erased = true,
        forgetConfirmation: () async => throw const FileSystemException('x'),
      );
      expect(erased, isTrue);
    },
  );

  test('a clear that never ends does not hold up the deletion', () async {
    await forgetMembershipThen<void>(
      MotionMembershipCache(store: _SlowClearStore(Completer()..complete())),
      () async {},
      forgetConfirmation: () => Completer<void>().future,
    ).timeout(const Duration(seconds: 10));
  });

  group('a file that cannot be trusted', () {
    test('is ignored: the server is asked, the file is repaired', () async {
      await File(
        '${dir.path}/ostinato.membership.v1.json',
      ).writeAsString('{ not json');
      final launch = await _Launch.start(dir);
      expect(await launch.runtime.account.cachedMembershipStatus(), isNull);
      final status = await launch.runtime.account.membershipStatus();
      expect(status.active, isTrue);
      expect(status.fromCache, isFalse);
      expect(launch.server.membershipCalls, 1);
      await _until(() async => (await launch.stored()) != null);
      await launch.close();
    });

    test('an error is never remembered', () async {
      final server = _Server()..failing = true;
      final launch = await _Launch.start(dir, server: server);
      await expectLater(
        launch.runtime.account.membershipStatus(),
        throwsA(isA<Object>()),
      );
      expect(await launch.runtime.account.cachedMembershipStatus(), isNull);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(await launch.file.exists(), isFalse);
      server.failing = false;
      expect((await launch.runtime.account.membershipStatus()).active, isTrue);
      expect(server.membershipCalls, 2, reason: 'the failure did not stick');
      await _until(() async => (await launch.stored()) != null);
      await launch.close();
    });
  });

  group('paid content opens from the remembered answer', () {
    var otherwiseCalls = 0;
    Future<bool> otherwise() async {
      otherwiseCalls++;
      return false;
    }

    setUp(() => otherwiseCalls = 0);

    Future<bool> ask(_Launch l) => paidAccessFromRemembered(
      l.runtime.account,
      salesAvailable: true,
      otherwise: otherwise,
    );

    test('at once, while the server is still being asked', () async {
      final server = _Server()..gate = Completer<void>();
      await disk.write(
        _record(at: DateTime.now().subtract(const Duration(days: 3))),
      );
      final launch = await _Launch.start(dir, server: server);
      expect(await ask(launch).timeout(const Duration(seconds: 1)), isTrue);
      expect(otherwiseCalls, 0);
      await _until(() async => server.membershipCalls == 1);
      server.gate!.complete();
      // The background answer renews the remembered time.
      await _until(() async {
        final r = await launch.stored();
        return r != null &&
            DateTime.now().difference(r.verifiedAt) <
                const Duration(minutes: 1);
      });
      await launch.close();
    });

    test('a "no" from the server locks the NEXT start, not this one', () async {
      final server = _Server()..active = false;
      await disk.write(
        _record(at: DateTime.now().subtract(const Duration(days: 3))),
      );
      final launch = await _Launch.start(dir, server: server);
      expect(await ask(launch), isTrue, reason: 'this start opens at once');
      await _until(() async => (await launch.stored())?.active == false);
      expect(await ask(launch), isFalse, reason: 'the next start is locked');
      expect(otherwiseCalls, 1);
      await launch.close();
    });

    test('a "no" is remembered too: Core\'s gate, asked right after the app, '
        'does not wait for the server again (O2-065)', () async {
      final server = _Server()..active = false;
      final launch = await _Launch.start(dir, server: server);
      expect(await launch.runtime.account.hasActiveMembership(), isFalse);
      expect(server.membershipCalls, 1);
      server.gate = Completer<void>();
      expect(
        await launch.runtime.account.hasActiveMembership().timeout(
          const Duration(seconds: 1),
        ),
        isFalse,
      );
      expect(server.membershipCalls, 1);
      await launch.close();
    });

    test('offline: the remembered answer holds', () async {
      final server = _Server()..failing = true;
      await disk.write(
        _record(at: DateTime.now().subtract(const Duration(days: 6))),
      );
      final launch = await _Launch.start(dir, server: server);
      expect(await ask(launch), isTrue);
      await _until(() async => server.membershipCalls >= 1);
      expect(
        await ask(launch),
        isTrue,
        reason: 'a failed check forgets nothing',
      );
      expect(otherwiseCalls, 0);
      await launch.close();
    });

    for (final status in [401, 403]) {
      test('a server refusal ($status) forgets the answer: the NEXT start '
          'takes the existing path', () async {
        final server = _Server()
          ..failing = true
          ..failStatus = status;
        await disk.write(
          _record(at: DateTime.now().subtract(const Duration(days: 3))),
        );
        final launch = await _Launch.start(dir, server: server);
        expect(await ask(launch), isTrue, reason: 'this start opens at once');
        await _until(() async => !await launch.file.exists());
        expect(
          await ask(launch),
          isFalse,
          reason: 'a refusal is not "offline": nothing stays remembered',
        );
        expect(otherwiseCalls, 1);
        await launch.close();
      });
    }

    test('a record older than seven days no longer opens anything', () async {
      final server = _Server()..failing = true;
      await disk.write(
        _record(at: DateTime.now().subtract(const Duration(days: 8))),
      );
      final launch = await _Launch.start(dir, server: server);
      expect(await ask(launch), isFalse);
      expect(otherwiseCalls, 1);
      await launch.close();
    });

    test(
      'a remembered "no", nothing remembered or signed out: normal path',
      () async {
        final noRecord = await _Launch.start(dir);
        expect(await ask(noRecord), isFalse);
        await noRecord.close();

        await disk.write(_record(active: false, at: DateTime.now()));
        final no = await _Launch.start(dir);
        expect(await ask(no), isFalse);
        await no.close();

        await disk.write(_record(at: DateTime.now()));
        final out = await _Launch.start(dir, signedInAs: null);
        expect(await ask(out), isFalse);
        expect(otherwiseCalls, 3);
        await out.close();
      },
    );

    test('someone else\'s remembered answer opens nothing', () async {
      await disk.write(_record(user: _bob, at: DateTime.now()));
      final launch = await _Launch.start(dir);
      expect(await ask(launch), isFalse);
      expect(otherwiseCalls, 1);
      await launch.close();
    });

    test(
      'sales closed: the existing rule decides, remembered or not',
      () async {
        await disk.write(_record(at: DateTime.now()));
        final launch = await _Launch.start(dir);
        final result = await paidAccessFromRemembered(
          launch.runtime.account,
          salesAvailable: false,
          otherwise: otherwise,
        );
        expect(result, isFalse);
        expect(otherwiseCalls, 1);
        await launch.close();
      },
    );

    test('the app\'s own paid-access read uses it', () async {
      final server = _Server()..gate = Completer<void>();
      await disk.write(
        _record(at: DateTime.now().subtract(const Duration(days: 2))),
      );
      final launch = await _Launch.start(dir, server: server);
      final answer = await launch.connection.hasPaidAccess!().timeout(
        const Duration(seconds: 1),
      );
      expect(answer, isTrue);
      server.gate!.complete();
      await _untilRenewed(launch);
      await launch.close();
    });

    test('the lesson gate uses it', () async {
      final server = _Server()..gate = Completer<void>();
      await disk.write(
        _record(at: DateTime.now().subtract(const Duration(days: 2))),
      );
      final launch = await _Launch.start(dir, server: server);
      // The remembered-answer path never touches the context.
      final lesson = await launch.connection.requirePaidAccess!(_NoContext())
          .timeout(const Duration(seconds: 1));
      expect(lesson, isTrue);
      server.gate!.complete();
      await _untilRenewed(launch);
      await launch.close();
    });
  });
}
