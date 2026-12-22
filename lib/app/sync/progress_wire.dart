import 'dart:convert';

import '../../src/rust/api.dart';
import '../practice/loop/practice_progress_store.dart' show progressFileFormat;

/// How a lesson record looks on the way to and from the service
/// (`motion-ostinato-progress`, core `docs/sync/O2-082-D-...`, section 3).
/// Shares are whole millionths, instants whole UTC milliseconds.
/// Pinned by `test/fixtures/ostinato_progress_format2.v1.json`, the same file
/// as in core.

final RegExp _lessonId = RegExp(r'^[a-z]{3}-s\d(-[a-z0-9]{1,8}){1,3}$');

/// Whether the service takes this lesson id. All catalog ids are of this form.
bool isSyncedLesson(String lessonId) =>
    lessonId.length <= 40 && _lessonId.hasMatch(lessonId);

String courseOfLesson(String lessonId) => lessonId.split('-').first;

int? _millionths(double? share) =>
    share == null ? null : (share * 1000000).round();

double? _share(Object? millionths) =>
    millionths == null ? null : (millionths as int) / 1000000;

Map<String, Object?>? _passJson(ProgressPass? pass) => pass == null
    ? null
    : {'at': pass.at, 'bpm': pass.bpm, 'criteria': pass.criteria};

/// The payload of a record that is not deleted. Lists and ids are in a fixed
/// order, so that equal records give equal text.
Map<String, Object?> payloadOf(ProgressRecord r) => {
  'updatedAt': r.updatedAt,
  'runsBase': r.runsBase,
  'runsByDevice': {
    for (final d in [
      ...r.runsByDevice,
    ]..sort((a, b) => a.deviceId.compareTo(b.deviceId)))
      d.deviceId: d.runs,
  },
  'bestAccuracyMillionths': _millionths(r.bestAccuracy),
  'bestHeardMillionths': _millionths(r.bestHeard),
  'bestBpm': r.bestBpm,
  'bests': [
    for (final b in [
      ...r.bests,
    ]..sort((a, b) => a.criteria.compareTo(b.criteria)))
      {
        'criteria': b.criteria,
        'passed': b.passed,
        'bpm': b.bpm,
        'correct': b.correct,
        'different': b.different,
        'unheard': b.unheard,
        'at': b.at,
      },
  ],
  'lastRunAt': r.lastRunAt,
  'passed': _passJson(r.passed),
  'completed': _passJson(r.completed),
  'check': switch (r.check) {
    null => null,
    final c => {'evidence': c.evidence, 'at': c.at, 'criteria': c.criteria},
  },
  'parts': [
    for (final p in [
      ...r.parts,
    ]..sort((a, b) => a.index.compareTo(b.index)))
      {
        'index': p.index,
        'passed': p.passed,
        'at': p.at,
        'criteria': p.criteria,
      },
  ],
};

/// A short print of what a record says: equal records have equal prints on
/// every phone. Who wrote it last, and when, is not part of it. 64-bit
/// FNV-1a: it tells changes apart, it protects nothing.
String printOf(ProgressRecord r) => shortPrint([
  r.generation,
  r.deleted,
  if (!r.deleted) payloadOf(r)..remove('updatedAt'),
]);

String shortPrint(Object? value) {
  var hash = 0xcbf29ce484222325;
  for (final byte in utf8.encode(jsonEncode(value))) {
    hash = (hash ^ byte) * 0x100000001b3;
  }
  return hash.toUnsigned(64).toRadixString(16);
}

/// A deletion mark. It carries no progress; [deviceId] is only who wrote it.
ProgressRecord deletionMark(
  String lessonId,
  int generation, {
  required String deviceId,
}) => ProgressRecord(
  format: progressFileFormat,
  courseId: courseOfLesson(lessonId),
  lessonId: lessonId,
  generation: generation,
  deleted: true,
  updatedAt: 0,
  deviceId: deviceId,
  runsBase: 0,
  runsByDevice: const [],
  bests: const [],
  parts: const [],
);

/// One record as the service holds it.
final class ServerRecord {
  const ServerRecord({
    required this.lessonId,
    required this.generation,
    required this.deleted,
    required this.versionTag,
    required this.record,
  });

  final String lessonId;
  final int generation;
  final bool deleted;

  /// The version that the next change must name.
  final String versionTag;

  /// Null when this app does not understand it: a newer format, or a shape it
  /// does not know. Such a record is left alone.
  final ProgressRecord? record;

  /// Throws ([FormatException] or [TypeError]) when not even the head is as
  /// agreed; then nothing of the answer may be used.
  factory ServerRecord.fromJson(Map<String, dynamic> json) {
    final lessonId = json['lessonId'] as String;
    final generation = json['generation'] as int;
    final deleted = json['deleted'] as bool;
    if (!isSyncedLesson(lessonId) ||
        json['courseId'] != courseOfLesson(lessonId) ||
        generation < 0) {
      throw const FormatException('Not a progress record');
    }
    ProgressRecord? record;
    if (deleted) {
      record = deletionMark(
        lessonId,
        generation,
        deviceId: json['deviceId'] as String,
      );
    } else if (json['format'] == progressFileFormat) {
      try {
        record = _read(json, lessonId, generation);
      } on FormatException {
        record = null;
      } on TypeError {
        record = null;
      }
    }
    return ServerRecord(
      lessonId: lessonId,
      generation: generation,
      deleted: deleted,
      versionTag: json['versionTag'] as String,
      record: record,
    );
  }
}

ProgressRecord _read(
  Map<String, dynamic> json,
  String lessonId,
  int generation,
) {
  final p = json['payload'] as Map<String, dynamic>;
  Iterable<Map<String, dynamic>> list(String key) =>
      (p[key] as List<dynamic>).cast<Map<String, dynamic>>();
  ProgressPass? pass(String key) => switch (p[key]) {
    null => null,
    final Map<String, dynamic> m => ProgressPass(
      at: m['at'] as int,
      bpm: m['bpm'] as int?,
      criteria: m['criteria'] as int?,
    ),
    _ => throw const FormatException('Not a pass'),
  };
  final check = p['check'] as Map<String, dynamic>?;
  return ProgressRecord(
    format: progressFileFormat,
    courseId: courseOfLesson(lessonId),
    lessonId: lessonId,
    generation: generation,
    deleted: false,
    updatedAt: p['updatedAt'] as int,
    deviceId: json['deviceId'] as String,
    runsBase: p['runsBase'] as int,
    runsByDevice: [
      for (final e in (p['runsByDevice'] as Map<String, dynamic>).entries)
        ProgressDeviceRuns(deviceId: e.key, runs: e.value as int),
    ],
    bestAccuracy: _share(p['bestAccuracyMillionths']),
    bestHeard: _share(p['bestHeardMillionths']),
    bestBpm: p['bestBpm'] as int?,
    bests: [
      for (final b in list('bests'))
        ProgressAttempt(
          criteria: b['criteria'] as int,
          passed: b['passed'] as bool,
          bpm: b['bpm'] as int,
          correct: b['correct'] as int,
          different: b['different'] as int,
          unheard: b['unheard'] as int,
          at: b['at'] as int,
        ),
    ],
    lastRunAt: p['lastRunAt'] as int?,
    passed: pass('passed'),
    completed: pass('completed'),
    check: check == null
        ? null
        : ProgressCheck(
            evidence: check['evidence'] as String,
            at: check['at'] as int,
            criteria: check['criteria'] as int?,
          ),
    parts: [
      for (final s in list('parts'))
        ProgressTestSection(
          index: s['index'] as int,
          passed: s['passed'] as bool,
          at: s['at'] as int,
          criteria: s['criteria'] as int?,
        ),
    ],
  );
}

/// One change to send. The service answers a repeat of the same operation
/// with the same result.
Map<String, Object?> operationOf(
  ProgressRecord r, {
  required String operationId,
  required String deviceId,
  required String? baseTag,
}) => {
  'operationId': operationId,
  'courseId': r.courseId,
  'lessonId': r.lessonId,
  'generation': r.generation,
  'deleted': r.deleted,
  'format': r.format,
  'deviceId': deviceId,
  'baseTag': baseTag,
  'payload': r.deleted ? null : payloadOf(r),
};
