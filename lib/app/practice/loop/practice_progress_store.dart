import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart'
    show ValueNotifier, protected, visibleForTesting;
import 'package:path_provider/path_provider.dart';

import '../../account_data_directory.dart';
import '../../account_data_operations.dart';
import '../../usage_events/usage_moment.dart';
import 'practice_outcome.dart';
import 'practice_record_parts.dart';

/// F2.5 — local, per-account record of measured practice on v1 lessons.
/// Separate from the guitar journey's self-report store on purpose: this
/// file carries `evidence: measured_practice` and never claims more than the
/// counts the microphone produced. No audio, no network.
///
/// Field rules and the reasons: `docs/sync/O2-086-D-record-fields.md`.
final class V1PracticeRecord {
  /// [runs] is a count without a known device: it becomes [runsBase].
  const V1PracticeRecord({
    required this.lessonId,
    int runs = 0,
    this.runsByDevice = const {},
    this.bestAccuracy,
    this.bestHeard,
    this.bestBpm,
    this.bests = const [],
    this.lastRunAt,
    this.passedAt,
    this.passedBpm,
    this.passedCriteria,
    this.completedAt,
    this.completedBpm,
    this.completedCriteria,
    this.generation,
  }) : runsBase = runs;

  final String lessonId;

  /// Runs counted before each device had its own counter. Comes only from a
  /// format 1 file (or a merge); a shown total is never stored as a base.
  final int runsBase;

  /// Runs per device id; each device raises only its own.
  final Map<String, int> runsByDevice;

  /// All runs, as shown.
  int get runs => runsByDevice.values.fold(runsBase, (sum, n) => sum + n);

  /// Three separate highs, possibly from three runs (also stopped or looped
  /// ones). Never one result, and never compared with [bests].
  final double? bestAccuracy, bestHeard;
  final int? bestBpm;

  /// The best real attempt per criteria version, in version order.
  final List<BestAttempt> bests;
  final DateTime? lastRunAt;

  /// First measured pass of the gate (opening tempo or faster, contract
  /// §6.3); opens the next lesson.
  final DateTime? passedAt;
  final int? passedBpm;

  /// The rules of the pass; null = from before there were versions.
  final int? passedCriteria;

  /// First measured pass at the target tempo: the lesson is "completed".
  final DateTime? completedAt;
  final int? completedBpm;
  final int? completedCriteria;

  /// Deletion number ([LessonGeneration]); null = not known yet.
  final int? generation;

  bool get passed => passedAt != null;
  bool get completed => completedAt != null;

  /// Format 2 ([V1PracticeRecord.fromJson]).
  Map<String, Object?> toJson() => {
    'lessonId': lessonId,
    'runsBase': runsBase,
    'runsByDevice': runsByDevice,
    'bestAccuracy': bestAccuracy,
    'bestHeard': bestHeard,
    'bestBpm': bestBpm,
    'bests': [for (final b in bests) b.toJson()],
    'lastRunAt': lastRunAt?.toUtc().toIso8601String(),
    'passedAt': passedAt?.toUtc().toIso8601String(),
    'passedBpm': passedBpm,
    'passedCriteria': passedCriteria,
    'completedAt': completedAt?.toUtc().toIso8601String(),
    'completedBpm': completedBpm,
    'completedCriteria': completedCriteria,
    'generation': ?generation,
    'evidence': 'measured_practice',
  };

  /// Reads a format 2 row. A missing `completedAt` means "not completed".
  factory V1PracticeRecord.fromJson(Map<String, dynamic> json) =>
      V1PracticeRecord._read(json, format1: false);

  /// Reads a row of a format 1 file or of a progress copy: its total becomes
  /// [runsBase], its highs stay highs and no attempt is made up from them.
  /// Only a copy can name attempts; a format 1 file has none.
  factory V1PracticeRecord.fromFormat1(Map<String, dynamic> json) =>
      V1PracticeRecord._read(json, format1: true);

  factory V1PracticeRecord._read(
    Map<String, dynamic> json, {
    required bool format1,
  }) {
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
    final legacy = format1 && !json.containsKey('completedAt');
    final base = json[format1 ? 'runs' : 'runsBase'] as int;
    final byDevice = format1
        ? const <String, int>{}
        : (json['runsByDevice'] as Map<String, dynamic>).cast<String, int>();
    if (base < 0 || byDevice.values.any((n) => n < 0)) {
      throw const FormatException('Invalid run count');
    }
    var bests = const <BestAttempt>[];
    final attempts = format1 && !json.containsKey('bests')
        ? const <dynamic>[]
        : json['bests'] as List<dynamic>;
    for (final b in attempts) {
      final next = BestAttempt.fromJson(b as Map<String, dynamic>);
      bests = BestAttempt.fold(bests, next);
    }
    return V1PracticeRecord(
      lessonId: json['lessonId'] as String,
      runs: base,
      runsByDevice: byDevice,
      bestAccuracy: number('bestAccuracy'),
      bestHeard: number('bestHeard'),
      bestBpm: json['bestBpm'] as int?,
      bests: bests,
      lastRunAt: date('lastRunAt'),
      passedAt: passedAt,
      passedBpm: json['passedBpm'] as int?,
      passedCriteria: json['passedCriteria'] as int?,
      completedAt: legacy ? passedAt : date('completedAt'),
      completedBpm: legacy
          ? json['passedBpm'] as int?
          : json['completedBpm'] as int?,
      completedCriteria: json['completedCriteria'] as int?,
      generation: format1 ? null : json['generation'] as int?,
    );
  }

  /// Folds one finished run in. A pass is kept once reached. The run counts
  /// for [deviceId]; the default is for records that are never stored. A
  /// record that names [maxDevices] others counts no run of a new one.
  V1PracticeRecord withRun(
    PracticeRunSummary s,
    DateTime at, {
    String deviceId = 'in-memory',
    int? generation,
  }) {
    double? best(double? old, double? next) => next == null
        ? old
        : old == null || next > old
        ? next
        : old;
    final passes = s.gate.passed && passedAt == null;
    final completes = s.gate.completed && completedAt == null;
    final attempt = BestAttempt.of(s, at);
    return V1PracticeRecord(
      lessonId: lessonId,
      runs: runsBase,
      runsByDevice: {
        ...runsByDevice,
        if (runsByDevice.length < maxDevices ||
            runsByDevice.containsKey(deviceId))
          deviceId: (runsByDevice[deviceId] ?? 0) + 1,
      },
      // O2-070: a run that was hardly heard, or largely not judged, sets no
      // accuracy.
      bestAccuracy: best(bestAccuracy, s.verdictWithheld ? null : s.accuracy),
      bestHeard: best(bestHeard, s.total == 0 ? null : s.heard),
      bestBpm: s.gate.passed && (bestBpm == null || s.bpm > bestBpm!)
          ? s.bpm
          : bestBpm,
      bests: attempt == null ? bests : BestAttempt.fold(bests, attempt),
      lastRunAt: at.toUtc(),
      passedAt: passes ? at.toUtc() : passedAt,
      passedBpm: passes ? s.bpm : passedBpm,
      passedCriteria: passes ? practiceCriteriaVersion : passedCriteria,
      completedAt: completes ? at.toUtc() : completedAt,
      completedBpm: completes ? s.bpm : completedBpm,
      completedCriteria: completes
          ? practiceCriteriaVersion
          : completedCriteria,
      generation: generation ?? this.generation,
    );
  }

  /// `docs/sync/O2-086-D-record-fields.md`, section 7.
  static const int maxDevices = 64;

  V1PracticeRecord withGeneration(int? generation) => V1PracticeRecord(
    lessonId: lessonId,
    runs: runsBase,
    runsByDevice: runsByDevice,
    bestAccuracy: bestAccuracy,
    bestHeard: bestHeard,
    bestBpm: bestBpm,
    bests: bests,
    lastRunAt: lastRunAt,
    passedAt: passedAt,
    passedBpm: passedBpm,
    passedCriteria: passedCriteria,
    completedAt: completedAt,
    completedBpm: completedBpm,
    completedCriteria: completedCriteria,
    generation: generation,
  );
}

/// Told after each saved result, so that syncing can send it. It carries
/// nothing: not which account, lesson or result.
final ValueNotifier<int> progressSaved = ValueNotifier<int>(0);

/// Told after syncing changed the files, so that an open screen reads them
/// again. It carries nothing either.
final ValueNotifier<int> progressMerged = ValueNotifier<int>(0);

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
/// NEWER app was found and left untouched ([isNewerSchema]). It is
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

/// The format this app writes to the practice, lesson-check and test-part
/// files (O2-085-T1). It reads 1 too; an older app leaves a 2 untouched.
const int progressFileFormat = 2;

/// OST-227: a parser throws this for a file written by a NEWER app. Only an
/// int schemaVersion above the known one counts ([isNewerSchema]); anything
/// else that is not known (0, -1, "2", 2.5, null, missing) is still damage.
final class NewerSchemaFile implements Exception {
  const NewerSchemaFile();
}

/// [newestKnown]: the highest format this app reads for that very file.
bool isNewerSchema(Object? schemaVersion, int newestKnown) =>
    schemaVersion is int && schemaVersion > newestKnown;

/// The format of a decoded course file: 1 or [progressFileFormat].
int progressFormatOf(Map<String, dynamic> file) {
  final format = file['schemaVersion'];
  if (isNewerSchema(format, progressFileFormat)) throw const NewerSchemaFile();
  if (format is! int || format < 1) {
    throw const FormatException('Unsupported progress file format');
  }
  return format;
}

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
/// moved to `<name>.corrupt-YYYY-MM-DD[-n]` in [damagedCopies] (device only, not
/// in its backup, never uploaded or logged) and the course starts empty. A file from a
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
  // Before the move, so that an end of the app in between loses no notice.
  try {
    await _untold(file.path).create();
  } on FileSystemException {
    // The course must open; the notice then lives as long as this run.
  }
  await _quarantine(file, (now ?? DateTime.now)());
  (notify
          ? V1ProgressQuarantineNotice._files
          : V1ProgressQuarantineNotice._otherFiles)
      .add(file.path);
  return _found(<String, T>{}, quarantined: true);
}

/// O2-087: an empty file beside a course file that was set aside, until a screen
/// has told it. It lies in the account's folder and leaves with it.
File _untold(String path) => File('$path.untold');

/// O2-087-T1: what a store's own reads found about its one file. Unlike the
/// app-wide notices above it cannot speak about another account's file.
mixin V1ProgressFileState {
  String? _path;
  bool _newer = false;

  /// The last read found a newer app's file: nothing is shown or saved.
  bool get fileIsNewer => _newer;

  /// True once after this file was set aside; the app-wide notice is then told.
  /// Until its own account's screen takes it, the event waits, also over the
  /// end of the app.
  bool takeSetAside() {
    final path = _path;
    if (path == null) return false;
    var untold =
        V1ProgressQuarantineNotice._files.remove(path) ||
        V1ProgressQuarantineNotice._otherFiles.remove(path);
    try {
      final kept = _untold(path);
      if (kept.existsSync()) {
        untold = true;
        kept.deleteSync();
      }
    } on FileSystemException {
      // Told now, and perhaps once more.
    }
    return untold;
  }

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

Future<void> _quarantine(File file, DateTime at) async {
  final u = at.toUtc();
  String two(int v) => v.toString().padLeft(2, '0');
  final stamp =
      '${u.year.toString().padLeft(4, '0')}-${two(u.month)}-${two(u.day)}';
  final base = file.uri.pathSegments.last;
  Directory folder;
  try {
    folder = await damagedCopies(file.parent);
    await folder.create(recursive: true);
  } on FileSystemException {
    // The course must open: set aside next to the file, as older builds did.
    // The next start moves it (`settleDamagedCopies`).
    folder = file.parent;
  }
  final copies = <(String, int, File)>[];
  await for (final entry in folder.list(followLinks: false)) {
    if (entry is! File) continue;
    final name = entry.uri.pathSegments.last;
    if (!name.startsWith('$base.corrupt-')) continue;
    final m = damagedCopyName.firstMatch(name);
    if (m == null) continue;
    copies.add((m[1]!, m[2] == null ? 1 : int.tryParse(m[2]!) ?? 1, entry));
  }
  var next = 1;
  for (final (date, n, _) in copies) {
    if (date == stamp && n >= next) next = n + 1;
  }
  final target = File(
    '${folder.path}/$base.corrupt-$stamp${next == 1 ? '' : '-$next'}',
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

/// Deletes a course file and a half-written temp file; `.corrupt-*` stay. What
/// was not told yet about the file is no news after the learner emptied it.
Future<void> deleteCourseFile(File file) async {
  V1ProgressQuarantineNotice._files.remove(file.path);
  V1ProgressQuarantineNotice._otherFiles.remove(file.path);
  for (final f in [file, File('${file.path}.tmp'), _untold(file.path)]) {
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
    (directory) => operation(practiceProgressFile(directory)),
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
  /// [header] is filled only from a file that was read whole.
  Future<LoadedProgress<V1PracticeRecord>> _load(
    File file, [
    PracticeFileHeader? header,
  ]) => noted(file, _read(file, header));

  Future<LoadedProgress<V1PracticeRecord>> _read(
    File file,
    PracticeFileHeader? header,
  ) => loadOrQuarantine(
    file,
    now,
    (text) => decodePracticeFile(text, header ?? PracticeFileHeader()),
  );

  @override
  Future<V1PracticeRecord> recordRun(
    String lessonId,
    PracticeRunSummary summary, {
    DateTime? at,
  }) => _run((file) async {
    if (lessonId.isEmpty || lessonId.contains('|')) {
      throw ArgumentError('Invalid lesson id');
    }
    final header = PracticeFileHeader();
    final loaded = await _load(file, header);
    final records = loaded.records;
    final before = records[lessonId];
    final next = (before ?? V1PracticeRecord(lessonId: lessonId)).withRun(
      summary,
      at ?? DateTime.now(),
      deviceId: header.deviceId,
      generation: header.numberForWriting(lessonId),
    );
    records[lessonId] = next;
    // OST-227: a newer app's file is never written; the result stays in memory.
    if (loaded.newerSchema) return next;
    await writeProgressFile(file, encodePracticeFile(records.values, header));
    progressSaved.value++;
    if (next.passed && !(before?.passed ?? false)) {
      noteUsage(UsageMoment.lessonDone);
    }
    return next;
  }, writing: true);
}

File practiceProgressFile(Directory accountDirectory) =>
    File('${accountDirectory.path}/v1_practice_progress.v1.json');

/// Fills [header]; rows that a deletion left behind are not returned.
Map<String, V1PracticeRecord> decodePracticeFile(
  String text,
  PracticeFileHeader header,
) {
  final decoded = jsonDecode(text) as Map<String, dynamic>;
  final read = progressFormatOf(decoded) == 1
      ? V1PracticeRecord.fromFormat1
      : V1PracticeRecord.fromJson;
  final result = <String, V1PracticeRecord>{};
  for (final item in decoded['records'] as List<dynamic>) {
    final r = read(item as Map<String, dynamic>);
    if (result.containsKey(r.lessonId)) {
      throw const FormatException('Duplicate practice record');
    }
    result[r.lessonId] = r;
  }
  header.read(decoded);
  return result..removeWhere((id, r) => !header.uses(id, r.generation));
}

Map<String, Object?> encodePracticeFile(
  Iterable<V1PracticeRecord> records,
  PracticeFileHeader header,
) => {
  'schemaVersion': progressFileFormat,
  ...header.toJson(),
  'records': [for (final r in records) r.toJson()],
};

/// Atomic write (temp + rename). Only inside the write queue of the account's
/// directory ([AccountDataOperations]).
Future<void> writeProgressFile(File file, Map<String, Object?> content) async {
  await file.parent.create(recursive: true);
  final temp = File('${file.path}.tmp');
  await temp.writeAsString('${jsonEncode(content)}\n', flush: true);
  await temp.rename(file.path);
}

/// The header of the practice file beside another progress file, with the whole
/// decoded file; null when there is none that this app can read (its own store
/// sets a damaged one aside) or when it has no numbers.
Future<(PracticeFileHeader, Map<String, dynamic>)?> _practiceHeader(
  Directory directory,
) async {
  try {
    final file = practiceProgressFile(directory);
    if (!await file.exists()) return null;
    final text = utf8.decode(await file.readAsBytes());
    // Until the account has synced there are no numbers: no second parse.
    if (!text.contains('"generations"')) return null;
    final decoded = jsonDecode(text) as Map<String, dynamic>;
    if (progressFormatOf(decoded) == 1) return null;
    return (PracticeFileHeader()..read(decoded), decoded);
  } on NewerSchemaFile {
    return null;
  } on FormatException {
    return null;
  } on TypeError {
    return null;
  }
}

/// Which rows of a file beside the practice file are still in use.
Future<bool Function(String lessonId, int? generation)> rowsInUse(
  Directory directory,
) async =>
    (await _practiceHeader(directory))?.$1.uses ?? (String _, int? _) => true;

/// The number for a new row in a file beside the practice file; null = not
/// known yet. A restart after a deletion is written to the header first: a cut
/// between the two writes then leaves an empty lesson, never a row in use that
/// counts as deleted.
Future<int?> numberForNewRow(Directory directory, String lessonId) async {
  final found = await _practiceHeader(directory);
  if (found == null) return null;
  final (header, file) = found;
  final restart = header.generations[lessonId]?.deleted ?? false;
  final number = header.numberForWriting(lessonId);
  if (restart) {
    await writeProgressFile(practiceProgressFile(directory), {
      ...file,
      ...header.toJson(),
    });
  }
  return number;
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
    this.criteria,
    this.generation,
  });

  final String lessonId;
  final V1CheckEvidence evidence;
  final DateTime at;

  /// The rules it was measured with ([practiceCriteriaVersion]); null = a
  /// self-report, or from before there were versions.
  final int? criteria;

  /// Deletion number ([LessonGeneration]); null = not known yet.
  final int? generation;

  V1LessonCheck withGeneration(int? generation) => V1LessonCheck(
    lessonId: lessonId,
    evidence: evidence,
    at: at,
    criteria: criteria,
    generation: generation,
  );

  bool get measured =>
      evidence == V1CheckEvidence.tunerCheck ||
      evidence == V1CheckEvidence.testPass;

  Map<String, Object?> toJson() => {
    'lessonId': lessonId,
    'evidence': evidence.json,
    'at': at.toUtc().toIso8601String(),
    'criteria': criteria,
    'generation': ?generation,
  };

  factory V1LessonCheck.fromJson(Map<String, dynamic> json) => V1LessonCheck(
    lessonId: json['lessonId'] as String,
    evidence: V1CheckEvidence.parse(json['evidence']),
    at: DateTime.parse(json['at'] as String),
    criteria: json['criteria'] as int?,
    generation: json['generation'] as int?,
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
  /// The copies are not in a device backup: on a restored phone a file set
  /// aside before counts as never damaged, and a missing pass can be written.
  Future<bool> lacksMeasuredCheck(String lessonId) => _run((file) async {
    final loaded = await _load(file);
    if (loaded.newerSchema || loaded.quarantined) return false;
    if (loaded.records[lessonId]?.measured ?? false) return false;
    final copies = '${file.uri.pathSegments.last}.corrupt-';
    final folder = await damagedCopies(file.parent);
    return !await folder.exists() ||
        !await folder
            .list(followLinks: false)
            .any((e) => e.uri.pathSegments.last.startsWith(copies));
  });

  /// OST-131: a damaged file is set aside (`.corrupt-<date>`), never thrown.
  /// OST-227: a newer app's file is left as it is (see [loadOrQuarantine]).
  Future<LoadedProgress<V1LessonCheck>> _load(File file) =>
      noted(file, _read(file));

  Future<LoadedProgress<V1LessonCheck>> _read(File file) async {
    final loaded = await loadOrQuarantine(file, now, decodeLessonChecks);
    if (loaded.records.isEmpty) return loaded;
    final inUse = await rowsInUse(file.parent);
    loaded.records.removeWhere((id, c) => !inUse(id, c.generation));
    return loaded;
  }

  /// [criteria]: the rules of a measured check; a self-report has none.
  @override
  Future<V1LessonCheck> record(
    String lessonId,
    V1CheckEvidence evidence, {
    DateTime? at,
    int? criteria = practiceCriteriaVersion,
  }) => _run((file) async {
    if (lessonId.isEmpty || lessonId.contains('|')) {
      throw ArgumentError('Invalid lesson id');
    }
    final loaded = await _load(file);
    final checks = loaded.records;
    var next = mergeLessonCheck(
      checks[lessonId],
      V1LessonCheck(
        lessonId: lessonId,
        evidence: evidence,
        at: (at ?? DateTime.now()).toUtc(),
        criteria: evidence == V1CheckEvidence.selfReport ? null : criteria,
        generation: checks[lessonId]?.generation,
      ),
    );
    if (identical(next, checks[lessonId])) return next;
    // OST-227: a newer app's file is never written; the result stays in memory.
    if (loaded.newerSchema) return next;
    final number = await numberForNewRow(file.parent, lessonId);
    if (number != null) next = next.withGeneration(number);
    final first = !checks.containsKey(lessonId);
    checks[lessonId] = next;
    await writeProgressFile(file, encodeLessonChecks(checks.values));
    progressSaved.value++;
    if (first) noteUsage(UsageMoment.lessonDone);
    return next;
  }, writing: true);
}

Map<String, V1LessonCheck> decodeLessonChecks(String text) {
  final decoded = jsonDecode(text) as Map<String, dynamic>;
  progressFormatOf(decoded);
  final result = <String, V1LessonCheck>{};
  for (final item in decoded['records'] as List<dynamic>) {
    final c = V1LessonCheck.fromJson(item as Map<String, dynamic>);
    if (result.containsKey(c.lessonId)) {
      throw const FormatException('Duplicate lesson check');
    }
    result[c.lessonId] = c;
  }
  return result;
}

Map<String, Object?> encodeLessonChecks(Iterable<V1LessonCheck> checks) => {
  'schemaVersion': progressFileFormat,
  'records': [for (final c in checks) c.toJson()],
};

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
