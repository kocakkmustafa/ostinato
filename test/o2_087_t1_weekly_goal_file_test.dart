// O2-087-T1: a damaged weekly goal file is set aside like the course files
// (bytes kept as `.corrupt-<date>`), never overwritten. A newer app's file and
// a file that cannot be read are refused as before, byte for byte untouched.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/retention/weekly_goal.dart';
import 'package:ostinato/app/retention/weekly_goal_card.dart';
import 'package:ostinato/app/retention/weekly_goal_store.dart';

import 'support/practice_host.dart';
import 'support/pump_until.dart';

const _name = WeeklyGoalStore.fileName;
const _aside = 'device_only/damaged/local/$_name.corrupt-2026-11-02';

/// Until a screen has told it (P2-11).
const _untold = 'device_only/damaged/local/$_name.untold';

void main() {
  late Directory dir;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('o2087t1_weekly');
    V1ProgressQuarantineNotice.resetForTest();
    V1ProgressNewerSchemaNotice.resetForTest();
  });
  tearDown(() => dir.deleteSync(recursive: true));

  File file(String name) => File('${dir.path}/$name');
  List<String> names() => [
    for (final e in dir.listSync(recursive: true))
      if (e is File) e.path.substring(dir.path.length + 1),
  ]..sort();
  WeeklyGoalStore store() => WeeklyGoalStore(
    directoryProvider: () async => dir,
    // 22:30 UTC, already 3 November on the learner's own clock: the copy's
    // date is the UTC day, as for the course files.
    clock: () => LocalInstant(
      DateTime.utc(2026, 11, 2, 22, 30),
      const Duration(hours: 3),
    ),
  );

  final damaged = <String, List<int>>{
    'malformed': utf8.encode('{ half'),
    'not UTF-8': [0xff, 0xfe, 0x00],
    'wrong shape': utf8.encode('{"schemaVersion":1,"entries":{}}'),
    'not an object': utf8.encode('[]'),
    'no version': utf8.encode('{"entries":[],"goalChanges":[]}'),
    'unknown entry kind': utf8.encode(
      '{"schemaVersion":1,"goalChanges":[],'
      '"entries":[{"day":"2026-11-02","kind":"x","course":"ear"}]}',
    ),
  };

  group('damaged', () {
    for (final MapEntry(key: name, value: bytes) in damaged.entries) {
      test('$name: a read keeps the bytes aside and starts again', () async {
        file(_name).writeAsBytesSync(bytes);
        final status = await store().load();
        expect(
          (status.goal, status.credit, status.streakActive),
          (3, 0, false),
        );
        expect(names(), [_aside, _untold]);
        expect(file(_aside).readAsBytesSync(), bytes);
      });

      test('$name: a write keeps the bytes aside, then saves', () async {
        file(_name).writeAsBytesSync(bytes);
        await store().recordOffAppPractice();
        expect(names(), [_aside, _untold, _name]);
        expect(file(_aside).readAsBytesSync(), bytes);
        expect((await store().load()).credit, 1);
      });
    }

    test('a second damaged file the same day gets its own copy', () async {
      file(_name).writeAsStringSync('one');
      await store().load();
      file(_name).writeAsStringSync('two');
      await store().load();
      expect(names(), [_aside, '$_aside-2', _untold]);
      expect(file(_aside).readAsStringSync(), 'one');
      expect(file('$_aside-2').readAsStringSync(), 'two');
    });

    test('raises no course notice: the lessons did not start again', () async {
      file(_name).writeAsStringSync('{');
      await store().load();
      expect(V1ProgressQuarantineNotice.takePending(), isFalse);
      expect(V1ProgressNewerSchemaNotice.takePending(), isFalse);
    });

    testWidgets('the card is usable again', (t) async {
      file(_name).writeAsStringSync('{');
      await t.pumpWidget(
        practiceHost(
          Scaffold(
            body: SingleChildScrollView(
              child: WeeklyGoalCard(storeFactory: (_) => store()),
            ),
          ),
        ),
      );
      final card = find.byKey(const Key('weekly-goal-card'));
      await pumpUntilTrue(t, () => card.evaluate().isNotEmpty, 'the card');
      expect(find.text('0 of 3 sessions'), findsOneWidget);
    });
  });

  test('newer version: read and write refuse, bytes stay', () async {
    final f = file(_name)
      ..writeAsStringSync('{"schemaVersion":2,"weeks":"new shape"}');
    final before = f.readAsBytesSync();
    await expectLater(store().load(), throwsFormatException);
    await expectLater(store().recordOffAppPractice(), throwsFormatException);
    await expectLater(store().setGoal(5), throwsFormatException);
    expect(f.readAsBytesSync(), before);
    expect(names(), [_name]);
  });

  test('cannot be read at all: an error, nothing moved', () async {
    final f = file(_name)..writeAsStringSync('{');
    await Process.run('chmod', ['000', f.path]);
    addTearDown(() => Process.run('chmod', ['600', f.path]));
    await expectLater(store().load(), throwsA(isA<FileSystemException>()));
    await expectLater(
      store().recordOffAppPractice(),
      throwsA(isA<FileSystemException>()),
    );
    await Process.run('chmod', ['600', f.path]);
    expect(names(), [_name]);
    expect(f.readAsStringSync(), '{');
  }, skip: Platform.environment['USER'] == 'root' ? 'root reads 000' : false);

  test('missing and empty: a fresh start, no copy', () async {
    expect((await store().load()).goal, 3);
    expect(names(), isEmpty);
    file(_name).writeAsStringSync('\n');
    expect((await store().load()).goal, 3);
    expect(names(), [_name]);
  });

  test('good file: read in full, kept by the next write', () async {
    await store().setGoal(5);
    await store().recordLessonPractice(PracticeCourse.ear);
    final status = await store().recordOffAppPractice();
    expect((status.goal, status.credit), (5, 1));
    expect((await store().loadData()).entries, hasLength(2));
    expect(names(), [_name]);
  });
}
