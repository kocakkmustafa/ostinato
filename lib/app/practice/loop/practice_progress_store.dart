import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show protected, visibleForTesting;
import 'package:path_provider/path_provider.dart';

import '../../account_data_directory.dart';
import '../../account_data_operations.dart';
import 'practice_outcome.dart';

/// F2.5 — local, per-account record of measured practice on v1 lessons.
/// Separate from the guitar journey's self-report store on purpose: this
/// file carries `evidence: measured_practice` and never claims more than the
/// counts the microphone produced. No audio, no network.
final class V1PracticeRecord {
  const V1PracticeRecord({
    required this.lessonId,
    this.runs = 0,
    this.bestAccuracy,
    this.bestHeard,
    this.bestBpm,
    this.lastRunAt,
    this.passedAt,
    this.passedBpm,
    this.completedAt,
    this.completedBpm,
  });

  final String lessonId;
  final int runs;
  final double? bestAccuracy, bestHeard;
  final int? bestBpm;
  final DateTime? lastRunAt;

  /// First measured pass of the gate (opening tempo or faster, contract
  /// §6.3); opens the next lesson.
  final DateTime? passedAt;
  final int? passedBpm;

  /// First measured pass at the target tempo: the lesson is "completed".
  final DateTime? completedAt;
  final int? completedBpm;

  bool get passed => passedAt != null;
  bool get completed => completedAt != null;

  Map<String, Object?> toJson() => {
    'lessonId': lessonId,
    'runs': runs,
    'bestAccuracy': bestAccuracy,
    'bestHeard': bestHeard,
    'bestBpm': bestBpm,
    'lastRunAt': lastRunAt?.toUtc().toIso8601String(),
    'passedAt': passedAt?.toUtc().toIso8601String(),
    'passedBpm': passedBpm,
    'completedAt': completedAt?.toUtc().toIso8601String(),
    'completedBpm': completedBpm,
    'evidence': 'measured_practice',
  };

  factory V1PracticeRecord.fromJson(Map<String, dynamic> json) {
    if (json['evidence'] != 'measured_practice') {
      throw const FormatException('Unknown practice evidence');
    }
    DateTime? date(String key) =>
        json[key] == null ? null : DateTime.parse(json[key] as String);
    double? number(String key) => (json[key] as num?)?.toDouble();
    final passedAt = date('passedAt');
    // Files written before the §6.3 fix have no completion keys; back then
    // the gate was measured at the target tempo only, so a pass was also a
    // completion.
    final legacy = !json.containsKey('completedAt');
    return V1PracticeRecord(
      lessonId: json['lessonId'] as String,
      runs: json['runs'] as int,
      bestAccuracy: number('bestAccuracy'),
      bestHeard: number('bestHeard'),
      bestBpm: json['bestBpm'] as int?,
      lastRunAt: date('lastRunAt'),
      passedAt: passedAt,
      passedBpm: json['passedBpm'] as int?,
      completedAt: legacy ? passedAt : date('completedAt'),
      completedBpm: legacy
          ? json['passedBpm'] as int?
          : json['completedBpm'] as int?,
    );
  }

  /// Folds one finished run in. A pass is kept once reached.
  V1PracticeRecord withRun(PracticeRunSummary s, DateTime at) {
    double? best(double? old, double? next) => next == null
        ? old
        : old == null || next > old
        ? next
        : old;
    final passes = s.gate.passed && passedAt == null;
    final completes = s.gate.completed && completedAt == null;
    return V1PracticeRecord(
      lessonId: lessonId,
      runs: runs + 1,
      bestAccuracy: best(bestAccuracy, s.accuracy),
      bestHeard: best(bestHeard, s.total == 0 ? null : s.heard),
      bestBpm: s.gate.passed && (bestBpm == null || s.bpm > bestBpm!)
          ? s.bpm
          : bestBpm,
      lastRunAt: at.toUtc(),
      passedAt: passes ? at.toUtc() : passedAt,
      passedBpm: passes ? s.bpm : passedBpm,
      completedAt: completes ? at.toUtc() : completedAt,
      completedBpm: completes ? s.bpm : completedBpm,
    );
  }
}

/// OST-131: one-shot, content-free flag that a progress file was set aside.
/// Carries no file name, path or content. No screen reads it: a screen asks
/// its own account's store ([V1ProgressFileState.takeSetAside]).
abstract final class V1ProgressQuarantineNotice {
  /// The files that were set aside, so that one account's event is never told
  /// to another one (O2-087-T1).
  static final Set<String> _files = {};

  /// O2-087-T2: the same for the files that are not the course's (test parts,
  /// weekly goal, ear list); only their own store tells it.
  static final Set<String> _otherFiles = {};

  /// True once per quarantine event; clears the flag.
  @visibleForTesting
  static bool takePending() {
    final pending = _files.isNotEmpty;
    _files.clear();
    return pending;
  }

  @visibleForTesting
  static void resetForTest() {
    _files.clear();
    _otherFiles.clear();
  }
}

/// OST-227: one-shot, content-free flag that a progress file written by a
/// NEWER app was found and left untouched (an int schemaVersion above 1). It is
/// not damage: this flag is separate from [V1ProgressQuarantineNotice], and no
/// "damaged" text may be shown for it. No screen reads it: a screen asks its
/// own account's store ([V1ProgressFileState.fileIsNewer]).
abstract final class V1ProgressNewerSchemaNotice {
  static bool _pending = false;

  /// True once per detection; clears the flag.
  @visibleForTesting
  static bool takePending() {
    final pending = _pending;
    _pending = false;
    return pending;
  }

  @visibleForTesting
  static void resetForTest() => _pending = false;
}

/// Newest copies kept per course file; older `.corrupt-*` copies are deleted
/// when a new one is made (they are personal data and must stay bounded).
const int keptCorruptCopies = 3;

/// OST-227: a parser throws this for a file written by a NEWER app. Only an
/// int schemaVersion above 1 counts ([isNewerSchema]); anything else that is
/// not schema 1 (0, -1, "2", 2.5, null, missing) is still damage.
final class NewerSchemaFile implements Exception {
  const NewerSchemaFile();
}

bool isNewerSchema(Object? schemaVersion) =>
    schemaVersion is int && schemaVersion > 1;

/// What a load found: the records, and whether the file is a newer app's
/// (left untouched; writes must then stay in memory) or was set aside.
typedef LoadedProgress<T> = ({
  Map<String, T> records,
  bool newerSchema,
  bool quarantined,
});

LoadedProgress<T> _found<T>(
  Map<String, T> records, {
  bool newerSchema = false,
  bool quarantined = false,
}) => (records: records, newerSchema: newerSchema, quarantined: quarantined);

/// Reads [file] and parses it. Unreadable files (I/O failure) still throw, so
/// "retry" stays meaningful. Malformed, wrong-schema or duplicate content is
/// moved to `<name>.corrupt-YYYY-MM-DD[-n]` next to it (device only, never
/// uploaded, content never logged) and the course starts empty. A file from a
/// NEWER app (OST-227) is not moved, not read further and not written: the
/// course starts empty and [V1ProgressNewerSchemaNotice] is raised instead.
/// An empty file (O2-087) holds nothing to lose: a fresh start, no notice.
/// [notify] false raises neither notice: for files that are not the course's;
/// their own store still tells it ([V1ProgressFileState.takeSetAside]).
Future<LoadedProgress<T>> loadOrQuarantine<T>(
  File file,
  DateTime Function()? now,
  Map<String, T> Function(String text) parse, {
  bool notify = true,
}) async {
  if (!await file.exists()) return _found(<String, T>{});
  try {
    // Bytes first: readAsString reports malformed UTF-8 as an I/O failure.
    final text = utf8.decode(await file.readAsBytes());
    return _found(text.trim().isEmpty ? <String, T>{} : parse(text));
  } on NewerSchemaFile {
    if (notify) V1ProgressNewerSchemaNotice._pending = true;
    return _found(<String, T>{}, newerSchema: true);
  } on FormatException {
    // Falls through to quarantine (also malformed UTF-8).
  } on TypeError {
    // A cast in parsing: wrong shape.
  } on StateError {
    // Same family: invalid structure.
  }
  await _quarantine(file, (now ?? DateTime.now)());
  (notify
          ? V1ProgressQuarantineNotice._files
          : V1ProgressQuarantineNotice._otherFiles)
      .add(file.path);
  return _found(<String, T>{}, quarantined: true);
}

/// O2-087-T1: what a store's own reads found about its one file. Unlike the
/// app-wide notices above it cannot speak about another account's file.
mixin V1ProgressFileState {
  String? _path;
  bool _newer = false;

  /// The last read found a newer app's file: nothing is shown or saved.
  bool get fileIsNewer => _newer;

  /// True once after this file was set aside; the app-wide notice is then told.
  /// Until its own account's screen takes it, the event waits (in memory).
  bool takeSetAside() =>
      V1ProgressQuarantineNotice._files.remove(_path) ||
      V1ProgressQuarantineNotice._otherFiles.remove(_path);

  /// Every read of the store's file goes through here.
  @protected
  Future<LoadedProgress<T>> noted<T>(
    File file,
    Future<LoadedProgress<T>> read,
  ) async {
    _path = file.path;
    final loaded = await read;
    _newer = loaded.newerSchema;
    return loaded;
  }
}

final RegExp _corruptName = RegExp(
  r'\.corrupt-(\d{4}-\d{2}-\d{2})(?:-(\d+))?$',
);

Future<void> _quarantine(File file, DateTime at) async {
  final u = at.toUtc();
  String two(int v) => v.toString().padLeft(2, '0');
  final stamp =
      '${u.year.toString().padLeft(4, '0')}-${two(u.month)}-${two(u.day)}';
  final base = file.uri.pathSegments.last;
  final copies = <(String, int, File)>[];
  await for (final entry in file.parent.list(followLinks: false)) {
    if (entry is! File) continue;
    final name = entry.uri.pathSegments.last;
    if (!name.startsWith('$base.corrupt-')) continue;
    final m = _corruptName.firstMatch(name);
    if (m == null) continue;
    copies.add((m[1]!, m[2] == null ? 1 : int.tryParse(m[2]!) ?? 1, entry));
  }
  var next = 1;
  for (final (date, n, _) in copies) {
    if (date == stamp && n >= next) next = n + 1;
  }
  final target = File(
    '${file.path}.corrupt-$stamp${next == 1 ? '' : '-$next'}',
  );
  await file.rename(target.path);
  // The copy just made always stays; older ones are pruned oldest-first so
  // that at most [keptCorruptCopies] remain (also if the clock went back).
  copies.sort((a, b) {
    final byDate = a.$1.compareTo(b.$1);
    return byDate != 0 ? byDate : a.$2.compareTo(b.$2);
  });
  final surplus = copies.length + 1 - keptCorruptCopies;
  if (surplus > 0) {
    for (final (_, _, old) in copies.take(surplus)) {
      // A stuck old copy must not block the course from opening.
      await old.delete().then<void>((_) {}, onError: (Object _) {});
    }
  }
}

/// Deletes a course file and a half-written temp file; `.corrupt-*` stay.
Future<void> deleteCourseFile(File file) async {
  for (final f in [file, File('${file.path}.tmp')]) {
    if (await f.exists()) await f.delete();
  }
}

abstract interface class V1PracticeProgress {
  Future<Map<String, V1PracticeRecord>> load();
  Future<V1PracticeRecord> recordRun(
    String lessonId,
    PracticeRunSummary summary, {
    DateTime? at,
  });
}

final class V1PracticeProgressStore
    with V1ProgressFileState
    implements V1PracticeProgress {
  V1PracticeProgressStore({
    this.directoryProvider,
    this.accountUserId,
    this.now,
  }) : _operations = AccountDataOperations(() async {
         final root =
             await (directoryProvider ?? getApplicationSupportDirectory)();
         return accountDataDirectory(root, accountUserId);
       });

  final Future<Directory> Function()? directoryProvider;
  final String? accountUserId;
  final DateTime Function()? now;
  final AccountDataOperations _operations;

  /// OST-131: deletes this account's progress file (and a half-written temp
  /// file). `.corrupt-*` copies stay, bounded by [keptCorruptCopies].
  Future<void> reset() => _run(deleteCourseFile, writing: true);

  Future<T> _run<T>(
    Future<T> Function(File file) operation, {
    bool writing = false,
  }) => _operations.run(
    (directory) =>
        operation(File('${directory.path}/v1_practice_progress.v1.json')),
    writing: writing,
  );

  @override
  Future<Map<String, V1PracticeRecord>> load() async =>
      (await _run(_load)).records;

  /// O2-087: like [load], but a newer app's file throws [NewerSchemaFile].
  Future<Map<String, V1PracticeRecord>> loadForExport() async {
    final loaded = await _run(_load);
    if (loaded.newerSchema) throw const NewerSchemaFile();
    return loaded.records;
  }

  /// OST-131: a damaged file is set aside (`.corrupt-<date>`), never thrown.
  /// OST-227: a newer app's file is left as it is (see [loadOrQuarantine]).
  Future<LoadedProgress<V1PracticeRecord>> _load(File file) =>
      noted(file, _read(file));

  Future<LoadedProgress<V1PracticeRecord>> _read(File file) =>
      loadOrQuarantine(file, now, (text) {
        final decoded = jsonDecode(text) as Map<String, dynamic>;
        final schemaVersion = decoded['schemaVersion'];
        if (isNewerSchema(schemaVersion)) throw const NewerSchemaFile();
        if (schemaVersion != 1) {
          throw const FormatException('Unsupported practice progress schema');
        }
        final result = <String, V1PracticeRecord>{};
        for (final item in decoded['records'] as List<dynamic>) {
          final r = V1PracticeRecord.fromJson(item as Map<String, dynamic>);
          if (result.containsKey(r.lessonId) || r.runs < 0) {
            throw const FormatException('Duplicate or invalid practice record');
          }
          result[r.lessonId] = r;
        }
        return result;
      });

  @override
  Future<V1PracticeRecord> recordRun(
    String lessonId,
    PracticeRunSummary summary, {
    DateTime? at,
  }) => _run((file) async {
    if (lessonId.isEmpty || lessonId.contains('|')) {
      throw ArgumentError('Invalid lesson id');
    }
    final loaded = await _load(file);
    final records = loaded.records;
    final next = (records[lessonId] ?? V1PracticeRecord(lessonId: lessonId))
        .withRun(summary, at ?? DateTime.now());
    records[lessonId] = next;
    // OST-227: a newer app's file is never written; the result stays in memory.
    if (loaded.newerSchema) return next;
    await _writeRecords(file, records.values.map((r) => r.toJson()));
    return next;
  }, writing: true);
}

/// Atomic write of `{schemaVersion: 1, records: [...]}` (temp + rename).
Future<void> _writeRecords(
  File file,
  Iterable<Map<String, Object?>> records,
) async {
  await file.parent.create(recursive: true);
  final temp = File('${file.path}.tmp');
  await temp.writeAsString(
    '${jsonEncode({'schemaVersion': 1, 'records': records.toList()})}\n',
    flush: true,
  );
  await temp.rename(file.path);
}

/// What a non-loop lesson completion rests on. Kept apart from
/// `measured_practice` on purpose: a self-report never reads as measured.
enum V1CheckEvidence {
  /// The learner ticked the lesson's self-check (contract §3 Ö: "kendi
  /// beyanı"). Not measured.
  selfReport('self_report'),

  /// The tuner measured every string in tune (A1 tuning lessons).
  tunerCheck('tuner_check'),

  /// F2.6: the on-screen drill passed (≥ 80% on the first try). It checks
  /// the lesson's theory part; a playing part stays unmeasured, so gates
  /// treat it like a self-report.
  drillPass('drill_pass'),

  /// A test-flow checkpoint passed: every required section (drills and
  /// clapping lines) passed. Unmeasured singing parts never decide it.
  testPass('test_pass');

  const V1CheckEvidence(this.json);
  final String json;

  static V1CheckEvidence parse(Object? value) => values.firstWhere(
    (e) => e.json == value,
    orElse: () => throw const FormatException('Unknown check evidence'),
  );
}

/// One completed v1 lesson outside the practice loop: self-check lessons,
/// held checkpoints practised as a self-check, tuner lessons. No audio, no
/// ticked items, no network — only which lesson, on what evidence, when.
final class V1LessonCheck {
  const V1LessonCheck({
    required this.lessonId,
    required this.evidence,
    required this.at,
  });

  final String lessonId;
  final V1CheckEvidence evidence;
  final DateTime at;

  bool get measured =>
      evidence == V1CheckEvidence.tunerCheck ||
      evidence == V1CheckEvidence.testPass;

  Map<String, Object?> toJson() => {
    'lessonId': lessonId,
    'evidence': evidence.json,
    'at': at.toUtc().toIso8601String(),
  };

  factory V1LessonCheck.fromJson(Map<String, dynamic> json) => V1LessonCheck(
    lessonId: json['lessonId'] as String,
    evidence: V1CheckEvidence.parse(json['evidence']),
    at: DateTime.parse(json['at'] as String),
  );
}

abstract interface class V1LessonChecks {
  Future<Map<String, V1LessonCheck>> load();

  /// Records a completion. The first record of a lesson is kept, except that
  /// a measured tuner check replaces a self-report.
  Future<V1LessonCheck> record(
    String lessonId,
    V1CheckEvidence evidence, {
    DateTime? at,
  });
}

/// Sibling of [V1PracticeProgressStore] in the same account directory:
/// `v1_lesson_checks.v1.json`.
final class V1LessonCheckStore
    with V1ProgressFileState
    implements V1LessonChecks {
  V1LessonCheckStore({this.directoryProvider, this.accountUserId, this.now})
    : _operations = AccountDataOperations(() async {
        final root =
            await (directoryProvider ?? getApplicationSupportDirectory)();
        return accountDataDirectory(root, accountUserId);
      });

  static const String fileName = 'v1_lesson_checks.v1.json';

  final Future<Directory> Function()? directoryProvider;
  final String? accountUserId;
  final DateTime Function()? now;
  final AccountDataOperations _operations;

  /// OST-131: deletes this account's lesson-check file (and a half-written
  /// temp file). `.corrupt-*` copies stay, bounded by [keptCorruptCopies].
  Future<void> reset() => _run(deleteCourseFile, writing: true);

  Future<T> _run<T>(
    Future<T> Function(File file) operation, {
    bool writing = false,
  }) => _operations.run(
    (directory) => operation(File('${directory.path}/$fileName')),
    writing: writing,
  );

  @override
  Future<Map<String, V1LessonCheck>> load() async =>
      (await _run(_load)).records;

  /// O2-087: like [load], but a newer app's file throws [NewerSchemaFile].
  Future<Map<String, V1LessonCheck>> loadForExport() async {
    final loaded = await _run(_load);
    if (loaded.newerSchema) throw const NewerSchemaFile();
    return loaded.records;
  }

  /// O2-087-T3: true when no measured check of [lessonId] is stored and the
  /// file can be trusted: not a newer app's, not damaged now, and never set
  /// aside before (the newest `.corrupt-*` copy always stays on the device).
  /// [record] would not write a newer file either; this says it first.
  Future<bool> lacksMeasuredCheck(String lessonId) => _run((file) async {
    final loaded = await _load(file);
    if (loaded.newerSchema || loaded.quarantined) return false;
    if (loaded.records[lessonId]?.measured ?? false) return false;
    final copies = '${file.uri.pathSegments.last}.corrupt-';
    return !await file.parent
        .list(followLinks: false)
        .any((e) => e.uri.pathSegments.last.startsWith(copies));
  });

  /// OST-131: a damaged file is set aside (`.corrupt-<date>`), never thrown.
  /// OST-227: a newer app's file is left as it is (see [loadOrQuarantine]).
  Future<LoadedProgress<V1LessonCheck>> _load(File file) =>
      noted(file, _read(file));

  Future<LoadedProgress<V1LessonCheck>> _read(File file) =>
      loadOrQuarantine(file, now, (text) {
        final decoded = jsonDecode(text) as Map<String, dynamic>;
        final schemaVersion = decoded['schemaVersion'];
        if (isNewerSchema(schemaVersion)) throw const NewerSchemaFile();
        if (schemaVersion != 1) {
          throw const FormatException('Unsupported lesson check schema');
        }
        final result = <String, V1LessonCheck>{};
        for (final item in decoded['records'] as List<dynamic>) {
          final c = V1LessonCheck.fromJson(item as Map<String, dynamic>);
          if (result.containsKey(c.lessonId)) {
            throw const FormatException('Duplicate lesson check');
          }
          result[c.lessonId] = c;
        }
        return result;
      });

  @override
  Future<V1LessonCheck> record(
    String lessonId,
    V1CheckEvidence evidence, {
    DateTime? at,
  }) => _run((file) async {
    if (lessonId.isEmpty || lessonId.contains('|')) {
      throw ArgumentError('Invalid lesson id');
    }
    final loaded = await _load(file);
    final checks = loaded.records;
    final next = mergeLessonCheck(
      checks[lessonId],
      V1LessonCheck(
        lessonId: lessonId,
        evidence: evidence,
        at: (at ?? DateTime.now()).toUtc(),
      ),
    );
    if (identical(next, checks[lessonId])) return next;
    checks[lessonId] = next;
    // OST-227: a newer app's file is never written; the result stays in memory.
    if (loaded.newerSchema) return next;
    await _writeRecords(file, checks.values.map((c) => c.toJson()));
    return next;
  }, writing: true);
}

/// The first completion is kept; a measured tuner check replaces a
/// self-report, and a passed drill replaces a self-report.
V1LessonCheck mergeLessonCheck(V1LessonCheck? old, V1LessonCheck next) =>
    old == null ||
        (!old.measured && next.measured) ||
        (old.evidence == V1CheckEvidence.selfReport &&
            next.evidence == V1CheckEvidence.drillPass)
    ? next
    : old;

/// Unlock rule (task F2.5, contract §6.3): the first lesson in course order is
/// open; each next one opens when the one before it has a measured pass (at
/// its opening tempo, or at the target tempo for `M!` lessons).
Set<String> unlockedLessons(
  List<String> orderedIds,
  Map<String, V1PracticeRecord> records,
) {
  final open = <String>{};
  for (var i = 0; i < orderedIds.length; i++) {
    final id = orderedIds[i];
    if (i == 0 ||
        (records[orderedIds[i - 1]]?.passed ?? false) ||
        (records[id]?.passed ?? false)) {
      open.add(id);
    }
  }
  return open;
}
