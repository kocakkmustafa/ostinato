import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../../src/rust/api.dart';
import '../account_data_directory.dart';
import '../account_data_operations.dart';
import '../practice/loop/practice_progress_store.dart';
import '../practice/loop/practice_record_parts.dart';
import '../test_flow/test_flow_store.dart';
import 'progress_bridge.dart';
import 'progress_sync_state.dart';
import 'progress_wire.dart';

/// Needed test parts by lesson id: which parts complete a test. [own]: the
/// learner checks every part, so together they are a self-report and no
/// passed test (O2-116 P3).
typedef RequiredParts = Map<String, ({List<int> parts, bool own})>;

/// All lesson progress of one account (null = this phone without an account):
/// the only place that changes more than one result at a time. Every change
/// runs in the write queue of the account's directory, like the stores that
/// write one result, so neither can work on an old copy of the other's file.
final class AccountProgress {
  AccountProgress(
    this.accountUserId, {
    Future<Directory> Function()? directoryProvider,
    this.now,
  }) : _operations = AccountDataOperations(
         () async => accountDataDirectory(
           await (directoryProvider ?? getApplicationSupportDirectory)(),
           accountUserId,
         ),
       );

  final String? accountUserId;
  final DateTime Function()? now;
  final AccountDataOperations _operations;

  /// Reads the files, lets [change] work on them and writes what it changed.
  /// Throws [NewerSchemaFile] when a newer app wrote one of them, and
  /// [StateError] when the account was deleted.
  Future<T> change<T>(Future<T> Function(ProgressBook book) change) =>
      _operations.run((directory) async {
        final book = await _open(directory);
        final result = await change(book);
        await book._save();
        return result;
      }, writing: true);

  Future<ProgressBook> _open(Directory directory) async {
    final header = PracticeFileHeader();
    var stored = false;
    final practice = await loadOrQuarantine(
      practiceProgressFile(directory),
      now,
      (text) {
        final records = decodePracticeFile(text, header);
        stored = true;
        return records;
      },
    );
    final checks = await loadOrQuarantine(
      File('${directory.path}/${V1LessonCheckStore.fileName}'),
      now,
      decodeLessonChecks,
    );
    final parts = await loadOrQuarantine(
      File('${directory.path}/${TestFlowStore.fileName}'),
      now,
      decodeTestParts,
      notify: false,
    );
    if (practice.newerSchema || checks.newerSchema || parts.newerSchema) {
      throw const NewerSchemaFile();
    }
    return ProgressBook._(
      directory,
      header,
      practice.records,
      checks.records..removeWhere((id, c) => !header.uses(id, c.generation)),
      partsInUse(parts.records, header.uses),
      await _state(directory),
      headerStored: stored,
    );
  }

  static File _stateFile(Directory directory) =>
      File('${directory.path}/${ProgressSyncState.fileName}');

  static Future<ProgressSyncState> _state(Directory directory) async {
    final file = _stateFile(directory);
    if (!await file.exists()) return ProgressSyncState();
    Object? json;
    try {
      json = jsonDecode(utf8.decode(await file.readAsBytes()));
    } on FormatException {
      json = null;
    }
    return ProgressSyncState.fromJson(json);
  }

  /// Whether a reset now also reaches the account ([reset]).
  Future<bool> get syncIsOn => _operations.run((directory) async {
    try {
      return (await _state(directory)).on;
    } on NewerSchemaFile {
      return false;
    }
  });

  /// The learner's own reset. [everywhere] false, or with syncing off, it
  /// deletes this phone's files, and the account's records wait for an answer;
  /// otherwise those too: one deletion mark per lesson, sent by the next pass.
  Future<void> reset({required bool everywhere}) => _operations.run((
    directory,
  ) async {
    // Parts before checks: a reset that is cut off must not leave parts from
    // which a deleted test pass is written again (O2-087-T3).
    Future<void> deleteFiles({required bool practiceToo}) async {
      await deleteCourseFile(
        File('${directory.path}/${TestFlowStore.fileName}'),
      );
      if (practiceToo) await deleteCourseFile(practiceProgressFile(directory));
      await deleteCourseFile(
        File('${directory.path}/${V1LessonCheckStore.fileName}'),
      );
    }

    // An account that never synced on this phone has nothing to answer for.
    if (accountUserId == null || !await _stateFile(directory).exists()) {
      return deleteFiles(practiceToo: true);
    }
    ProgressBook? book;
    ProgressSyncState state;
    try {
      state = await _state(directory);
    } on NewerSchemaFile {
      state = ProgressSyncState();
    }
    final inAccount = everywhere && state.on;
    if (inAccount) {
      try {
        book = await _open(directory);
      } on NewerSchemaFile {
        // Its numbers cannot be read; the next pull knows the lessons.
      }
    }
    if (book != null) {
      // The other files first: rows without a number would count again below
      // the marks. A cut in between leaves the practice file whole.
      await deleteFiles(practiceToo: false);
      book._markAllDeleted();
      return book._save(rows: false);
    }
    state
      ..reset = inAccount ? PendingReset.delete : PendingReset.ask
      ..resets += 1
      ..pulled = false
      ..known.clear()
      ..older.clear()
      ..aside.clear();
    await writeProgressFile(_stateFile(directory), state.toJson());
    await deleteFiles(practiceToo: true);
  }, writing: true);
}

/// What the learner should know after records were taken in.
typedef Absorbed = ({bool changed, Map<String, String> tags});

/// The progress of one account, open for a change ([AccountProgress.change]).
final class ProgressBook {
  ProgressBook._(
    this._directory,
    this._header,
    this._practice,
    this._checks,
    this._parts,
    this.state, {
    required bool headerStored,
  }) : _headerStored = headerStored,
       _stateBefore = jsonEncode(state.toJson());

  final Directory _directory;
  final PracticeFileHeader _header;
  final Map<String, V1PracticeRecord> _practice;
  final Map<String, V1LessonCheck> _checks;
  final TestParts _parts;
  final ProgressSyncState state;
  final bool _headerStored;
  final String _stateBefore;
  bool _practiceChanged = false, _checksChanged = false, _partsChanged = false;

  String get deviceId => _header.deviceId;

  /// Lessons with something done in them.
  Set<String> get lessons => {
    ..._practice.keys,
    ..._checks.keys,
    for (final e in _parts.entries)
      if (e.value.isNotEmpty) e.key,
  };

  bool _hasRows(String id) =>
      _practice.containsKey(id) ||
      _checks.containsKey(id) ||
      (_parts[id]?.isNotEmpty ?? false);

  /// The lesson's deletion number, or null when none is known.
  int? _numberOf(String id) => <int?>[
    _header.generations[id]?.number,
    _practice[id]?.generation,
    _checks[id]?.generation,
    for (final p in _parts[id]?.values ?? const <TestSectionResult>[])
      p.generation,
  ].nonNulls.fold<int?>(null, (a, b) => a == null || b > a ? b : a);

  /// The lesson as one record under [number]; a deletion mark when it is
  /// deleted here.
  ProgressRecord _recordOf(String id, int number) {
    if ((_header.generations[id]?.deleted ?? false) && !_hasRows(id)) {
      return deletionMark(id, number, deviceId: deviceId);
    }
    final practice = _practice[id];
    final check = _checks[id];
    final parts = _parts[id] ?? const <int, TestSectionResult>{};
    // The time comes from the results themselves, so that every phone with the
    // same results names the same one.
    final last = <DateTime?>[
      practice?.lastRunAt,
      practice?.passedAt,
      practice?.completedAt,
      for (final b in practice?.bests ?? const <BestAttempt>[]) b.at,
      check?.at,
      for (final p in parts.values) p.at,
    ].nonNulls.fold<DateTime?>(null, (a, b) => a?.isAfter(b) ?? false ? a : b);
    return progressRecordOf(
      courseId: courseOfLesson(id),
      lessonId: id,
      generation: number,
      updatedAt: last ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      deviceId: deviceId,
      practice: practice?.withGeneration(number),
      check: check?.withGeneration(number),
      parts: {for (final p in parts.values) p.index: p.withGeneration(number)},
    );
  }

  /// Puts [r] in the place of the lesson's rows. [number] null: the rows stay
  /// without one.
  void _put(ProgressRecord r, int? number) {
    final id = r.lessonId;
    if (number != null) {
      _header.generations[id] = (number: number, deleted: r.deleted);
      _practiceChanged = true;
    }
    final practice = r.deleted ? null : r.practice.withGeneration(number);
    final played =
        practice != null &&
        (practice.runs > 0 ||
            practice.bestAccuracy != null ||
            practice.bestHeard != null ||
            practice.bestBpm != null ||
            practice.bests.isNotEmpty ||
            practice.lastRunAt != null ||
            practice.passed ||
            practice.completed);
    if (played) {
      _practice[id] = practice;
      _practiceChanged = true;
    } else if (_practice.remove(id) != null) {
      _practiceChanged = true;
    }
    final check = r.lessonCheck?.withGeneration(number);
    if (check != null) {
      _checks[id] = check;
      _checksChanged = true;
    } else if (_checks.remove(id) != null) {
      _checksChanged = true;
    }
    if (r.parts.isNotEmpty) {
      _parts[id] = {
        for (final p in r.sections.values) p.index: p.withGeneration(number),
      };
      _partsChanged = true;
    } else if (_parts.remove(id) != null) {
      _partsChanged = true;
    }
  }

  void _renumber(String id, int? number) {
    if (number == null) {
      _header.generations.remove(id);
    } else {
      _header.generations[id] = (number: number, deleted: false);
    }
    _practiceChanged = true;
    if (_practice[id] case final row?) {
      _practice[id] = row.withGeneration(number);
    }
    if (_checks[id] case final row?) {
      _checks[id] = row.withGeneration(number);
      _checksChanged = true;
    }
    if (_parts[id] case final rows? when rows.isNotEmpty) {
      _parts[id] = {
        for (final p in rows.values) p.index: p.withGeneration(number),
      };
      _partsChanged = true;
    }
  }

  /// Whether the lesson says more than the account last confirmed.
  bool _unsent(String id, int number) =>
      printOf(_recordOf(id, number)) != state.known[id]?.print;

  // ------------------------------------------------------------- receiving

  /// Merges the account's records into the files. [whole]: [records] are all
  /// of them, not one answer. Returns the version tags for the next change.
  ///
  /// Nothing is taken in while a reset waits for the learner's answer
  /// ([PendingReset.ask]).
  Future<Absorbed> absorb(
    Iterable<ServerRecord> records, {
    required RequiredParts required,
    required bool whole,
  }) async {
    final tags = <String, String>{};
    if (whole && !_settleReset(records)) return (changed: false, tags: tags);
    var changed = false;
    final merging = <({ServerRecord theirs, int? number})>[];
    for (final r in records) {
      tags[r.lessonId] = r.versionTag;
      final number = _prepare(r);
      if (number case (final int? n,)) merging.add((theirs: r, number: n));
    }
    const slice = 50;
    for (var i = 0; i < merging.length; i += slice) {
      // The merge blocks this isolate: frames get their turn in between.
      if (i > 0) await Future<void>.delayed(Duration.zero);
      final some = merging.sublist(
        i,
        i + slice < merging.length ? i + slice : merging.length,
      );
      changed |= _merge(some, required);
    }
    if (whole) {
      state.pulled = true;
      bool gone(String id, Object _) => !tags.containsKey(id);
      state.known.removeWhere(gone);
      state.older.removeWhere(gone);
    }
    return (changed: changed, tags: tags);
  }

  /// False when the learner has to answer first.
  bool _settleReset(Iterable<ServerRecord> records) {
    if (state.reset == PendingReset.ask && records.any((r) => !r.deleted)) {
      return false;
    }
    if (state.reset == PendingReset.delete) {
      for (final r in records) {
        final id = r.lessonId;
        // The reset, or a restart after it, is already above the account.
        if ((_numberOf(id) ?? -1) > r.generation) continue;
        // Rows that are here were made after the reset: a restart.
        final restarted = _hasRows(id);
        if (r.deleted && !restarted) continue;
        final deletion = r.deleted ? r.generation : r.generation + 1;
        if (restarted) {
          _renumber(id, deletion + 1);
        } else {
          _header.generations[id] = (number: deletion, deleted: true);
          _practiceChanged = true;
        }
      }
    }
    state.reset = null;
    return true;
  }

  /// Decides whether [r] can be merged, and under which number the lesson is
  /// here. Null: it cannot, and the lesson stays as it is.
  (int?,)? _prepare(ServerRecord r) {
    final id = r.lessonId;
    final theirs = (number: r.generation, deleted: r.deleted);
    final record = r.record;
    void remember() => state.known[id] = (
      number: r.generation,
      deleted: r.deleted,
      print: record == null ? '' : printOf(record),
    );
    if (record == null) {
      remember();
      state.aside[id] = (
        reason: notUnderstood,
        print: '',
        format: progressFileFormat,
      );
      return null;
    }
    if (state.aside[id]?.reason == notUnderstood) state.aside.remove(id);
    if (!_hasRows(id)) {
      state.older.remove(id);
      return (_numberOf(id),);
    }
    var number = _numberOf(id);
    final waiting = state.older.containsKey(id);
    final beforeDeletion = r.generation > 0 || r.deleted;
    if (waiting || (number == null && beforeDeletion)) {
      state.older[id] = theirs;
      remember();
      return null;
    }
    number ??= 0;
    final deletedThere =
        r.generation > number || (r.generation == number && r.deleted);
    if (deletedThere && _unsent(id, number)) {
      // Work that never reached the account would go with the deletion.
      _renumber(id, null);
      state.older[id] = theirs;
      remember();
      return null;
    }
    return (number,);
  }

  bool _merge(
    List<({ServerRecord theirs, int? number})> some,
    RequiredParts required,
  ) {
    ProgressLedger ledger(Iterable<ProgressRecord> records) =>
        ProgressLedger(accountId: 'this account', records: [...records]);
    final mine = {
      for (final (:theirs, :number) in some)
        if (number != null) theirs.lessonId: _recordOf(theirs.lessonId, number),
    };
    final List<ProgressRecord> merged;
    try {
      merged = mergeProgress(
        mine: ledger(mine.values),
        theirs: ledger([for (final s in some) s.theirs.record!]),
      ).records;
    } on ProgressError {
      // One record that the merge refuses must not hold up the others.
      if (some.length > 1) {
        var changed = false;
        for (final one in some) {
          changed |= _merge([one], required);
        }
        return changed;
      }
      state.aside[some.single.theirs.lessonId] = (
        reason: notUnderstood,
        print: '',
        format: progressFileFormat,
      );
      return false;
    }
    final byId = {for (final r in merged) r.lessonId: r};
    var changed = false;
    for (final (:theirs, number: _) in some) {
      final id = theirs.lessonId;
      final before = mine[id];
      final after = byId[id]!;
      final server = theirs.record!;
      final had = _hasRows(id);
      if (before != null && had) {
        if (after.deleted || server.generation > before.generation) {
          state.deletedElsewhere.add(id);
        } else if (before.generation == server.generation) {
          _checkOwnCounter(server, before);
          final print = printOf(server);
          if (print != state.known[id]?.print &&
              server.deviceId != deviceId &&
              print != printOf(before) &&
              _unsent(id, before.generation)) {
            state.joined.add(id);
          }
        }
      }
      if (before == null || printOf(before) != printOf(after)) {
        changed = true;
        _put(after, after.generation);
      } else if (_header.generations[id] == null) {
        _renumber(id, after.generation);
      }
      if (_derivePass(id, required[id])) changed = true;
      state.known[id] = (
        number: server.generation,
        deleted: server.deleted,
        print: printOf(server),
      );
    }
    return changed;
  }

  /// The account has more runs of this phone than this phone, or as many that
  /// are not these: the file came from a backup that another phone uses too.
  void _checkOwnCounter(ProgressRecord server, ProgressRecord mine) {
    int runs(ProgressRecord r) => r.runsByDevice
        .where((d) => d.deviceId == deviceId)
        .fold(0, (sum, d) => sum + d.runs);
    final there = runs(server), here = runs(mine);
    final print = printOf(server);
    final drawn =
        there == here &&
        there > 0 &&
        server.deviceId == deviceId &&
        print != printOf(mine) &&
        print != state.known[server.lessonId]?.print;
    if (there > here || drawn) {
      _header.renewDeviceId();
      _practiceChanged = true;
    }
  }

  /// Parts passed on two phones can complete a test. Every phone with the same
  /// parts writes the same pass ([testPassOf]). A test of own checks becomes a
  /// self-report, and only where the lesson has no result yet.
  bool _derivePass(String id, ({List<int> parts, bool own})? required) {
    final parts = _parts[id];
    if (parts == null || required == null) return false;
    final pass = testPassOf(parts, required.parts);
    if (pass == null) return false;
    final old = _checks[id];
    final keepsOld =
        old != null &&
        (required.own ||
            old.measured &&
                (old.at.isBefore(pass.at) ||
                    (old.at.isAtSameMomentAs(pass.at) &&
                        (old.criteria ?? 0) >= (pass.criteria ?? 0))));
    if (keepsOld) return false;
    _checks[id] = V1LessonCheck(
      lessonId: id,
      evidence: required.own
          ? V1CheckEvidence.selfReport
          : V1CheckEvidence.testPass,
      at: pass.at,
      criteria: pass.criteria,
      generation: _numberOf(id),
    );
    return _checksChanged = true;
  }

  // --------------------------------------------------------------- sending

  /// What the account does not have yet. Lessons that wait for an answer or
  /// were set aside are not in it.
  List<ProgressRecord> unsent() {
    if (state.reset != null) return const [];
    final result = <ProgressRecord>[];
    for (final id in {..._header.generations.keys, ...lessons}) {
      if (!isSyncedLesson(id) || state.older.containsKey(id)) continue;
      final known = state.known[id];
      final ProgressRecord record;
      if (_hasRows(id)) {
        record = _recordOf(id, _numberOf(id) ?? 0);
      } else {
        // A deletion, or a restart of one with nothing in it. The account gets
        // the mark also when it has nothing of the lesson: otherwise work that
        // another phone sends later would go with it.
        final now = _header.generations[id];
        if (now == null) continue;
        final mark = now.deleted ? now.number : now.number - 1;
        if (mark < 0 ||
            known != null &&
                (known.number > mark ||
                    known.number == mark && known.deleted)) {
          continue;
        }
        record = deletionMark(id, mark, deviceId: deviceId);
      }
      final print = printOf(record);
      if (print == known?.print) continue;
      final aside = state.aside[id];
      if (aside != null &&
          aside.format >= progressFileFormat &&
          (aside.reason == notUnderstood
              ? !record.deleted
              : aside.print == print)) {
        continue;
      }
      result.add(record);
    }
    return result;
  }

  /// The account has stored [sent].
  void confirm(ProgressRecord sent) {
    final id = sent.lessonId;
    state.known[id] = (
      number: sent.generation,
      deleted: sent.deleted,
      print: printOf(sent),
    );
    state.aside.remove(id);
    if (!sent.deleted && _hasRows(id) && _numberOf(id) == null) {
      _renumber(id, sent.generation);
    }
  }

  void setAside(ProgressRecord sent, String reason) =>
      state.aside[sent.lessonId] = (
        reason: reason,
        print: printOf(sent),
        format: progressFileFormat,
      );

  // --------------------------------------------------- the learner's answers

  /// Adds the waiting [lessons] to the account's.
  void keepOlder(Set<String> lessons) {
    for (final id in lessons) {
      if (state.older.remove(id) case final there?) {
        _renumber(id, there.deleted ? there.number + 1 : there.number);
      }
    }
  }

  /// Uses the account's version of the waiting [lessons].
  void dropOlder(Set<String> lessons) {
    for (final id in lessons) {
      if (state.older.remove(id) case final there?) {
        _put(deletionMark(id, there.number, deviceId: deviceId), there.number);
        _header.generations[id] = there;
      }
    }
  }

  /// Deletes every lesson; the next whole pull adds the account's others.
  void _markAllDeleted() {
    final ids = {
      ..._header.generations.keys,
      ...lessons,
      ...state.known.keys,
      ...state.older.keys,
    };
    for (final id in ids) {
      LessonGeneration? top;
      for (final g in <LessonGeneration?>[
        _header.generations[id],
        if (state.known[id] case final k?)
          (number: k.number, deleted: k.deleted),
        state.older[id],
        // Rows without a number count as 0: they may have reached the account.
        if (_hasRows(id)) (number: _numberOf(id) ?? 0, deleted: false),
      ].nonNulls) {
        if (top == null ||
            g.number > top.number ||
            (g.number == top.number && g.deleted)) {
          top = g;
        }
      }
      if (top == null) continue;
      _header.generations[id] = top.deleted
          ? top
          : (number: top.number + 1, deleted: true);
    }
    state
      ..older.clear()
      ..joined.clear()
      ..deletedElsewhere.clear()
      ..resets += 1;
    // The account can hold lessons this phone has not seen yet.
    state.reset = PendingReset.delete;
    _practice.clear();
    _checks.clear();
    _parts.clear();
    _practiceChanged = true;
  }

  // ------------------------------------------------------------- guest work

  /// Null when there is nothing in it.
  String? get print => lessons.isEmpty
      ? null
      : shortPrint([
          for (final id in lessons.toList()..sort()) printOf(_recordOf(id, 0)),
        ]);

  /// Everything here as records without a deletion number of their own.
  List<ProgressRecord> get allRecords => [
    for (final id in lessons)
      if (isSyncedLesson(id)) _recordOf(id, 0),
  ];

  /// Adds what was done on this phone without an account, by the learner's
  /// choice. Adding the same twice changes nothing.
  void addGuest(
    List<ProgressRecord> guest,
    String print, {
    required RequiredParts required,
  }) {
    for (final record in guest) {
      final id = record.lessonId;
      // Null: not known yet; the next pull decides as for any other row.
      final number = _hasRows(id)
          ? _numberOf(id)
          : _header.numberForWriting(id);
      final theirs = _withGeneration(record, number ?? 0);
      final merged = _hasRows(id)
          ? mergeProgress(
              mine: ProgressLedger(
                accountId: 'this account',
                records: [_recordOf(id, number ?? 0)],
              ),
              theirs: ProgressLedger(
                accountId: 'this account',
                records: [theirs],
              ),
            ).records.single
          : theirs;
      _put(merged, number);
      _derivePass(id, required[id]);
    }
    state.guestPrint = print;
  }

  static ProgressRecord _withGeneration(ProgressRecord r, int generation) =>
      ProgressRecord(
        format: r.format,
        courseId: r.courseId,
        lessonId: r.lessonId,
        generation: generation,
        deleted: r.deleted,
        updatedAt: r.updatedAt,
        deviceId: r.deviceId,
        runsBase: r.runsBase,
        runsByDevice: r.runsByDevice,
        bestAccuracy: r.bestAccuracy,
        bestHeard: r.bestHeard,
        bestBpm: r.bestBpm,
        bests: r.bests,
        lastRunAt: r.lastRunAt,
        passed: r.passed,
        completed: r.completed,
        check: r.check,
        parts: r.parts,
      );

  /// The header first, then the rows, then what the account has confirmed: a
  /// cut in between leaves rows below the header's number or a lesson that is
  /// compared once more, never a lost one. [rows] false: only the header and
  /// the state (the caller deletes the other files).
  Future<void> _save({bool rows = true}) async {
    if (_practiceChanged || (state.on && !_headerStored)) {
      await writeProgressFile(
        practiceProgressFile(_directory),
        encodePracticeFile(_practice.values, _header),
      );
    }
    if (rows && _checksChanged) {
      await writeProgressFile(
        File('${_directory.path}/${V1LessonCheckStore.fileName}'),
        encodeLessonChecks(_checks.values),
      );
    }
    if (rows && _partsChanged) {
      await writeTestParts(
        File('${_directory.path}/${TestFlowStore.fileName}'),
        _parts,
      );
    }
    if (jsonEncode(state.toJson()) != _stateBefore) {
      await writeProgressFile(
        AccountProgress._stateFile(_directory),
        state.toJson(),
      );
    }
  }
}
