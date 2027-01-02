import 'dart:convert';
import 'dart:io';

import 'piano/piano_tuning.dart';
import 'practice/loop/practice_progress_store.dart';
import 'practice/setup/setup_profile_store.dart';
import 'test_flow/test_flow_store.dart';

/// The three stores a [ProgressExport] of one account is read from. The caller
/// keeps them to ask what the reads found (`V1ProgressFileState`).
final class ProgressExportStores {
  ProgressExportStores(
    String? accountUserId, {
    Future<Directory> Function()? directoryProvider,
    DateTime Function()? now,
  }) : practice = V1PracticeProgressStore(
         accountUserId: accountUserId,
         directoryProvider: directoryProvider,
         now: now,
       ),
       checks = V1LessonCheckStore(
         accountUserId: accountUserId,
         directoryProvider: directoryProvider,
         now: now,
       ),
       testParts = TestFlowStore(
         accountUserId: accountUserId,
         directoryProvider: directoryProvider,
         now: now,
       ),
       _device = FileSetupProfileStore(directoryProvider: directoryProvider),
       _now = now ?? DateTime.now;

  final V1PracticeProgressStore practice;
  final V1LessonCheckStore checks;
  final TestFlowStore testParts;

  /// O2-164: of this phone, not of the account.
  final SetupProfileStore _device;
  final DateTime Function() _now;

  /// A newer app's file throws [NewerSchemaFile]: a copy without it would
  /// wrongly read as "no progress".
  Future<ProgressExport> read() async => ProgressExport(
    createdAt: _now(),
    practice: await practice.loadForExport(),
    checks: await checks.loadForExport(),
    testParts: await testParts.loadAll(),
    pianoTuning: (await _device.load()).pianoTuning,
  );
}

/// O2-087: the learner's own copy of their lesson progress as readable,
/// versioned JSON. It only reads the existing stores; it is not a store and
/// writes no file.
///
/// Only the fields named here can get in: no account, e-mail, purchase,
/// token, device id or sound. A field added to a record later stays out until
/// it is added to these lists (and to the test that pins them).
///
/// It chooses nothing: `bests` are the real attempts; `bestAccuracy`,
/// `bestHeard` and `bestBpm` are three separate highs. What a screen shows of
/// them is decided in `ShownBest`.
///
/// Instants are whole milliseconds and shares whole millionths, as the account
/// keeps them, and rows are in the order of their ids: so every phone of the
/// account gives the same rows, also the one that made the run (O2-090). Only
/// [pianoTuning] belongs to the phone and not to the account.
final class ProgressExport {
  const ProgressExport({
    required this.createdAt,
    this.practice = const {},
    this.checks = const {},
    this.testParts = const {},
    this.pianoTuning,
  });

  static const String schema = 'ostinato.progress-export';
  static const int schemaVersion = 1;

  static const List<String> practiceFields = [
    'lessonId',
    'runs',
    'bestAccuracy',
    'bestHeard',
    'bestBpm',
    'bests',
    'lastRunAt',
    'passedAt',
    'passedBpm',
    'passedCriteria',
    'completedAt',
    'completedBpm',
    'completedCriteria',
    'evidence',
  ];
  static const List<String> checkFields = [
    'lessonId',
    'evidence',
    'at',
    'criteria',
  ];
  static const List<String> testPartFields = [
    'lessonId',
    'index',
    'passed',
    'at',
    'criteria',
  ];

  /// Above this many characters the practice rows are written short: a list of
  /// values under [_shortPracticeFields] instead of named fields, so that ten
  /// courses still fit the clipboard. [decode] reads both forms.
  static const int longFormLimit = 400000;

  /// `evidence` is the same in every practice row and is not repeated.
  static final List<String> _shortPracticeFields = [
    for (final f in practiceFields)
      if (f != 'evidence') f,
  ];
  static const List<String> _attemptFields = [
    'criteria',
    'passed',
    'bpm',
    'correct',
    'different',
    'unheard',
    'at',
  ];

  /// A catalog lesson id (`gtr-s1-m02-02`, `ear-s1-test`). Nothing else may
  /// stand in its place: an e-mail address or an account id does not match.
  static final RegExp _lessonId = RegExp(
    r'^[a-z]{3}-s\d(-[a-z0-9]{1,8}){1,3}$',
  );

  final DateTime createdAt;
  final Map<String, V1PracticeRecord> practice;
  final Map<String, V1LessonCheck> checks;
  final Map<String, Map<int, TestSectionResult>> testParts;

  /// O2-164: how far this phone's piano is from standard pitch; left out of the
  /// text when it was not measured.
  final PianoTuning? pianoTuning;

  bool get isEmpty =>
      practice.isEmpty &&
      checks.isEmpty &&
      testParts.isEmpty &&
      pianoTuning == null;

  /// Reads the progress of [accountUserId] (null = this device's local
  /// account); see [ProgressExportStores.read].
  static Future<ProgressExport> collect(
    String? accountUserId, {
    Future<Directory> Function()? directoryProvider,
    DateTime Function()? now,
  }) => ProgressExportStores(
    accountUserId,
    directoryProvider: directoryProvider,
    now: now,
  ).read();

  /// One record per line, so the text stays readable and small enough for the
  /// clipboard.
  String encode() {
    final long = _encode(short: false);
    return long.length <= longFormLimit ? long : _encode(short: true);
  }

  String _encode({required bool short}) {
    final practiceRows = [
      for (final r in _byId(practice))
        (short ? _shortRow : _row)({
          ...r.toJson(),
          'runs': r.runs,
          if (r.bests.isEmpty) 'bests': null,
        }, practiceFields),
    ];
    final checkRows = [
      for (final c in _byId(checks)) _row(c.toJson(), checkFields),
    ];
    final partRows = [
      for (final id in testParts.keys.toList()..sort())
        for (final p in _byId(testParts[id]!))
          _row({'lessonId': id, ...p.toJson()}, testPartFields),
    ];
    return '{\n'
        '"schema": ${jsonEncode(schema)},\n'
        '"schemaVersion": $schemaVersion,\n'
        '"createdAt": ${jsonEncode(createdAt.toUtc().toIso8601String())},\n'
        '${short ? '"practiceColumns": ${jsonEncode(_shortPracticeFields)},\n'
                  '"bestColumns": ${jsonEncode(_attemptFields)},\n' : ''}'
        '"practice": ${_lines(practiceRows)},\n'
        '"checks": ${_lines(checkRows)},\n'
        '"testParts": ${_lines(partRows)}'
        '${pianoTuning == null ? '' : ',\n"pianoTuning": ${jsonEncode(_tuning)}'}\n'
        '}\n';
  }

  /// [record] as values in the order of [_shortPracticeFields]; [fields] is the
  /// same allow list as in the long form.
  static String _shortRow(Map<String, Object?> record, List<String> fields) {
    final named = jsonDecode(_row(record, fields)) as Map<String, dynamic>;
    final values = [
      for (final f in _shortPracticeFields)
        if (f == 'bests' && named[f] != null)
          [
            for (final b in named[f] as List<dynamic>)
              [for (final k in _attemptFields) (b as Map)[k]],
          ]
        else
          named[f],
    ];
    return jsonEncode(values);
  }

  /// A short practice row as the long form has it.
  static Map<String, dynamic> _named(
    List<dynamic> values,
    List<dynamic> columns,
    List<dynamic> attemptColumns,
  ) {
    Map<String, dynamic> zip(List<dynamic> names, List<dynamic> row) {
      if (names.length != row.length) {
        throw const FormatException('A row does not fit its columns');
      }
      return {
        for (final (i, name) in names.indexed)
          if (row[i] != null || name == 'completedAt') name as String: row[i],
      };
    }

    final named = zip(columns, values);
    if (named['bests'] case final List<dynamic> bests) {
      named['bests'] = [
        for (final b in bests) zip(attemptColumns, b as List<dynamic>),
      ];
    }
    return {...named, 'evidence': 'measured_practice'};
  }

  /// Reads an exported text back. Another schema or a damaged text throws
  /// ([FormatException], or [TypeError] for a wrong shape); a newer version
  /// throws [NewerSchemaFile].
  ///
  /// The copy holds only the total of the runs, so it comes back as
  /// `runsBase`. For reading only: merged into the account it came from, that
  /// total would count the same runs twice.
  static ProgressExport decode(String text) {
    final json = jsonDecode(text) as Map<String, dynamic>;
    if (json['schema'] != schema) {
      throw const FormatException('Not a progress export');
    }
    if (isNewerSchema(json['schemaVersion'], schemaVersion)) {
      throw const NewerSchemaFile();
    }
    if (json['schemaVersion'] != schemaVersion) {
      throw const FormatException('Unsupported progress export');
    }
    Iterable<Map<String, dynamic>> rows(String key) =>
        (json[key] as List<dynamic>).cast<Map<String, dynamic>>();
    final practiceRows = [
      for (final row in json['practice'] as List<dynamic>)
        row is List<dynamic>
            ? _named(
                row,
                json['practiceColumns'] as List<dynamic>,
                json['bestColumns'] as List<dynamic>,
              )
            : row as Map<String, dynamic>,
    ];
    final parts = <String, Map<int, TestSectionResult>>{};
    for (final row in rows('testParts')) {
      final part = TestSectionResult.fromJson(row);
      (parts[_checkedId(row['lessonId'])] ??= {})[part.index] = part;
    }
    return ProgressExport(
      createdAt: DateTime.parse(json['createdAt'] as String),
      practice: {
        for (final row in practiceRows)
          _checkedId(row['lessonId']): V1PracticeRecord.fromFormat1(row),
      },
      checks: {
        for (final row in rows('checks'))
          _checkedId(row['lessonId']): V1LessonCheck.fromJson(row),
      },
      testParts: parts,
      pianoTuning: PianoTuning.tryParse(json['pianoTuning']),
    );
  }

  Map<String, Object?> get _tuning => {
    for (final MapEntry(:key, :value) in pianoTuning!.toJson().entries)
      key: _exact(key, value),
  };

  static String _checkedId(Object? id) => id is String && _lessonId.hasMatch(id)
      ? id
      : throw const FormatException('Not a lesson id');

  /// Keeps only [fields]; empty values are left out. `completedAt` stays even
  /// when empty: a record without that key is read as an old one, where a
  /// pass was also a completion.
  static String _row(Map<String, Object?> record, List<String> fields) {
    _checkedId(record['lessonId']);
    return jsonEncode({
      for (final f in fields)
        if (record[f] != null || f == 'completedAt') f: _exact(f, record[f]),
    });
  }

  static List<T> _byId<K extends Comparable<Object>, T>(Map<K, T> rows) => [
    for (final id in rows.keys.toList()..sort()) rows[id] as T,
  ];

  /// [value] with the precision that the account keeps.
  static Object? _exact(String field, Object? value) => switch (value) {
    double() => (value * 1000000).round() / 1000000,
    String() when field == 'at' || field.endsWith('At') =>
      DateTime.fromMillisecondsSinceEpoch(
        DateTime.parse(value).millisecondsSinceEpoch,
        isUtc: true,
      ).toIso8601String(),
    List() => [for (final v in value) _exact(field, v)],
    Map<String, Object?>() => {
      for (final MapEntry(:key, value: v) in value.entries) key: _exact(key, v),
    },
    _ => value,
  };

  static String _lines(List<String> rows) =>
      rows.isEmpty ? '[]' : '[\n${rows.join(',\n')}\n]';
}
