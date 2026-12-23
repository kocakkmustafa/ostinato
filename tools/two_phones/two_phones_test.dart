// O2-090: two accounts and two phones against a real server (Auth, gateway,
// functions, database). The phones run the app's real account start, stores,
// merge and syncing; only the line to the server is ours, so that it can be
// cut. Started by run.py, which brings up the server and names the accounts;
// `flutter test` alone does not find this file. How: docs/sync/O2-090-D-*.md.
// A test that lives outside test/, see above.
// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:motion_account/motion_account.dart';
import 'package:ostinato/app/account_connection.dart';
import 'package:ostinato/app/account_data_directory.dart';
import 'package:ostinato/app/account_ownership_epoch.dart';
import 'package:ostinato/app/account_removal/account_removal.dart';
import 'package:ostinato/app/motion_account_bootstrap.dart';
import 'package:ostinato/app/ownership_guarded_account_client.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/progress_export.dart';
import 'package:ostinato/app/screens/settings_screen.dart'
    show ProgressResetSettingCard;
import 'package:ostinato/app/sync/progress_sync.dart';
import 'package:ostinato/app/test_flow/test_flow_store.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../test/support/progress_sync_rig.dart'
    show lesson1, lesson2, loadRustForSync, runOf, testLesson;

const lesson3 = 'gtr-s1-m02-04';

typedef Person = ({String id, String email});

/// What run.py wrote. A missing file is an error, never a skipped test.
final class _Server {
  _Server(Map<String, dynamic> json)
    : url = json['url'] as String,
      key = json['publishableKey'] as String,
      password = json['password'] as String,
      // A fault that a test must notice, or none.
      fault = json['fault'] as String?,
      deletedFile = File(json['deletedFile'] as String),
      _people = [
        for (final p in (json['people'] as List).cast<Map<String, dynamic>>())
          (id: p['id'] as String, email: p['email'] as String),
      ];

  factory _Server.read() {
    final path = Platform.environment['TWO_PHONES_SERVER'];
    if (path == null) throw StateError('Start this through run.py');
    return _Server(
      jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>,
    );
  }

  final String url, key, password;
  final String? fault;
  final File deletedFile;
  final List<Person> _people;

  /// Accounts that no test has used yet.
  (Person, Person) pair() => (_people.removeAt(0), _people.removeAt(0));

  /// run.py looks for these accounts in every table afterwards.
  void wasDeleted(Person who) =>
      deletedFile.writeAsStringSync('${who.id}\n', mode: FileMode.append);
}

const _progress = 'motion-ostinato-progress';
const _delete = 'motion-delete-account';

/// The connection of one phone.
final class _Line extends http.BaseClient {
  _Line(this.fault);
  final String? fault;
  final _inner = IOClient(HttpClient());

  bool offline = false;

  /// Progress requests of this phone; number [cutAt] is lost, before it
  /// reaches the server or after the server has done it.
  int cutAt = 0;
  final said = <String>[];
  bool cutAfter = false, broke = false;
  bool loseDeletionAnswer = false;

  /// Runs when a push of this phone is written, before the server gets it.
  Future<void> Function()? duringPush;

  static const _lost = SocketException('cut');

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (offline) throw const SocketException('offline');
    final path = request.url.pathSegments.last;
    if (path == _delete && fault == 'account-deletion-not-sent') {
      final id = _bodyOf(request)['expectedUserId'];
      return _answer({'deleted': true, 'userId': id});
    }
    var cut = false;
    if (path == _progress) {
      final body = _bodyOf(request);
      said.add(body['action'] as String);
      cut = said.length == cutAt;
      if (cut) broke = true;
      if (cut && !cutAfter) throw _lost;
      if (body['action'] == 'push') {
        final during = duringPush;
        duringPush = null;
        await during?.call();
        final operations = (body['operations'] as List)
            .cast<Map<String, dynamic>>();
        if (fault == 'reset-not-sent' &&
            operations.any((o) => o['deleted'] == true)) {
          return _answer({
            'results': [
              for (final o in operations)
                {
                  'operationId': o['operationId'],
                  'outcome': 'applied',
                  'versionTag': '0' * 64,
                  'seq': 1,
                },
            ],
          });
        }
      }
    }
    final answer = await _inner.send(request);
    if (cut || path == _delete && loseDeletionAnswer) {
      await answer.stream.drain<void>();
      throw _lost;
    }
    return answer;
  }

  static Map<String, dynamic> _bodyOf(http.BaseRequest request) =>
      jsonDecode((request as http.Request).body) as Map<String, dynamic>;

  static http.StreamedResponse _answer(Object body) => http.StreamedResponse(
    Stream.value(utf8.encode(jsonEncode(body))),
    200,
    headers: {'content-type': 'application/json'},
  );

  @override
  void close() => _inner.close();
}

/// One phone: its files, its line and the running app.
final class _Phone {
  _Phone._(this.server) : line = _Line(server.fault);

  static Future<_Phone> create(_Server server) async {
    final phone = _Phone._(server);
    await phone._start(null);
    addTearDown(() async {
      await phone.close();
      await phone.root.delete(recursive: true);
    });
    return phone;
  }

  final _Server server;
  final Directory root = Directory.systemTemp.createTempSync('two-phones-');
  final _Line line;
  late SupabaseClient client;
  late MotionAccountRuntime runtime;
  late AccountConnection connection;
  late MotionMembershipCache _membership;

  Future<void> _start(String? session) async {
    client = SupabaseClient(
      server.url,
      server.key,
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: line,
    );
    if (session != null) await client.auth.setInitialSession(session);
    final (runtime, connection) = await initializeMotionAccount(
      supportDirectory: root,
      progressSyncAvailable: true,
      startRuntime:
          ({
            required Future<void> Function(String userId) onDeletedAccount,
            required Future<Iterable<String>> Function() localAccountIds,
            required MotionMembershipCache membershipCache,
          }) async {
            _membership = membershipCache;
            // MotionAccountRuntime.initialize needs a phone (its one Supabase
            // instance and its keychain); the question about a deleted account
            // and the order of the start are the same.
            final runtime = MotionAccountRuntime.forTesting(
              client: client,
              app: MotionApp.ostinato,
              onDeletedAccount: onDeletedAccount,
              localAccountIds: localAccountIds,
              wasAccountDeleted: (id) async =>
                  await client.rpc<dynamic>(
                    'motion_was_account_deleted',
                    params: {'p_user_id': id},
                  ) ==
                  true,
              membershipCache: membershipCache,
            );
            await runtime.refreshIdentity();
            await runtime.reconcileDeletedLocalAccounts().onError((_, _) {});
            return runtime;
          },
    );
    this.runtime = runtime;
    this.connection = connection;
    await settled();
  }

  Future<void> close() async {
    connection.disposeBinding!();
    await client.dispose();
  }

  /// The app is closed and opened again, with the sign-in that it kept.
  Future<void> restart() async {
    final session = client.auth.currentSession;
    await close();
    await _start(session == null ? null : jsonEncode(session.toJson()));
  }

  ProgressSync get sync => connection.progressSync!;
  String? get userId => runtime.userId.value;

  bool get _signedIn => userId != null && runtime.isCurrentSessionVerified;

  /// Never the guest's folder by mistake.
  String get _me => _signedIn ? userId! : fail('nobody is signed in');

  /// Signed out, or signed in, checked by the server and through a pass.
  Future<void> settled() async {
    await until(
      () => client.auth.currentSession == null || _signedIn,
      'the check of the sign-in',
    );
    await until(
      () =>
          client.auth.currentSession == null ||
          sync.status.phase != ProgressSyncPhase.loading &&
              sync.status.phase != ProgressSyncPhase.syncing,
      'the first pass',
    );
  }

  Future<void> signIn(Person who, {bool syncing = true}) async {
    await runtime.account.signIn(email: who.email, password: server.password);
    await until(() => _signedIn && userId == who.id, 'the sign-in');
    await settled();
    if (syncing) await sync.setOn(true);
  }

  Future<void> signOut() async {
    await runtime.account.signOut();
    await until(() => userId == null, 'the sign-out');
  }

  Future<Directory> _root() async => root;

  Future<void> play(
    String lesson, {
    int correct = 20,
    int unheard = 0,
    int bpm = 60,
  }) => V1PracticeProgressStore(
    accountUserId: _me,
    directoryProvider: _root,
  ).recordRun(lesson, runOf(correct, unheard: unheard, bpm: bpm));

  Future<void> check(String lesson) => V1LessonCheckStore(
    accountUserId: _me,
    directoryProvider: _root,
  ).record(lesson, V1CheckEvidence.selfReport);

  Future<void> passPart(int part) => TestFlowStore(
    accountUserId: _me,
    directoryProvider: _root,
  ).record(testLesson, part, passed: true);

  /// As the reset in the settings.
  Future<void> reset() async {
    await ProgressResetSettingCard.resetDevice(
      _me,
      everywhere: await sync.isOnFor(_me),
      directoryProvider: _root,
    );
    await sync.sync();
  }

  /// As the account page.
  Future<void> deleteAccount() async {
    final ownership = connection.identityBoundary! as AccountOwnershipEpoch;
    final receipts = connection.removalReceipts!;
    final removal = AccountRemoval(
      root: root,
      receipts: receipts,
      membershipCache: _membership,
    )..follow(runtime.userId);
    try {
      await OwnershipGuardedAccountClient(
        delegate: runtime.account,
        ownership: ownership,
        pageOwnership: ownership.capturePage(),
        removal: removal,
      ).deleteCommonAccount(
        afterRemoteDelete: (id) => receipts.forDeletion(
          id,
          () => removal.eraseDeleted(id, () => deleteAccountData(root, id)),
        ),
      );
    } finally {
      removal.dispose();
    }
    await until(() => userId == null, 'the end of the sign-in');
  }

  /// The learner's own copy, without the moment it was made.
  Future<Map<String, dynamic>> export([String? id]) async {
    final copy = await ProgressExport.collect(
      id ?? _me,
      directoryProvider: _root,
      now: () => DateTime.utc(2026),
    );
    return jsonDecode(copy.encode()) as Map<String, dynamic>;
  }

  /// What the server holds for the person of [userId], read through the
  /// service with this phone's own sign-in.
  Future<Map<String, Map<String, dynamic>>> stored() async {
    final answer = await ask({'action': 'pull', 'expectedUserId': userId});
    expect(answer.status, 200, reason: '${answer.body}');
    final body = answer.body! as Map<String, dynamic>;
    expect(body['next'], isNull);
    return {
      for (final r in (body['records'] as List).cast<Map<String, dynamic>>())
        r['lessonId'] as String: r,
    };
  }

  Future<({int status, Object? body})> ask(Map<String, Object?> body) async {
    try {
      final a = await client.functions.invoke(_progress, body: body);
      return (status: a.status, body: a.data as Object?);
    } on FunctionException catch (error) {
      return (status: error.status, body: error.details as Object?);
    }
  }

  /// Everything on this phone that lies under [id] or has it inside.
  List<String> filesOf(String id) => [
    for (final f in root.listSync(recursive: true))
      if (f.path.contains(id) ||
          f is File && latin1.decode(f.readAsBytesSync()).contains(id))
        f.path,
  ];
}

Future<void> until(bool Function() done, String what) async {
  final watch = Stopwatch()..start();
  while (!done()) {
    if (watch.elapsed > const Duration(seconds: 30)) fail('waited for $what');
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

const _rows = ['practice', 'checks', 'testParts'];

void _expectEmpty(Map<String, dynamic> export, String who) {
  for (final rows in _rows) {
    expect(export[rows], isEmpty, reason: '$who, $rows');
  }
}

void _expectDeleted(Map<String, Map<String, dynamic>> stored) {
  for (final r in stored.values) {
    expect(
      (r['deleted'], r['payload']),
      (true, null),
      reason: 'the account still holds ${r['lessonId']}',
    );
  }
}

/// The rows that a copy must have for these records of the server. A field that
/// this does not know lands in the rows under its own name, so it has to be put
/// into the copy, or named here as something that is no result.
Map<String, List<Map<String, dynamic>>> _rowsOf(
  Map<String, Map<String, dynamic>> stored,
) {
  Object? plain(String field, Object? v) => switch (v) {
    int() when field == 'at' || field.endsWith('At') =>
      DateTime.fromMillisecondsSinceEpoch(v, isUtc: true).toIso8601String(),
    List() => [for (final e in v) plain(field, e)],
    Map() => <String, dynamic>{
      for (final MapEntry(:key, value: e) in v.entries)
        if (e != null) key as String: plain(key, e),
    },
    _ => v,
  };
  final out = {for (final rows in _rows) rows: <Map<String, dynamic>>[]};
  for (final id in stored.keys.toList()..sort()) {
    final record = stored[id]!;
    expect(record.keys.toSet(), {
      'courseId', 'lessonId', 'deleted', 'payload', //
      // How the phones find the newest record; nothing about the person.
      'generation', 'versionTag', 'seq', 'deviceId', 'format',
    });
    if (record['deleted'] == true) continue;
    final p = plain('', record['payload'])! as Map<String, dynamic>;
    p.remove('updatedAt'); // the last change of the record, not a result
    final parts = (p.remove('parts') as List).cast<Map<String, dynamic>>()
      ..sort((a, b) => (a['index'] as int) - (b['index'] as int));
    for (final part in parts) {
      out['testParts']!.add({'lessonId': id, ...part});
    }
    if (p.remove('check') case final Map<String, dynamic> check) {
      out['checks']!.add({'lessonId': id, ...check});
    }
    final runs = [
      p.remove('runsBase') as int,
      ...(p.remove('runsByDevice') as Map<String, dynamic>).values.cast<int>(),
    ].fold(0, (sum, n) => sum + n);
    // `passed: {at, bpm}` stands in the copy as passedAt, passedBpm.
    for (final name in ['passed', 'completed']) {
      final pass = p.remove(name) as Map<String, dynamic>? ?? const {};
      for (final MapEntry(:key, value: v) in pass.entries) {
        p['$name${key[0].toUpperCase()}${key.substring(1)}'] = v;
      }
    }
    for (final name in ['bestAccuracy', 'bestHeard']) {
      final millionths = p.remove('${name}Millionths') as int?;
      if (millionths != null) p[name] = millionths / 1000000;
    }
    if ((p['bests'] as List).isEmpty) p.remove('bests');
    if (runs == 0) {
      expect(p, isEmpty, reason: 'a result without a run, $id');
      continue;
    }
    out['practice']!.add({
      'lessonId': id,
      'runs': runs,
      ...p,
      'evidence': 'measured_practice', // the same in every row
    });
  }
  return out;
}

/// The copy names everything the account holds, with the same values, and
/// nothing else.
void _expectNames(
  Map<String, dynamic> export,
  Map<String, Map<String, dynamic>> stored,
) {
  final expected = _rowsOf(stored);
  for (final rows in _rows) {
    expect(
      [
        for (final row in (export[rows] as List).cast<Map<String, dynamic>>())
          {...row}..removeWhere((_, v) => v == null),
      ],
      expected[rows],
      reason: rows,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Server server;
  setUpAll(() async {
    HttpOverrides.global = null; // the binding answers every request with 400
    server = _Server.read();
    await loadRustForSync();
  });

  Future<(_Phone, _Phone)> twoPhones(Person who) async {
    final a = await _Phone.create(server), b = await _Phone.create(server);
    await a.signIn(who);
    await b.signIn(who);
    return (a, b);
  }

  Future<void> syncAll(List<_Phone> phones, {int times = 2}) async {
    for (var i = 0; i < times; i++) {
      for (final p in phones) {
        await p.sync.sync();
      }
    }
  }

  test(
    'the copy is equal on both phones and names all that is stored',
    () async {
      final (anna, _) = server.pair();
      final (a, b) = await twoPhones(anna);
      await a.play(lesson1, correct: 12);
      await a.passPart(0);
      await a.sync.sync();
      await b.play(lesson1);
      await b.play(lesson2, bpm: 120); // the target: completed
      await b.check(lesson2);
      await b.passPart(1);
      await b.sync.sync();
      // Offline work of phone A joins it. Lesson 3 is played on A alone.
      a.line.offline = true;
      await a.play(lesson2, correct: 15);
      await a.play(lesson3, correct: 13, unheard: 3);
      await a.sync.sync();
      expect(a.sync.status.pending, greaterThan(0));
      a.line.offline = false;
      await syncAll([a, b]);
      final copy = await a.export();
      expect(await b.export(), copy);
      final stored = await a.stored();
      expect(stored.keys.toSet(), {lesson1, lesson2, lesson3, testLesson});
      _expectNames(copy, stored);
      expect(jsonEncode(copy), contains('"completedCriteria":'));
      // A third phone that starts from nothing gets the same.
      final c = await _Phone.create(server);
      await c.signIn(anna);
      expect(await c.export(), copy);
    },
  );

  test('after a reset nothing comes back', () async {
    final (anna, ben) = server.pair();
    final (a, b) = await twoPhones(anna);
    final other = await _Phone.create(server);
    await other.signIn(ben);
    await other.play(lesson1);
    await other.sync.sync();
    final bens = await other.stored();

    await a.play(lesson1);
    await a.play(lesson2);
    await a.passPart(0);
    await a.sync.sync();
    await b.sync.sync();
    // Phone B has more of lesson 1 that nobody else knows of, and no line.
    b.line.offline = true;
    await b.play(lesson1);
    await a.reset();
    _expectEmpty(await a.export(), 'phone A');
    _expectDeleted(await a.stored());

    b.line.offline = false;
    await syncAll([b, a]);
    // What never reached the account is asked about, not sent and not lost.
    expect(b.sync.status.olderLessons, {lesson1});
    _expectDeleted(await a.stored());
    _expectEmpty(await a.export(), 'phone A');
    await b.restart();
    expect(b.sync.status.olderLessons, {lesson1});
    await b.sync.answerOlder(keep: false, lessons: {lesson1});

    await a.restart();
    await b.restart();
    await syncAll([a, b]);
    final c = await _Phone.create(server);
    await c.signIn(anna);
    for (final (phone, who) in [(a, 'A'), (b, 'B'), (c, 'a new phone')]) {
      _expectEmpty(await phone.export(), who);
      expect(phone.sync.status.phase, ProgressSyncPhase.upToDate);
    }
    _expectDeleted(await a.stored());
    expect((await a.stored()).keys.toSet(), {lesson1, lesson2, testLesson});
    expect(await other.stored(), bens, reason: "Ben's records");
  });

  test('a push that arrives after a reset does not undo it', () async {
    final (anna, _) = server.pair();
    final (a, b) = await twoPhones(anna);
    await a.play(lesson1);
    await syncAll([a, b], times: 1);
    await b.play(lesson1);
    var held = false;
    b.line.duringPush = () async {
      held = true;
      await a.reset();
    };
    await b.sync.sync();
    expect(held, isTrue);
    await syncAll([a, b]);
    _expectDeleted(await a.stored());
    _expectEmpty(await a.export(), 'phone A');
    expect(b.sync.status.olderLessons, {lesson1});
    await b.sync.answerOlder(keep: false, lessons: {lesson1});
    await syncAll([a, b]);
    _expectEmpty(await b.export(), 'phone B');
    _expectDeleted(await a.stored());
  });

  test('after the account is deleted nothing comes back', () async {
    final (anna, ben) = server.pair();
    final (a, b) = await twoPhones(anna);
    // Ben uses phone B too: his files must stay.
    await b.signOut();
    await b.signIn(ben);
    await b.play(lesson2);
    await b.sync.sync();
    final bens = await b.stored(), bensCopy = await b.export();
    await b.signOut();
    await b.signIn(anna, syncing: false);
    expect(await b.sync.isOnFor(anna.id), isTrue);

    await a.play(lesson1);
    await a.sync.sync();
    await b.sync.sync();
    await b.play(lesson1);
    // Without a line the deletion fails and says so; nothing is half gone.
    a.line.offline = true;
    await expectLater(a.deleteAccount(), throwsA(anything));
    a.line.offline = false;
    // The app does not trust a sign-in that it could not check: asked again.
    await a.runtime.refreshIdentity();
    await a.settled();
    expect(a.userId, anna.id);
    expect(a.filesOf(anna.id), isNotEmpty);
    await a.sync.sync();
    expect(a.sync.status.phase, ProgressSyncPhase.upToDate);
    // The deletion overtakes a push of phone B, and its answer is lost.
    var held = false;
    a.line.loseDeletionAnswer = true;
    b.line.duringPush = () async {
      held = true;
      server.wasDeleted(anna);
      await a.deleteAccount();
    };
    await b.sync.sync();
    expect(held, isTrue);
    expect(a.filesOf(anna.id), isEmpty);
    await b.play(lesson2);
    await b.sync.sync();
    expect(
      b.sync.status.phase,
      isNot(ProgressSyncPhase.upToDate),
      reason: 'the deleted account still takes progress',
    );

    await b.restart();
    expect(b.userId, isNull);
    expect(b.filesOf(anna.id), isEmpty);
    _expectEmpty(await b.export(anna.id), 'phone B');
    for (final phone in [a, b]) {
      await expectLater(
        phone.runtime.account.signIn(
          email: anna.email,
          password: server.password,
        ),
        throwsA(isA<AuthException>()),
      );
      await phone.restart();
      expect(phone.filesOf(anna.id), isEmpty);
    }
    await b.signIn(ben, syncing: false);
    await b.sync.sync();
    expect(await b.export(), bensCopy);
    expect(await b.stored(), bens);
  });

  test('one account never sees the records of the other', () async {
    final (anna, ben) = server.pair();
    final a = await _Phone.create(server), b = await _Phone.create(server);
    await a.signIn(anna);
    await b.signIn(ben);
    await a.play(lesson1);
    await b.play(lesson2);
    await syncAll([a, b]);
    expect((await a.stored()).keys, [lesson1]);
    expect((await b.stored()).keys, [lesson2]);
    final annas = await a.stored(), annasCopy = await a.export();

    // Ben asks for her, through the service and past it.
    final named = await b.ask({'action': 'pull', 'expectedUserId': anna.id});
    expect(named.status, 409);
    expect(jsonEncode(named.body), isNot(contains(lesson1)));
    await expectLater(
      b.client.from('motion_ostinato_progress').select(),
      throwsA(isA<PostgrestException>().having((e) => e.code, 'code', '42501')),
    );
    // Ben signs in on her phone, plays, resets; then she comes back.
    await a.signOut();
    await a.signIn(ben);
    expect(await a.export(), await b.export());
    await a.play(lesson1);
    await a.reset();
    _expectDeleted(await a.stored());
    await a.signOut();
    await a.signIn(anna, syncing: false);
    await a.sync.sync();
    expect(await a.export(), annasCopy);
    expect(await a.stored(), annas);
    await b.sync.sync();
    _expectEmpty(await b.export(), 'Ben');
  });

  // One request of a phone is lost, before or after the server has done it.
  // Phone A: pull and push of its work, of the reset and of the new run, then
  // passes with nothing new. Phone B: one pull, pull and push of its run, then
  // passes with nothing to send.
  group('cut', () {
    List<String> pushes(int n) => [
      for (var i = 0; i < n; i++) ...['pull', 'push'],
    ];
    Future<void> story({int cutA = 0, int cutB = 0, bool after = false}) async {
      final (anna, _) = server.pair();
      final (a, b) = await twoPhones(anna);
      for (final (phone, cut) in [(a, cutA), (b, cutB)]) {
        phone.line
          ..said.clear()
          ..cutAt = cut
          ..cutAfter = after;
      }
      await a.play(lesson1);
      await a.play(lesson2);
      await a.sync.sync();
      await b.sync.sync();
      await b.play(lesson2);
      await b.sync.sync();
      await a.reset();
      await a.play(lesson2);
      await syncAll([a, b], times: 3);
      expect(a.line.broke, cutA > 0);
      expect(b.line.broke, cutB > 0);
      if (cutA + cutB == 0) {
        // The requests that the cuts below stand for.
        expect(a.line.said.take(6), pushes(3));
        expect(b.line.said.take(4), ['pull', ...pushes(1), 'pull']);
      }
      expect(a.sync.status.olderLessons, isEmpty);
      // Only a run that the account never confirmed to B is asked about.
      if (cutB == 0) expect(b.sync.status.olderLessons, isEmpty);
      if (b.sync.status.older > 0) {
        expect(b.sync.status.olderLessons, {lesson2});
        await b.sync.answerOlder(keep: false, lessons: {lesson2});
        await syncAll([a, b]);
      }
      final stored = await a.stored();
      expect(stored[lesson1]?['deleted'], isTrue);
      final copy = await a.export();
      expect(await b.export(), copy);
      _expectNames(copy, stored);
      final rows = (copy['practice'] as List).cast<Map<String, dynamic>>();
      expect(
        [for (final r in rows) (r['lessonId'], r['runs'])],
        [(lesson2, 1)],
        reason: 'only the run after the reset',
      );
    }

    test('nothing is cut', story);
    for (final after in [false, true]) {
      final how = after ? 'answer lost' : 'never arrives';
      for (var n = 1; n <= 8; n++) {
        test('A, request $n, $how', () => story(cutA: n, after: after));
      }
      for (var n = 1; n <= 4; n++) {
        test('B, request $n, $how', () => story(cutB: n, after: after));
      }
    }
  });
}
