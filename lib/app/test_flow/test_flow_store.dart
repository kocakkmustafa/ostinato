import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../account_data_directory.dart';
import '../account_data_operations.dart';
import '../practice/loop/practice_outcome.dart' show practiceCriteriaVersion;
import '../practice/loop/practice_progress_store.dart'
    show
        NewerSchemaFile,
        V1ProgressFileState,
        deleteCourseFile,
        loadOrQuarantine,
        numberForNewRow,
        progressFileFormat,
        progressFormatOf,
        progressSaved,
        rowsInUse;

/// One section's latest result in a test flow. A passed section stays passed;
/// a later different result never undoes it (only failed parts are retried).
final class TestSectionResult {
  const TestSectionResult({
    required this.index,
    required this.passed,
    required this.at,
    this.criteria,
    this.generation,
  });

  /// The part's identity: its place in the lesson file. The order is pinned
  /// (`test/o2_085_t1_record_format_test.dart`); new parts go to the end.
  final int index;
  final bool passed;
  final DateTime at;

  /// The rules it was judged with ([practiceCriteriaVersion]); null = a
  /// self-check, or from before there were versions.
  final int? criteria;

  /// Deletion number; null = not known yet.
  final int? generation;

  TestSectionResult withGeneration(int? generation) => TestSectionResult(
    index: index,
    passed: passed,
    at: at,
    criteria: criteria,
    generation: generation,
  );

  Map<String, Object?> toJson() => {
    'index': index,
    'passed': passed,
    'at': at.toUtc().toIso8601String(),
    'criteria': criteria,
    'generation': ?generation,
  };

  factory TestSectionResult.fromJson(Map<String, dynamic> json) =>
      TestSectionResult(
        index: json['index'] as int,
        passed: json['passed'] as bool,
        at: DateTime.parse(json['at'] as String),
        criteria: json['criteria'] as int?,
        generation: json['generation'] as int?,
      );
}

abstract interface class TestFlowProgress {
  /// Section results of [lessonId] by section index.
  Future<Map<int, TestSectionResult>> load(String lessonId);

  Future<TestSectionResult> record(
    String lessonId,
    int index, {
    required bool passed,
    DateTime? at,
  });
}

/// `v1_test_flow.v1.json` beside the lesson checks in the account directory,
/// so the flow resumes at the first unfinished part after a restart. Local
/// only: no audio, no answers, only which part passed and when.
///
/// O2-087: a damaged file is set aside (`.corrupt-<date>`) and the parts start
/// again; a NEWER app's file is never written: load and record throw
/// [NewerSchemaFile].
final class TestFlowStore with V1ProgressFileState implements TestFlowProgress {
  TestFlowStore({this.directoryProvider, this.accountUserId, this.now})
    : _operations = AccountDataOperations(() async {
        final root =
            await (directoryProvider ?? getApplicationSupportDirectory)();
        return accountDataDirectory(root, accountUserId);
      });

  static const String fileName = 'v1_test_flow.v1.json';

  final Future<Directory> Function()? directoryProvider;
  final String? accountUserId;
  final DateTime Function()? now;
  final AccountDataOperations _operations;

  Future<T> _run<T>(
    Future<T> Function(File file) operation, {
    bool writing = false,
  }) => _operations.run(
    (directory) => operation(File('${directory.path}/$fileName')),
    writing: writing,
  );

  Future<Map<String, Map<int, TestSectionResult>>> _loadAll(File file) async {
    final loaded = await noted(
      file,
      loadOrQuarantine(file, now, decodeTestParts, notify: false),
    );
    if (loaded.newerSchema) throw const NewerSchemaFile();
    final all = loaded.records;
    if (all.isEmpty) return all;
    return partsInUse(all, await rowsInUse(file.parent));
  }

  /// The learner's own reset of the lesson progress.
  Future<void> reset() => _run(deleteCourseFile, writing: true);

  /// Every lesson's section results (O2-087: the progress copy).
  Future<Map<String, Map<int, TestSectionResult>>> loadAll() => _run(_loadAll);

  /// Lessons with a stored part, for the unlock state (`V1CourseState`). A file
  /// that cannot be read opens nothing. With [peek] a damaged file is left as
  /// it is, for a screen that cannot tell the learner about it.
  Future<Set<String>> startedTests({bool peek = false}) async {
    try {
      final all = await (peek ? _run(_peek) : loadAll());
      return {
        for (final MapEntry(key: id, value: parts) in all.entries)
          if (parts.isNotEmpty) id,
      };
    } on Object {
      return const {};
    }
  }

  static Future<TestParts> _peek(File file) async => await file.exists()
      ? partsInUse(
          decodeTestParts(await file.readAsString()),
          await rowsInUse(file.parent),
        )
      : const {};

  @override
  Future<Map<int, TestSectionResult>> load(String lessonId) =>
      _run((file) async => (await _loadAll(file))[lessonId] ?? {});

  /// [criteria]: null for a part that is not measured (a self-check).
  @override
  Future<TestSectionResult> record(
    String lessonId,
    int index, {
    required bool passed,
    DateTime? at,
    int? criteria = practiceCriteriaVersion,
  }) => _run((file) async {
    if (lessonId.isEmpty || index < 0) throw ArgumentError('Invalid section');
    final all = await _loadAll(file);
    final sections = all[lessonId] ??= {};
    final old = sections[index];
    var next = mergeSectionResult(
      old,
      TestSectionResult(
        index: index,
        passed: passed,
        at: (at ?? DateTime.now()).toUtc(),
        criteria: criteria,
        generation: old?.generation,
      ),
    );
    if (identical(next, old)) return next;
    final number = await numberForNewRow(file.parent, lessonId);
    if (number != null) next = next.withGeneration(number);
    sections[index] = next;
    await writeTestParts(file, all);
    progressSaved.value++;
    return next;
  }, writing: true);
}

typedef TestParts = Map<String, Map<int, TestSectionResult>>;

TestParts decodeTestParts(String text) {
  final decoded = jsonDecode(text) as Map<String, dynamic>;
  progressFormatOf(decoded);
  final lessons = decoded['lessons'] as Map<String, dynamic>;
  return {
    for (final e in lessons.entries)
      e.key: {
        for (final r in e.value as List<dynamic>)
          (r as Map<String, dynamic>)['index'] as int:
              TestSectionResult.fromJson(r),
      },
  };
}

/// Without the rows that a deletion left behind.
TestParts partsInUse(TestParts all, bool Function(String, int?) inUse) => {
  for (final MapEntry(key: id, value: parts) in all.entries)
    if (parts.isEmpty || parts.values.any((p) => inUse(id, p.generation)))
      id: {
        for (final p in parts.values)
          if (inUse(id, p.generation)) p.index: p,
      },
};

/// Atomic write (temp + rename), only inside the write queue of the account's
/// directory.
Future<void> writeTestParts(File file, TestParts all) async {
  await file.parent.create(recursive: true);
  final tmp = File('${file.path}.tmp');
  await tmp.writeAsString(
    jsonEncode({
      'schemaVersion': progressFileFormat,
      'lessons': {
        for (final e in all.entries)
          e.key: [for (final r in e.value.values) r.toJson()],
      },
    }),
    flush: true,
  );
  await tmp.rename(file.path);
}

/// A pass is kept; anything else takes the latest result.
TestSectionResult mergeSectionResult(
  TestSectionResult? old,
  TestSectionResult next,
) => old != null && old.passed ? old : next;

/// The test pass that follows from [parts] when every part in [required] is
/// passed, else null. Every phone that knows the same parts gets the same one:
/// the time of the last pass that was needed, and the lowest criteria version
/// among them (null when one has none).
({DateTime at, int? criteria})? testPassOf(
  Map<int, TestSectionResult> parts,
  Iterable<int> required,
) {
  final passes = [for (final i in required) ?parts[i]].where((p) => p.passed);
  if (passes.isEmpty || passes.length < required.length) return null;
  final versions = [for (final p in passes) p.criteria];
  return (
    at: passes.map((p) => p.at).reduce((a, b) => b.isAfter(a) ? b : a),
    criteria: versions.contains(null)
        ? null
        : versions.nonNulls.reduce((a, b) => b < a ? b : a),
  );
}
