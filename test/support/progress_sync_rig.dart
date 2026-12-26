import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart'
    show ExternalLibrary;
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/practice/loop/practice_marks.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';
import 'package:ostinato/app/screens/settings_screen.dart'
    show ProgressResetSettingCard;
import 'package:ostinato/app/sync/account_progress.dart';
import 'package:ostinato/app/sync/progress_sync.dart';
import 'package:ostinato/app/test_flow/test_flow_store.dart';
import 'package:ostinato/src/rust/frb_generated.dart';

import 'rust_host_library.dart';

const anna = 'aaaaaaaa-0000-4000-8000-000000000001';
const ben = 'bbbbbbbb-0000-4000-8000-000000000002';
const lesson1 = 'gtr-s1-m02-02';
const lesson2 = 'gtr-s1-m02-03';
const testLesson = 'gtr-s1-test';

/// A test whose parts the learner checks alone (O2-116 P3).
const ownTestLesson = 'gtr-s2-test';
final syncDay = DateTime.utc(2026, 12, 22, 9);

Future<void> loadRustForSync() => RustLib.init(
  externalLibrary: ExternalLibrary.open(rustHostLibraryPath('ostinato_native')),
);

final _score = PracticeScore.parse(List.filled(5, 'E2 F2 G2 F2').join(' | '));

/// A run over 20 notes with [correct] of them heard as correct, the last
/// [unheard] not heard and the others heard as different notes.
PracticeRunSummary runOf(int correct, {int bpm = 60, int unheard = 0}) =>
    PracticeRunSummary.of(
      score: _score,
      outcomes: [
        for (final (i, e) in _score.events.indexed)
          NoteOutcome(
            eventIndex: e.index,
            bar: e.bar,
            pass: 0,
            mark: i < correct
                ? PracticeMark.correct
                : i < 20 - unheard
                ? PracticeMark.differentNote
                : PracticeMark.couldNotHear,
          ),
      ],
      bpm: bpm,
      openBpm: 60,
      targetBpm: 120,
      completed: true,
      loopUsed: false,
      waitUsed: false,
    );

/// What `motion-ostinato-progress` does with records (core
/// `docs/sync/O2-082-D-...`, sections 3.2 and 3.3), without its limits on rate.
final class FakeProgressService {
  final Map<String, Map<String, Map<String, Object?>>> accounts = {};
  final List<({String user, Map<String, dynamic> request})> requests = [];
  int pageSize = 100;
  int _version = 0;
  final Map<Object, String> _writtenBy = {};

  /// Answers instead of the service: null = the service answers.
  FutureOr<({int status, Object? body})?> Function(
    String user,
    Map<String, dynamic> request,
  )?
  before;

  /// Sees (or replaces, or loses) a finished answer.
  FutureOr<({int status, Object? body})> Function(
    Map<String, dynamic> request,
    ({int status, Object? body}) answer,
  )?
  after;

  Map<String, Map<String, Object?>> of(String user) => accounts[user] ??= {};

  int get pushes => requests.where((r) => r.request['action'] == 'push').length;

  Future<({int status, Object? body})> ask(
    String user,
    Map<String, Object?> sent,
  ) async {
    // Over the wire and back: nothing but JSON may get through.
    final request = jsonDecode(jsonEncode(sent)) as Map<String, dynamic>;
    requests.add((user: user, request: request));
    final instead = await before?.call(user, request);
    if (instead != null) return instead;
    final answer = request['expectedUserId'] != user
        ? (status: 409, body: {'error': 'account_changed'} as Object?)
        : request['action'] == 'pull'
        ? _pull(user, request)
        : _push(user, request);
    final body = jsonDecode(jsonEncode(answer.body)) as Object?;
    final wire = (status: answer.status, body: body);
    return await after?.call(request, wire) ?? wire;
  }

  ({int status, Object? body}) _pull(String user, Map<String, dynamic> r) {
    final after = (r['after'] as Map<String, dynamic>?)?['lessonId'] as String?;
    final keys = [
      for (final k in of(user).keys.toList()..sort())
        if (after == null || k.compareTo(after) > 0) k,
    ];
    final page = keys.take(pageSize).toList();
    return (
      status: 200,
      body: {
        'records': [for (final k in page) of(user)[k]],
        'next': keys.length > page.length
            ? {'courseId': page.last.split('-').first, 'lessonId': page.last}
            : null,
      },
    );
  }

  ({int status, Object? body}) _push(String user, Map<String, dynamic> r) => (
    status: 200,
    body: {
      'results': [
        for (final op in (r['operations'] as List).cast<Map<String, dynamic>>())
          {'operationId': op['operationId'], ...store(user, op)},
      ],
    },
  );

  Map<String, Object?> store(String user, Map<String, dynamic> op) {
    final row = of(user)[op['lessonId']];
    // The very same request again: known by its id, nothing is written.
    if (row != null && _writtenBy[row['versionTag']] == jsonEncode(op)) {
      return {
        'outcome': 'applied',
        'versionTag': row['versionTag'],
        'seq': row['seq'],
      };
    }
    if (row == null ? op['baseTag'] != null : false) {
      return {'outcome': 'conflict', 'record': null};
    }
    if (row != null &&
        (row['versionTag'] != op['baseTag'] ||
            (op['generation'] as int) < (row['generation']! as int))) {
      return {'outcome': 'conflict', 'record': row};
    }
    final tag = 'v${++_version}';
    _writtenBy[tag] = jsonEncode(op);
    of(user)[op['lessonId'] as String] = {
      for (final key in const [
        'courseId',
        'lessonId',
        'generation',
        'deleted',
        'deviceId',
        'format',
        'payload',
      ])
        key: op[key],
      'versionTag': tag,
      'seq': _version,
    };
    return {'outcome': 'applied', 'versionTag': tag, 'seq': _version};
  }

  /// All runs of a lesson as the account has them.
  int runs(String user, String lesson) {
    final p = of(user)[lesson]!['payload'] as Map<String, dynamic>;
    return (p['runsByDevice'] as Map<String, dynamic>).values.fold(
      p['runsBase'] as int,
      (sum, n) => sum + (n as int),
    );
  }
}

final class ManualTimer implements Timer {
  ManualTimer(this.delay, this._callback);
  final Duration delay;
  final void Function() _callback;
  @override
  bool isActive = true;
  @override
  int get tick => 0;
  @override
  void cancel() => isActive = false;
  void fire() {
    if (!isActive) return;
    isActive = false;
    _callback();
  }
}

/// One phone: its files, its sign-in and its running app.
final class Phone {
  Phone(this.service, {String? user = anna, Directory? copyOf})
    : directory = Directory.systemTemp.createTempSync('o2088') {
    if (copyOf != null) {
      for (final f in copyOf.listSync(recursive: true).whereType<File>()) {
        final to = File(directory.path + f.path.substring(copyOf.path.length));
        to.parent.createSync(recursive: true);
        f.copySync(to.path);
      }
    }
    if (user != null) owner.value = (userId: user, epoch: 1);
    start();
    addTearDown(() {
      sync.dispose();
      if (directory.existsSync()) directory.deleteSync(recursive: true);
    });
  }

  final FakeProgressService service;
  final Directory directory;
  final ValueNotifier<ProgressOwner?> owner = ValueNotifier(null);
  final List<ManualTimer> timers = [];
  DateTime now = syncDay;
  bool offline = false;

  /// Runs where the app waits for the merge to be ready.
  void Function()? beforeMerge;
  late ProgressSync sync;

  void start() => sync = ProgressSync(
    transport: (request) {
      if (offline) throw const SocketException('offline');
      // As the real client: the session of this moment, not of the pass.
      return service.ask(owner.value!.userId, request);
    },
    owner: () => owner.value,
    ownerChanges: owner,
    directoryProvider: () async => directory,
    now: () => now,
    startTimer: (delay, callback) {
      final timer = ManualTimer(delay, callback);
      timers.add(timer);
      return timer;
    },
    loadRequiredParts: () async => const {
      testLesson: (parts: [0, 1], own: false),
      ownTestLesson: (parts: [0, 1], own: true),
    },
    loadMerge: () async => beforeMerge?.call(),
  );

  /// The app is closed and opened again.
  Future<void> restart() async {
    await sync.sync();
    sync.dispose();
    start();
    await sync.sync();
  }

  void signIn(String? user) => owner.value = user == null
      ? null
      : (userId: user, epoch: (owner.value?.epoch ?? 1) + 1);

  ManualTimer? get timer => timers.where((t) => t.isActive).lastOrNull;

  String? get _user => owner.value?.userId;
  Future<Directory> _root() async => directory;

  V1PracticeProgressStore practice([String? user]) => V1PracticeProgressStore(
    accountUserId: user ?? _user,
    directoryProvider: _root,
  );
  V1LessonCheckStore get checks =>
      V1LessonCheckStore(accountUserId: _user, directoryProvider: _root);
  TestFlowStore get parts =>
      TestFlowStore(accountUserId: _user, directoryProvider: _root);
  AccountProgress get progress =>
      AccountProgress(_user, directoryProvider: _root);

  Future<void> play(String lesson, {int correct = 20, DateTime? at}) =>
      practice().recordRun(lesson, runOf(correct), at: at ?? syncDay);

  /// As the reset in the settings: the files, then a pass.
  Future<void> reset() async {
    await resetFiles();
    await sync.sync();
  }

  /// Answers for every lesson the card shows.
  Future<void> answerOlder({required bool keep}) =>
      sync.answerOlder(keep: keep, lessons: sync.status.olderLessons);

  Future<void> resetFiles() async => ProgressResetSettingCard.resetDevice(
    _user,
    everywhere: _user != null && await sync.isOnFor(_user!),
    directoryProvider: _root,
  );

  Future<int> runs(String lesson) async =>
      (await practice().load())[lesson]?.runs ?? 0;

  Directory get files => Directory('${directory.path}/accounts/$_user');
  File file(String name) => File('${files.path}/$name');
}
