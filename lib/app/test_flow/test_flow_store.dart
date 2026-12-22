import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../account_data_directory.dart';
import '../account_data_operations.dart';
import '../practice/loop/practice_outcome.dart' show practiceCriteriaVersion;
import '../practice/loop/practice_progress_store.dart'
    show
        NewerSchemaFile,
        deleteCourseFile,
        loadOrQuarantine,
        progressFileFormat,
        progressFormatOf;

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

  /// Deletion generation; null = not known yet. Only kept (O2-088 sets it).
  final int? generation;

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
final class TestFlowStore implements TestFlowProgress {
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

  static bool _quarantined = false;

  /// True once after a damaged file was set aside; clears the flag.
  static bool takeQuarantined() {
    final taken = _quarantined;
    _quarantined = false;
    return taken;
  }

  Future<T> _run<T>(
    Future<T> Function(File file) operation, {
    bool writing = false,
  }) => _operations.run(
    (directory) => operation(File('${directory.path}/$fileName')),
    writing: writing,
  );

  Future<Map<String, Map<int, TestSectionResult>>> _loadAll(File file) async {
    final loaded = await loadOrQuarantine(file, now, _parse, notify: false);
    if (loaded.newerSchema) throw const NewerSchemaFile();
    if (loaded.quarantined) _quarantined = true;
    return loaded.records;
  }

  static Map<String, Map<int, TestSectionResult>> _parse(String text) {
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

  /// The learner's own reset of the lesson progress.
  Future<void> reset() => _run(deleteCourseFile, writing: true);

  /// Every lesson's section results (O2-087: the progress copy).
  Future<Map<String, Map<int, TestSectionResult>>> loadAll() => _run(_loadAll);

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
    final next = mergeSectionResult(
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
    sections[index] = next;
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
    return next;
  }, writing: true);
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
