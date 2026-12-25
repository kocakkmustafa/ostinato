// O2-087 (roadmap 5.2): an empty file, an unreadable file, a file of a NEWER
// app and an older file are four different states in every local progress file.
// Empty = fresh start. Damaged = bytes kept aside, fresh start. Newer = never
// written. Older = read in full and kept by the next write.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/course/ear_weak_points_store.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';
import 'package:ostinato/app/screens/settings_copy.dart';
import 'package:ostinato/app/test_flow/test_flow_copy.dart';
import 'package:ostinato/app/test_flow/test_flow_screen.dart';
import 'package:ostinato/app/test_flow/test_flow_store.dart';

import 'support/practice_host.dart';
import 'support/pump_until.dart';

final _day = DateTime.utc(2026, 12, 22, 9);
const _lesson = 'ear-s1-test';
const _progressFile = 'v1_practice_progress.v1.json';

void main() {
  late Directory dir;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('o2087');
    V1ProgressQuarantineNotice.resetForTest();
    V1ProgressNewerSchemaNotice.resetForTest();
  });
  tearDown(() => dir.deleteSync(recursive: true));

  Future<Directory> root() async => dir;
  File file(String name) => File('${dir.path}/$name');
  List<String> names() =>
      dir.listSync().map((e) => e.uri.pathSegments.last).toList()..sort();

  V1PracticeProgressStore progress() =>
      V1PracticeProgressStore(directoryProvider: root, now: () => _day);
  V1LessonCheckStore checks() =>
      V1LessonCheckStore(directoryProvider: root, now: () => _day);
  TestFlowStore flow() =>
      TestFlowStore(directoryProvider: root, now: () => _day);
  EarWeakPointsStore ear() =>
      EarWeakPointsStore(directoryProvider: root, now: () => _day);
  Future<bool> recordEar() => ear().record(
    course: 'ear',
    lessonId: 'ear-s1-m01-01',
    firstTries: 10,
    matched: 4,
    passed: false,
  );

  group('empty file: a fresh start, not damage', () {
    for (final text in ['', '\n']) {
      test('progress, checks, test parts (${jsonEncode(text)})', () async {
        for (final name in [
          _progressFile,
          V1LessonCheckStore.fileName,
          TestFlowStore.fileName,
        ]) {
          file(name).writeAsStringSync(text);
        }
        expect(await progress().load(), isEmpty);
        expect(await checks().load(), isEmpty);
        final parts = flow();
        expect(await parts.load(_lesson), isEmpty);
        expect(names().where((n) => n.contains('.corrupt-')), isEmpty);
        expect(V1ProgressQuarantineNotice.takePending(), isFalse);
        expect(parts.takeSetAside(), isFalse);
        await flow().record(_lesson, 0, passed: true);
        expect((await flow().load(_lesson))[0]!.passed, isTrue);
      });
    }
  });

  test('course files that are not UTF-8: kept aside, course opens', () async {
    const bytes = [0xff, 0xfe, 0x00];
    const files = [_progressFile, V1LessonCheckStore.fileName];
    for (final name in files) {
      file(name).writeAsBytesSync(bytes);
    }
    expect(await progress().load(), isEmpty);
    expect(await checks().load(), isEmpty);
    for (final name in files) {
      expect(
        file(
          'device_only/damaged/local/$name.corrupt-2026-12-22',
        ).readAsBytesSync(),
        bytes,
      );
    }
    expect(V1ProgressQuarantineNotice.takePending(), isTrue);
  });

  group('test parts', () {
    final damaged = <String, List<int>>{
      'malformed': utf8.encode('{'),
      'not UTF-8': [0xff, 0xfe, 0x00],
      'wrong shape': utf8.encode('{"schemaVersion":1,"lessons":[]}'),
      'no version': utf8.encode('{"lessons":{}}'),
    };
    for (final MapEntry(key: name, value: bytes) in damaged.entries) {
      test('damaged ($name): bytes kept aside, starts, saves again', () async {
        file(TestFlowStore.fileName).writeAsBytesSync(bytes);
        final parts = flow();
        expect(await parts.load(_lesson), isEmpty);
        expect(
          file(
            'device_only/damaged/local/${TestFlowStore.fileName}.corrupt-2026-12-22',
          ).readAsBytesSync(),
          bytes,
        );
        expect(parts.takeSetAside(), isTrue);
        expect(parts.takeSetAside(), isFalse, reason: 'one-shot');
        expect(
          V1ProgressQuarantineNotice.takePending(),
          isFalse,
          reason: 'the course itself does not start again',
        );
        await flow().record(_lesson, 1, passed: true);
        expect((await flow().load(_lesson)).keys, [1]);
      });
    }

    test('newer version: load and record refuse, bytes stay', () async {
      final f = file(TestFlowStore.fileName)
        ..writeAsStringSync('{"schemaVersion":3,"lessons":"new shape"}');
      final before = f.readAsBytesSync();
      final newer = throwsA(isA<NewerSchemaFile>());
      final parts = flow();
      await expectLater(parts.load(_lesson), newer);
      expect(parts.fileIsNewer, isTrue);
      await expectLater(flow().record(_lesson, 0, passed: true), newer);
      expect(f.readAsBytesSync(), before);
      expect(names(), [TestFlowStore.fileName]);
      expect(parts.takeSetAside(), isFalse);
    });
  });

  group('ear drill results', () {
    test('newer version: a new result never overwrites the file', () async {
      final f = file(EarWeakPointsStore.fileName)
        ..writeAsStringSync('{"schemaVersion":2,"records":[]}');
      final before = f.readAsBytesSync();
      final list = ear();
      expect(await list.load(), isEmpty);
      expect((list.fileIsNewer, list.fileIsDamaged), (true, false));
      expect(await recordEar(), isFalse);
      expect(f.readAsBytesSync(), before);
      expect(names(), [EarWeakPointsStore.fileName]);
      expect(V1ProgressNewerSchemaNotice.takePending(), isFalse);
    });

    test('damaged: the bytes are kept aside before the new write', () async {
      file(EarWeakPointsStore.fileName).writeAsStringSync('{ half');
      final list = ear();
      expect(await list.load(), isEmpty);
      expect((list.fileIsNewer, list.fileIsDamaged), (false, true));
      expect(names(), [EarWeakPointsStore.fileName], reason: 'a read moves no');
      expect(list.takeSetAside(), isFalse);
      expect(await recordEar(), isTrue);
      expect(
        file(
          'device_only/damaged/local/${EarWeakPointsStore.fileName}.corrupt-2026-12-22',
        ).readAsStringSync(),
        '{ half',
      );
      expect((await list.load()).keys, ['ear-s1-m01-01']);
      expect(list.fileIsDamaged, isFalse);
      expect(list.takeSetAside(), isTrue);
      expect(ear().takeSetAside(), isFalse);
      expect(V1ProgressQuarantineNotice.takePending(), isFalse);
    });

    test('cannot be read at all: neither newer nor damaged', () async {
      Directory('${dir.path}/${EarWeakPointsStore.fileName}').createSync();
      final f = file(EarWeakPointsStore.fileName);
      final list = ear();
      await IOOverrides.runZoned(
        () => list.load(),
        createFile: (_) => _Unreadable(f),
      );
      expect((list.fileIsNewer, list.fileIsDamaged), (false, false));
    });

    test('empty: written without a set-aside copy', () async {
      file(EarWeakPointsStore.fileName).writeAsStringSync('');
      final list = ear();
      expect(await list.load(), isEmpty);
      expect((list.fileIsNewer, list.fileIsDamaged), (false, false));
      expect(await recordEar(), isTrue);
      expect(names(), [EarWeakPointsStore.fileName]);
    });
  });

  test('older file (no completion keys): migrated, nothing lost', () async {
    final old = {
      'lessonId': 'a',
      'runs': 7,
      'bestAccuracy': .9,
      'bestHeard': .8,
      'bestBpm': 72,
      'lastRunAt': '2026-10-30T10:00:00.000Z',
      'passedAt': '2026-10-29T10:00:00.000Z',
      'passedBpm': 70,
      'evidence': 'measured_practice',
    };
    file(_progressFile).writeAsStringSync(
      jsonEncode({
        'schemaVersion': 1,
        'records': [old],
      }),
    );
    // Any later write rewrites the whole file in today's shape.
    await progress().recordRun('b', _summary(), at: _day);
    final saved = jsonDecode(file(_progressFile).readAsStringSync()) as Map;
    final a = (saved['records'] as List).first as Map;
    expect(saved['schemaVersion'], 2);
    expect(a, {
      ...old..remove('runs'),
      'runsBase': 7,
      'runsByDevice': <String, Object?>{},
      'bests': <Object?>[],
      'passedCriteria': null,
      'completedAt': old['passedAt'],
      'completedBpm': 70,
      'completedCriteria': null,
    });
    expect((await progress().load()).keys, ['a', 'b']);
    expect(V1ProgressQuarantineNotice.takePending(), isFalse);
  });

  group('test screen', () {
    final lesson = V1Lesson.fromJson(
      jsonDecode(File('content/v1/ear/$_lesson.json').readAsStringSync())
          as Map<String, dynamic>,
    );
    Future<void> open(WidgetTester t, Object? failure) async {
      t.view.physicalSize = const Size(900, 3000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        practiceHost(
          TestFlowScreen(
            lesson: lesson,
            store: failure == null ? flow() : _Flow(failure),
            checks: checks(),
          ),
        ),
      );
      // The real store reads on the real clock: the test waits by itself.
      if (failure != null) await t.pumpAndSettle();
    }

    testWidgets('newer file: says so and to update, no retry', (t) async {
      await open(t, const NewerSchemaFile());
      expect(find.text(SettingsCopy.progressNewerVersion.$1), findsOneWidget);
      expect(find.text(SettingsCopy.progressUpdateToSee.$1), findsOneWidget);
      expect(find.byKey(const Key('test-flow-load-retry')), findsNothing);
      expect(find.byKey(const Key('test-flow-continue')), findsNothing);
    });

    testWidgets('damaged file: opens and says the parts start again', (
      t,
    ) async {
      file(TestFlowStore.fileName).writeAsStringSync('{');
      await open(t, null);
      final told = find.text(TestFlowCopy.partsQuarantined.$1);
      await pumpUntilTrue(t, () => told.evaluate().isNotEmpty, 'the notice');
      expect(find.text(TestFlowCopy.partsQuarantined.$1), findsOneWidget);
      expect(find.byKey(const Key('test-flow-continue')), findsOneWidget);
    });
  });
}

PracticeRunSummary _summary() => PracticeRunSummary.of(
  score: PracticeScore.parse('E2 F2 G2 F2 | E2 F2 G2 F2'),
  outcomes: const [],
  bpm: 60,
  openBpm: 50,
  targetBpm: 60,
  completed: false,
  loopUsed: false,
  waitUsed: false,
  criteria: const PassCriteria(minAccuracy: .8),
);

final class _Unreadable extends Fake implements File {
  _Unreadable(this.file);
  final File file;
  @override
  String get path => file.path;
  @override
  Future<bool> exists() async => true;
  @override
  Future<Uint8List> readAsBytes() =>
      Future.error(FileSystemException('read failed', path));
}

final class _Flow implements TestFlowProgress {
  _Flow(this.failure);
  final Object? failure;
  @override
  Future<Map<int, TestSectionResult>> load(String lessonId) async =>
      failure == null ? {} : throw failure!;
  @override
  Future<TestSectionResult> record(
    String lessonId,
    int index, {
    required bool passed,
    DateTime? at,
  }) => throw StateError('not reached');
}
