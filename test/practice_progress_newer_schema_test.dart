// OST-227 — a progress file written by a NEWER app (an int schemaVersion above
// the known one, 2 since O2-085-T1, e.g. after the user went back to an older build) is not damage: it is
// left byte for byte untouched. It is not quarantined and not deleted, load()
// is empty, writes stay in memory, and a one-shot flag (not the "damaged"
// notice) says it happened. Every other unsupported schemaVersion is still
// quarantined (test/practice_progress_corrupt_test.dart).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';

final _score = PracticeScore.parse('E2 F2 G2 F2 | E2 F2 G2 F2');
final _day = DateTime.utc(2026, 12, 4, 9);

class _Spec {
  const _Spec(this.name, this.file, this.load, this.write, this.good);
  final String name;
  final String file;
  final Future<Map<String, Object?>> Function(Directory) load;

  /// One write attempt; returns the lesson id of the in-memory result.
  final Future<String> Function(Directory) write;

  /// One valid record body (without the envelope).
  final Map<String, Object?> good;
}

final _specs = <_Spec>[
  _Spec(
    'practice progress',
    'v1_practice_progress.v1.json',
    (root) => V1PracticeProgressStore(
      directoryProvider: () async => root,
      now: () => _day,
    ).load(),
    (root) => V1PracticeProgressStore(
      directoryProvider: () async => root,
      now: () => _day,
    ).recordRun('lesson-new', _summary(), at: _day).then((r) => r.lessonId),
    const {'lessonId': 'a', 'runs': 1, 'evidence': 'measured_practice'},
  ),
  _Spec(
    'lesson checks',
    'v1_lesson_checks.v1.json',
    (root) => V1LessonCheckStore(
      directoryProvider: () async => root,
      now: () => _day,
    ).load(),
    (root) =>
        V1LessonCheckStore(directoryProvider: () async => root, now: () => _day)
            .record('lesson-new', V1CheckEvidence.selfReport, at: _day)
            .then((r) => r.lessonId),
    const {
      'lessonId': 'a',
      'evidence': 'self_report',
      'at': '2026-12-01T00:00:00.000Z',
    },
  ),
];

String _envelope(List<Object?> records, {Object? schema = 3}) =>
    jsonEncode({'schemaVersion': schema, 'records': records});

void main() {
  for (final spec in _specs) {
    group('${spec.name}: file from a newer app', () {
      late Directory dir;
      late File file;
      setUp(() async {
        dir = await Directory.systemTemp.createTemp('ost227');
        file = File('${dir.path}/${spec.file}');
        V1ProgressQuarantineNotice.resetForTest();
        V1ProgressNewerSchemaNotice.resetForTest();
      });
      tearDown(() async => dir.delete(recursive: true));

      List<String> names() =>
          dir.listSync().map((e) => e.path.split('/').last).toList()..sort();

      void expectUntouched(List<int> before) {
        expect(
          file.readAsBytesSync(),
          before,
          reason: 'file is byte for byte the same',
        );
        expect(names(), [spec.file], reason: 'no .corrupt-*, no .tmp, no move');
      }

      for (final schema in <int>[3, 4, 100]) {
        test('schemaVersion $schema: load is empty, file untouched', () async {
          file.writeAsStringSync(_envelope([spec.good], schema: schema));
          final before = file.readAsBytesSync();
          expect(await spec.load(dir), isEmpty);
          expectUntouched(before);
          expect(
            V1ProgressQuarantineNotice.takePending(),
            isFalse,
            reason: 'not damage: the "damaged" flag stays off',
          );
          expect(V1ProgressNewerSchemaNotice.takePending(), isTrue);
          expect(
            V1ProgressNewerSchemaNotice.takePending(),
            isFalse,
            reason: 'one-shot',
          );
        });
      }

      test(
        'a write attempt stays in memory: the file is not changed',
        () async {
          file.writeAsStringSync(_envelope([spec.good]));
          final before = file.readAsBytesSync();
          expect(
            await spec.write(dir),
            'lesson-new',
            reason: 'the in-memory result is returned',
          );
          expectUntouched(before);
          expect(V1ProgressQuarantineNotice.takePending(), isFalse);
          expect(V1ProgressNewerSchemaNotice.takePending(), isTrue);
        },
      );

      test('load + repeated writes + load: bytes never change', () async {
        file.writeAsStringSync(_envelope([spec.good]));
        final before = file.readAsBytesSync();
        expect(await spec.load(dir), isEmpty);
        await spec.write(dir);
        await spec.write(dir);
        expect(await spec.load(dir), isEmpty);
        expectUntouched(before);
      });

      test('the newer body is never validated or rewritten', () async {
        file.writeAsStringSync(
          jsonEncode({
            'schemaVersion': 3,
            'records': {'shape': 'changed in a newer app'},
            'extra': [1, 2, 3],
          }),
        );
        final before = file.readAsBytesSync();
        expect(await spec.load(dir), isEmpty);
        await spec.write(dir);
        expectUntouched(before);
        expect(V1ProgressQuarantineNotice.takePending(), isFalse);
      });

      test('a normal schema 1 file does not raise the newer flag', () async {
        file.writeAsStringSync(_envelope([spec.good], schema: 1));
        expect(await spec.load(dir), isNotEmpty);
        expect(V1ProgressNewerSchemaNotice.takePending(), isFalse);
        expect(V1ProgressQuarantineNotice.takePending(), isFalse);
      });

      test('a missing file does not raise the newer flag', () async {
        expect(await spec.load(dir), isEmpty);
        expect(V1ProgressNewerSchemaNotice.takePending(), isFalse);
      });

      test('a normal schema 1 file is still written by a write', () async {
        file.writeAsStringSync(_envelope([spec.good], schema: 1));
        await spec.write(dir);
        final decoded =
            jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
        expect(decoded['schemaVersion'], 2);
        expect((decoded['records'] as List).length, 2);
      });

      test('reset still deletes the file (the user chose to)', () async {
        file.writeAsStringSync(_envelope([spec.good]));
        if (spec.name == 'practice progress') {
          await V1PracticeProgressStore(
            directoryProvider: () async => dir,
          ).reset();
        } else {
          await V1LessonCheckStore(directoryProvider: () async => dir).reset();
        }
        expect(file.existsSync(), isFalse);
      });
    });
  }
}

PracticeRunSummary _summary() => PracticeRunSummary.of(
  score: _score,
  outcomes: const [],
  bpm: 60,
  openBpm: 50,
  targetBpm: 60,
  completed: false,
  loopUsed: false,
  waitUsed: false,
  criteria: const PassCriteria(minAccuracy: .8),
);
