import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';

import '../../src/rust/api.dart' show ProgressRecord;
import '../../src/rust/frb_generated.dart' show RustLib;
import '../ostinato_release_policy.dart';
import '../practice/loop/practice_progress_store.dart';
import '../practice/loop/practice_record_parts.dart' show PracticeFileHeader;
import '../practice/loop/v1_course_catalog.dart';
import 'account_progress.dart';
import 'progress_sync_state.dart';
import 'progress_wire.dart';

/// One request to `motion-ostinato-progress` with the current sign-in. Gives
/// the answer whatever its status; throws only when there was none.
typedef ProgressTransport =
    Future<({int status, Object? body})> Function(Map<String, Object?> request);

/// The verified sign-in of this moment. [epoch] changes with every sign-in,
/// sign-out and account change, also when the same person comes back.
typedef ProgressOwner = ({String userId, int epoch});

enum ProgressSyncPhase {
  /// The account's files have not been read yet.
  loading,
  off,
  syncing,
  upToDate,

  /// No connection, or the service cannot answer: tried again by itself.
  waiting,

  /// A reset that the learner has to decide about first.
  question,
  signInAgain,
  ageRequired,
  closed,

  /// A newer app wrote this account's files.
  updateApp,

  /// The files on this phone could not be read or written.
  phoneFailed,
}

/// What the settings card shows.
@immutable
final class ProgressSyncStatus {
  const ProgressSyncStatus({
    this.phase = ProgressSyncPhase.loading,
    this.on = false,
    this.lastSuccessAt,
    this.pending = 0,
    this.olderLessons = const {},
    this.resetQuestion = false,
    this.deletionPending = false,
    this.guestOffer = false,
    this.joined = 0,
    this.deletedElsewhere = 0,
    this.refused = 0,
    this.accountFull = false,
    this.newerRecords = 0,
  });

  final ProgressSyncPhase phase;
  final bool on;
  final DateTime? lastSuccessAt;

  /// Lessons that are not in the account yet.
  final int pending;

  /// Lessons that wait for an answer.
  final Set<String> olderLessons;
  int get older => olderLessons.length;
  final bool resetQuestion;

  /// A deletion that the account does not know about yet.
  final bool deletionPending;
  final bool guestOffer;

  /// What the last passes did ([ProgressSync.dismissNotes]).
  final int joined, deletedElsewhere;

  /// Lessons the service did not take, or this app does not understand.
  final int refused, newerRecords;
  final bool accountFull;

  ProgressSyncStatus withPhase(
    ProgressSyncPhase phase, {
    bool? on,
    DateTime? lastSuccessAt,
  }) => ProgressSyncStatus(
    phase: phase,
    on: on ?? this.on,
    lastSuccessAt: lastSuccessAt ?? this.lastSuccessAt,
    pending: pending,
    olderLessons: olderLessons,
    resetQuestion: resetQuestion,
    deletionPending: deletionPending,
    guestOffer: guestOffer,
    joined: joined,
    deletedElsewhere: deletedElsewhere,
    refused: refused,
    accountFull: accountFull,
    newerRecords: newerRecords,
  );
}

/// Ends a pass. [retry]: the app tries again by itself.
final class _Stop implements Exception {
  const _Stop(this.phase, {this.retry = false});
  final ProgressSyncPhase phase;
  final bool retry;
}

/// Something changed that a running pass must not go on from: the sign-in, an
/// answer or a reset.
final class _Gone implements Exception {
  const _Gone();
}

/// Keeps the progress of the signed-in account and this phone the same. Off
/// until the learner turns it on, for each account on each phone. How and why:
/// `docs/sync/O2-088-D-phone-sync.md`.
class ProgressSync extends ChangeNotifier with WidgetsBindingObserver {
  ProgressSync({
    required this.transport,
    required this.owner,
    required this.ownerChanges,
    this.directoryProvider,
    DateTime Function()? now,
    this.startTimer = Timer.new,
    this.loadRequiredParts = _catalogParts,
    this.loadMerge = _loadRust,
  }) : _now = now ?? DateTime.now {
    WidgetsBinding.instance.addObserver(this);
    ownerChanges.addListener(_onOwner);
    progressSaved.addListener(_onSaved);
    _onOwner();
  }

  final ProgressTransport transport;
  final ProgressOwner? Function() owner;
  final Listenable ownerChanges;
  final Future<Directory> Function()? directoryProvider;
  final Timer Function(Duration, void Function()) startTimer;
  final Future<RequiredParts> Function() loadRequiredParts;
  final Future<void> Function() loadMerge;
  final DateTime Function() _now;

  /// After a saved result: long enough to take several runs of one lesson
  /// together (the service allows 60 requests in 10 minutes).
  static const Duration afterSave = Duration(seconds: 30);
  static const Duration firstRetry = Duration(seconds: 30);
  static const Duration lastRetry = Duration(hours: 1);
  static const Duration answerTimeout = Duration(seconds: 30);

  /// Limits of the service: operations and characters in one request.
  static const int maxOperations = 25;
  static const int maxCharacters = 400 * 1024;

  /// A lesson that another phone keeps changing is left for the next pass.
  static const int maxRounds = 4;

  ProgressSyncStatus _status = const ProgressSyncStatus();
  ProgressSyncStatus get status => _status;

  String? _account;

  /// Raised to end a running pass: another sign-in, or syncing turned off.
  int _generation = 0;
  Timer? _timer;
  bool _savedWaits = false;
  int _failures = 0;
  Future<void>? _running;
  bool _again = false;
  bool _disposed = false;
  DateTime? _lastPass;
  RequiredParts? _required;

  /// The courses in the package that have tests with parts. A course that joins
  /// the package joins here too (test/o2_166_old_progress_test.dart).
  static const List<String> coursesWithTests = [
    'gtr',
    'ear',
    ...ostinatoOpenedCourses,
  ];

  static Future<RequiredParts> _catalogParts() async => {
    for (final course in coursesWithTests)
      for (final l in (await V1CourseCatalog.load(course: course)).lessons)
        if (l.hasTestFlow)
          l.id: [
            for (final (i, s) in l.lesson.practice.sections.indexed)
              if (s.required) i,
          ],
  };

  static Future<void> _loadRust() async {
    // ignore: invalid_use_of_internal_member
    if (RustLib.instance.initialized) return;
    await RustLib.init();
  }

  AccountProgress _progress(String? account) =>
      AccountProgress(account, directoryProvider: directoryProvider, now: _now);

  // ----------------------------------------------------------------- events

  void _onOwner() {
    final now = owner();
    _generation++;
    if (now?.userId != _account) {
      _account = now?.userId;
      _timer?.cancel();
      _timer = null;
      _savedWaits = false;
      _failures = 0;
      _lastPass = null;
      _show(const ProgressSyncStatus());
    }
    if (now != null) unawaited(sync());
  }

  void _onSaved() {
    if (!_status.on || _account == null) return;
    // A wait after a failure stays as it is: it is there to spare the service.
    if (_timer != null) return;
    _savedWaits = true;
    _wait(afterSave);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_status.on) return;
    final last = _lastPass;
    if (state == AppLifecycleState.resumed) {
      final due =
          _status.phase != ProgressSyncPhase.upToDate ||
          last == null ||
          _now().difference(last).abs() > const Duration(minutes: 1);
      if (due) unawaited(sync());
    } else if (state == AppLifecycleState.paused && _savedWaits) {
      unawaited(sync());
    }
  }

  void _wait(Duration delay) {
    _timer?.cancel();
    _timer = startTimer(delay, () {
      _timer = null;
      unawaited(sync());
    });
  }

  void _show(ProgressSyncStatus status) {
    if (_disposed) return;
    _status = status;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    ownerChanges.removeListener(_onOwner);
    progressSaved.removeListener(_onSaved);
    super.dispose();
  }

  // ----------------------------------------------------- the learner's part

  Future<void> setOn(bool on) async {
    await _answer((book) {
      book.state
        ..on = on
        ..closedUntil = null;
      // What the account holds may have changed while syncing was off.
      if (on) book.state.pulled = false;
    });
  }

  /// Read from the file: [status] may still be loading, and the sign-in may be
  /// between two checks.
  Future<bool> isOnFor(String accountUserId) =>
      _progress(accountUserId).syncIsOn;

  /// [inAccount] false: the account keeps its progress and it comes back here.
  Future<void> answerReset({required bool inAccount}) => _answer(
    (book) => book.state.reset = inAccount ? PendingReset.delete : null,
  );

  /// [lessons] are those the learner was asked about: a pass may have found
  /// more since then.
  Future<void> answerOlder({
    required bool keep,
    required Set<String> lessons,
  }) async {
    await _answer(
      (book) => keep ? book.keepOlder(lessons) : book.dropOlder(lessons),
    );
    if (!keep) progressMerged.value++;
  }

  /// Adds the progress made without an account, or stops offering it until it
  /// changes. It stays on the phone either way.
  Future<void> answerGuest({required bool add}) async {
    final account = _account;
    if (account == null) throw StateError('No account');
    final (print, records) = await _progress(
      null,
    ).change((guest) async => (guest.print, add ? guest.allRecords : null));
    if (print == null) return;
    if (add) await loadMerge();
    final required = add ? await _requiredParts() : const <String, List<int>>{};
    await _answer((book) {
      if (records == null) {
        book.state.guestPrint = print;
      } else {
        book.addGuest(records, print, required: required);
      }
    }, account);
    if (add) progressMerged.value++;
  }

  Future<void> dismissNotes() => _answer(
    (book) => book.state
      ..joined.clear()
      ..deletedElsewhere.clear(),
  );

  /// Writes an answer into the account it was given for, then syncs. Throws
  /// when it could not be saved; the card says so. [askedOf]: the account that
  /// was signed in when the answer was given, if that was not just now.
  Future<void> _answer(
    void Function(ProgressBook book) change, [
    String? askedOf,
  ]) async {
    final account = askedOf ?? _account;
    if (account == null || account != _account) throw StateError('No account');
    // The running pass must not go on with what it knew before the answer.
    _generation++;
    await _progress(account).change((book) async => change(book));
    if (_account != account) return;
    await sync(asked: true);
  }

  // ------------------------------------------------------------------- pass

  /// One full pass. [asked]: by the learner, so also before a closed service
  /// is due again.
  Future<void> sync({bool asked = false}) {
    if (_running case final running?) {
      _again = true;
      return running;
    }
    final run = _run(asked);
    _running = run;
    return run;
  }

  Future<void> _run(bool asked) async {
    try {
      do {
        _again = false;
        await _once(asked);
      } while (_again && !_disposed);
    } finally {
      _running = null;
    }
  }

  Future<void> _once(bool asked) async {
    final account = _account;
    final who = owner();
    if (_disposed || account == null || who == null) return;
    final generation = _generation;
    void check() {
      if (_disposed || generation != _generation || owner() != who) {
        throw const _Gone();
      }
    }

    _timer?.cancel();
    _timer = null;
    _savedWaits = false;
    var phase = ProgressSyncPhase.off;
    var retry = false;
    try {
      final (on, closedUntil, last) = await _progress(account).change(
        (book) async =>
            (book.state.on, book.state.closedUntil, book.state.lastSuccessAt),
      );
      check();
      if (on) {
        // Further away than a day: this phone's clock was wrong.
        final closed =
            closedUntil != null &&
            _now().isBefore(closedUntil) &&
            closedUntil.difference(_now()) <= const Duration(days: 1);
        if (!asked && closed) throw const _Stop(ProgressSyncPhase.closed);
        // On from here, not only after the pass: it can be turned off again,
        // and what is saved meanwhile is sent.
        _show(
          _status.withPhase(
            ProgressSyncPhase.syncing,
            on: true,
            lastSuccessAt: last,
          ),
        );
        phase = await _pass(account, who, check);
        retry = phase == ProgressSyncPhase.waiting;
      }
    } on _Gone {
      // Whoever ended it has started, or will start, a pass of its own.
      if (owner() != null) _again = true;
      return;
    } on _Stop catch (stop) {
      phase = stop.phase;
      retry = stop.retry;
    } on NewerSchemaFile {
      phase = ProgressSyncPhase.updateApp;
    } on Object {
      phase = ProgressSyncPhase.phoneFailed;
      retry = true;
    }
    _lastPass = _now();
    if (retry) {
      final wait = firstRetry * (1 << _failures.clamp(0, 7));
      _failures++;
      _wait(wait < lastRetry ? wait : lastRetry);
    } else {
      _failures = 0;
    }
    await _report(account, phase, generation);
  }

  Future<void> _report(
    String account,
    ProgressSyncPhase phase,
    int generation,
  ) async {
    Future<bool> switchOf() => _progress(
      account,
    ).syncIsOn.then((on) => on, onError: (Object _) => _status.on);
    ProgressSyncStatus status;
    try {
      final guest = await _progress(null)
          .change((book) async => book.print)
          .then<String?>((p) => p, onError: (Object _) => null);
      status = await _progress(account).change((book) async {
        final state = book.state;
        final unsent = book.unsent();
        int aside(bool Function(String reason) which) =>
            state.aside.values.where((a) => which(a.reason)).length;
        return ProgressSyncStatus(
          phase: phase,
          on: state.on,
          lastSuccessAt: state.lastSuccessAt,
          pending: state.on ? unsent.length : 0,
          olderLessons: {...state.older.keys},
          resetQuestion: phase == ProgressSyncPhase.question,
          deletionPending:
              state.reset == PendingReset.delete ||
              // Off and never read: nothing is known of the account, also
              // after a damaged file, so nothing is said of it.
              (state.on ||
                      state.pulled ||
                      state.known.isNotEmpty ||
                      state.lastSuccessAt != null) &&
                  unsent.any((r) => r.deleted),
          guestOffer: state.on && guest != null && guest != state.guestPrint,
          joined: state.joined.length,
          deletedElsewhere: state.deletedElsewhere.length,
          refused: aside((r) => r != notUnderstood),
          accountFull: aside((r) => r == 'account_full') > 0,
          newerRecords: aside((r) => r == notUnderstood),
        );
      });
    } on NewerSchemaFile {
      status = ProgressSyncStatus(
        phase: ProgressSyncPhase.updateApp,
        on: await switchOf(),
      );
    } on Object {
      status = _status.withPhase(
        ProgressSyncPhase.phoneFailed,
        on: await switchOf(),
      );
    }
    if (_generation == generation) _show(status);
  }

  Future<RequiredParts> _requiredParts() async {
    try {
      return _required ??= await loadRequiredParts();
    } on Object {
      // The test screen writes a pass that is missing here.
      return const {};
    }
  }

  /// Reads everything, merges it, then sends what the account lacks.
  Future<ProgressSyncPhase> _pass(
    String account,
    ProgressOwner who,
    void Function() check,
  ) async {
    await loadMerge();
    final progress = _progress(account);
    Future<T> change<T>(Future<T> Function(ProgressBook book) change) =>
        progress.change((book) {
          check();
          return change(book);
        });
    Future<({int status, Object? body})> send(
      Map<String, Object?> request,
    ) async {
      check();
      final ({int status, Object? body}) answer;
      try {
        answer = await transport({
          ...request,
          'expectedUserId': who.userId,
        }).timeout(answerTimeout);
      } on Object {
        check();
        throw const _Stop(ProgressSyncPhase.waiting, retry: true);
      }
      check();
      switch ((answer.status, answer.body)) {
        case (401, _):
          throw const _Stop(ProgressSyncPhase.signInAgain);
        case (403, {'error': 'age_required'}):
          throw const _Stop(ProgressSyncPhase.ageRequired);
        case (403, {'error': 'sync_closed'}):
          await change(
            (book) async =>
                book.state.closedUntil = _now().add(const Duration(days: 1)),
          );
          throw const _Stop(ProgressSyncPhase.closed);
        case (403, _):
          throw const _Stop(ProgressSyncPhase.signInAgain);
        case (200 || 400 || 413, _):
          return answer;
        default:
          throw const _Stop(ProgressSyncPhase.waiting, retry: true);
      }
    }

    // A reset made during this pass: what was read before it is out of date.
    final resets = await change((book) async => book.state.resets);
    void sameReset(ProgressBook book) {
      if (book.state.resets != resets) throw const _Gone();
    }

    // The catalog is only read when there are test parts to look at.
    Future<RequiredParts> requiredFor(List<ServerRecord> records) async =>
        records.any((r) => r.record?.parts.isNotEmpty ?? false)
        ? _requiredParts()
        : const {};

    final tags = await _pull(send, (records) async {
      final required = await requiredFor(records);
      final absorbed = await change((book) async {
        sameReset(book);
        final absorbed = await book.absorb(
          records,
          required: required,
          whole: true,
        );
        book.state.closedUntil = null;
        return absorbed;
      });
      if (absorbed.changed) progressMerged.value++;
      return absorbed.tags;
    });

    for (var round = 0; round < maxRounds; round++) {
      final (unsent, deviceId, reset) = await change((book) async {
        sameReset(book);
        return (book.unsent(), book.deviceId, book.state.reset);
      });
      if (reset == PendingReset.ask) return ProgressSyncPhase.question;
      if (unsent.isEmpty) {
        await change((book) async {
          sameReset(book);
          book.state.lastSuccessAt = _now();
        });
        return ProgressSyncPhase.upToDate;
      }
      final batches = [..._batches(unsent)];
      while (batches.isNotEmpty) {
        final batch = batches.removeAt(0);
        final operations = [
          for (final r in batch)
            operationOf(
              r,
              operationId: PracticeFileHeader.newId(),
              deviceId: deviceId,
              baseTag: tags[r.lessonId],
            ),
        ];
        final answer = await send({'action': 'push', 'operations': operations});
        if (answer.status != 200) {
          if (batch.length > 1) {
            final size = answer.status == 400 ? 1 : (batch.length + 1) ~/ 2;
            batches.insertAll(0, [
              for (var i = 0; i < batch.length; i += size)
                batch.sublist(
                  i,
                  i + size < batch.length ? i + size : batch.length,
                ),
            ]);
          } else {
            await change(
              (book) async => book.setAside(
                batch.single,
                answer.status == 413 ? 'too_large' : 'invalid',
              ),
            );
          }
          continue;
        }
        final results = _results(answer.body, operations);
        final conflicts = [
          for (final r in results)
            if (r case _Conflict(record: final record?)) record,
        ];
        final required = await requiredFor(conflicts);
        final changed = await change((book) async {
          sameReset(book);
          for (final (i, result) in results.indexed) {
            final sent = batch[i];
            switch (result) {
              case _Applied(:final versionTag):
                tags[sent.lessonId] = versionTag;
                book.confirm(sent);
              case _Refused(:final reason):
                book.setAside(sent, reason);
              case _Conflict(record: _?):
                break;
              case _Conflict():
                // The account does not have the record any more.
                tags.remove(sent.lessonId);
                book.state.known.remove(sent.lessonId);
            }
          }
          if (conflicts.isEmpty) return false;
          final absorbed = await book.absorb(
            conflicts,
            required: required,
            whole: false,
          );
          tags.addAll(absorbed.tags);
          return absorbed.changed;
        });
        if (changed) progressMerged.value++;
      }
    }
    return ProgressSyncPhase.waiting;
  }

  /// All records of the account, page after page. Nothing is used before the
  /// last page is here: a half answer would look like records that are gone.
  static Future<Map<String, String>> _pull(
    Future<({int status, Object? body})> Function(Map<String, Object?>) send,
    Future<Map<String, String>> Function(List<ServerRecord>) use,
  ) async {
    final records = <String, ServerRecord>{};
    String? after;
    while (true) {
      final answer = await send({
        'action': 'pull',
        if (after != null)
          'after': {'courseId': courseOfLesson(after), 'lessonId': after},
      });
      try {
        if (answer.status != 200) throw const FormatException('Pull refused');
        final body = answer.body as Map<String, dynamic>;
        for (final r in body['records'] as List<dynamic>) {
          final record = ServerRecord.fromJson(r as Map<String, dynamic>);
          records[record.lessonId] = record;
        }
        final next = body['next'] as Map<String, dynamic>?;
        if (next == null) break;
        final key = next['lessonId'] as String;
        // The same key again would never end.
        if (key == after) throw const FormatException('No next page');
        after = key;
      } on FormatException {
        throw const _Stop(ProgressSyncPhase.waiting, retry: true);
      } on TypeError {
        throw const _Stop(ProgressSyncPhase.waiting, retry: true);
      }
    }
    return use([...records.values]);
  }

  static Iterable<List<ProgressRecord>> _batches(
    List<ProgressRecord> records,
  ) sync* {
    var batch = <ProgressRecord>[];
    var size = 0;
    for (final r in records) {
      // The head of an operation is below 500 characters.
      final length = r.deleted ? 500 : 500 + jsonEncode(payloadOf(r)).length;
      if (batch.length == maxOperations ||
          (batch.isNotEmpty && size + length > maxCharacters)) {
        yield batch;
        batch = [];
        size = 0;
      }
      batch.add(r);
      size += length;
    }
    if (batch.isNotEmpty) yield batch;
  }

  /// One result for each operation, in the same order; otherwise none counts.
  static List<_Result> _results(
    Object? body,
    List<Map<String, Object?>> operations,
  ) {
    try {
      final results = (body as Map<String, dynamic>)['results'] as List;
      if (results.length != operations.length) {
        throw const FormatException('Not one result for each operation');
      }
      return [
        for (final (i, json) in results.cast<Map<String, dynamic>>().indexed)
          if (json['operationId'] != operations[i]['operationId'])
            throw const FormatException('Result of another operation')
          else
            switch (json['outcome']) {
              'applied' => _Applied(json['versionTag'] as String),
              'refused' => _Refused(json['reason'] as String),
              'conflict' => _Conflict(switch (json['record']) {
                null => null,
                final Map<String, dynamic> r =>
                  r['lessonId'] == operations[i]['lessonId']
                      ? ServerRecord.fromJson(r)
                      : throw const FormatException('Another lesson'),
                _ => throw const FormatException('Not a record'),
              }),
              _ => throw const FormatException('Unknown outcome'),
            },
      ];
    } on FormatException {
      throw const _Stop(ProgressSyncPhase.waiting, retry: true);
    } on TypeError {
      throw const _Stop(ProgressSyncPhase.waiting, retry: true);
    }
  }
}

sealed class _Result {
  const _Result();
}

final class _Applied extends _Result {
  const _Applied(this.versionTag);
  final String versionTag;
}

final class _Refused extends _Result {
  const _Refused(this.reason);
  final String reason;
}

final class _Conflict extends _Result {
  const _Conflict(this.record);
  final ServerRecord? record;
}
