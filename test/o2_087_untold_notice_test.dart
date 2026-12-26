// O2-087 (P2-11): "your file was damaged" is told once, also when the app was
// closed before any screen could tell it.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/account_data_directory.dart';
import 'package:ostinato/app/course/ear_weak_points_store.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/retention/weekly_goal_store.dart';
import 'package:ostinato/app/test_flow/test_flow_store.dart';

const _alice = '11111111-1111-4111-8111-111111111111';
const _bob = '22222222-2222-4222-8222-222222222222';

typedef _Opened = ({
  V1ProgressFileState store,
  Future<Object?> Function() read,
  Future<Object?> Function() setAside,
});

void main() {
  late Directory root;
  setUp(() {
    root = Directory.systemTemp.createTempSync('untold');
    V1ProgressQuarantineNotice.resetForTest();
  });
  tearDown(() => root.deleteSync(recursive: true));

  Future<Directory> at() async => root;
  List<String> marks() => [
    for (final e in root.listSync(recursive: true))
      if (e.path.endsWith('.untold')) e.path.substring(root.path.length + 1),
  ];
  final stores = <String, _Opened Function(String?)>{
    'v1_practice_progress.v1.json': (id) {
      final s = V1PracticeProgressStore(
        directoryProvider: at,
        accountUserId: id,
      );
      return (store: s, read: s.load, setAside: s.load);
    },
    V1LessonCheckStore.fileName: (id) {
      final s = V1LessonCheckStore(directoryProvider: at, accountUserId: id);
      return (store: s, read: s.load, setAside: s.load);
    },
    TestFlowStore.fileName: (id) {
      final s = TestFlowStore(directoryProvider: at, accountUserId: id);
      return (
        store: s,
        read: () => s.load('ear-s1-test'),
        setAside: () => s.load('ear-s1-test'),
      );
    },
    WeeklyGoalStore.fileName: (id) {
      final s = WeeklyGoalStore(directoryProvider: at, accountUserId: id);
      return (store: s, read: s.load, setAside: s.load);
    },
    // Its reads move nothing; the next result does.
    EarWeakPointsStore.fileName: (id) {
      final s = EarWeakPointsStore(directoryProvider: at, accountUserId: id);
      return (
        store: s,
        read: s.load,
        setAside: () => s.record(
          course: 'ear',
          lessonId: 'ear-s1-m04-01',
          firstTries: 1,
          matched: 1,
          passed: true,
        ),
      );
    },
  };

  for (final MapEntry(key: name, value: open) in stores.entries) {
    File damaged(String? id) =>
        File('${accountDataDirectory(root, id).path}/$name')
          ..createSync(recursive: true)
          ..writeAsStringSync('{ broken');

    for (final id in [null, _alice]) {
      test('$name (${id == null ? 'guest' : 'account'}): the app ends before '
          'the notice; the next run tells it, once', () async {
        damaged(id);
        await open(id).setAside();
        expect(marks(), [
          'device_only/damaged/${id ?? 'local'}/$name.untold',
        ], reason: 'outside every device backup');
        // The end of the app: what was in memory is gone.
        V1ProgressQuarantineNotice.resetForTest();
        for (final other in [_bob, id == null ? _alice : null]) {
          final next = open(other);
          await next.read();
          expect(next.store.takeSetAside(), isFalse, reason: 'not theirs');
        }
        final next = open(id);
        expect(next.store.takeSetAside(), isFalse, reason: 'not read yet');
        await next.read();
        expect(next.store.takeSetAside(), isTrue);
        expect(next.store.takeSetAside(), isFalse);
        V1ProgressQuarantineNotice.resetForTest();
        final later = open(id);
        await later.read();
        expect(later.store.takeSetAside(), isFalse, reason: 'told once');
        expect(marks(), isEmpty);
      });
    }

    test('$name: told in the same run, it does not come again', () async {
      damaged(_alice);
      final now = open(_alice);
      await now.setAside();
      expect(now.store.takeSetAside(), isTrue);
      V1ProgressQuarantineNotice.resetForTest();
      final next = open(_alice);
      await next.read();
      expect(next.store.takeSetAside(), isFalse);
    });
  }

  test('the learner emptied the file: nothing to tell any more', () async {
    for (final sameRun in [true, false]) {
      File(
        '${root.path}/${EarWeakPointsStore.fileName}',
      ).writeAsStringSync('{ broken');
      final now = stores[EarWeakPointsStore.fileName]!(null);
      await now.setAside();
      await (now.store as EarWeakPointsStore).reset();
      if (!sameRun) V1ProgressQuarantineNotice.resetForTest();
      await now.read();
      expect(now.store.takeSetAside(), isFalse, reason: 'same run: $sameRun');
    }
  });

  test('no room for the mark: the course opens and tells it now', () async {
    final file = File('${root.path}/${V1LessonCheckStore.fileName}')
      ..writeAsStringSync('{ broken');
    Directory(untoldMark(file.path).path).createSync(recursive: true);
    final store = V1LessonCheckStore(directoryProvider: at);
    expect(await store.load(), hasLength(0));
    expect(store.takeSetAside(), isTrue);
    expect(store.takeSetAside(), isFalse);
  });
}
