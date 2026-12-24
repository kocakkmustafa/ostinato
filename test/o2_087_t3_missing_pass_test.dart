// O2-087-T3: every required part of a level test is stored as passed, but the
// passed test itself was never written (full disk, then the learner left). The
// next opening writes it, and only then: never from a missing or foreign part,
// a newer app's or a damaged file, or after a progress reset.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/course/ear_weak_points_store.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/screens/settings_copy.dart';
import 'package:ostinato/app/screens/settings_screen.dart';
import 'package:ostinato/app/test_flow/test_flow_copy.dart';
import 'package:ostinato/app/test_flow/test_flow_screen.dart';
import 'package:ostinato/app/test_flow/test_flow_store.dart';

import 'support/practice_host.dart';
import 'support/pump_until.dart';

const _told = 'This result could not be saved on the device.';
const _u1 = '11111111-1111-4111-8111-111111111111';
const _u2 = '22222222-2222-4222-8222-222222222222';
const _otherTest = 'ear-s2-test';
const _otherLesson = 'ear-s1-m01-01';
const _retry = Key('test-flow-save-retry');
final _day = DateTime.utc(2026, 12, 22, 9);

/// Checks that do not say whose they are.
final class _FakeChecks implements V1LessonChecks {
  final recorded = <String>[];
  @override
  Future<Map<String, V1LessonCheck>> load() async => {};
  @override
  Future<V1LessonCheck> record(
    String lessonId,
    V1CheckEvidence evidence, {
    DateTime? at,
  }) async {
    recorded.add(lessonId);
    return V1LessonCheck(lessonId: lessonId, evidence: evidence, at: _day);
  }
}

void main() {
  final lesson = V1Lesson.fromJson(
    jsonDecode(File('content/v1/ear/ear-s1-test.json').readAsStringSync())
        as Map<String, dynamic>,
  );
  final required = [
    for (var i = 0; i < lesson.practice.sections.length; i++)
      if (lesson.practice.sections[i].required) i,
  ];
  DateTime passedAt(int i) => DateTime.utc(2026, 12, 20, 8, i);

  late Directory dir;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('o2087t3');
    V1ProgressQuarantineNotice.resetForTest();
    V1ProgressNewerSchemaNotice.resetForTest();
  });
  tearDown(() => dir.deleteSync(recursive: true));

  Future<Directory> root() async => dir;
  File inFolder(String? id, String name) =>
      File('${dir.path}/${id == null ? '' : 'accounts/$id/'}$name');
  File partsFile([String? id]) => inFolder(id, TestFlowStore.fileName);
  File checksFile([String? id]) => inFolder(id, V1LessonCheckStore.fileName);

  Map<String, Object?> part(int i, {bool passed = true}) =>
      TestSectionResult(index: i, passed: passed, at: passedAt(i)).toJson();

  /// The file as the app writes it, without going through a store.
  void writeParts(
    List<Map<String, Object?>> rows, {
    String? account,
    String? test,
    int schema = 1,
  }) {
    final text = jsonEncode({
      'schemaVersion': schema,
      'lessons': {test ?? lesson.id: rows},
    });
    partsFile(account)
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(text);
  }

  void allPassed({String? account, String? test, int schema = 1}) => writeParts(
    [for (final i in required) part(i)],
    account: account,
    test: test,
    schema: schema,
  );

  String checksText(String id, V1CheckEvidence evidence, {int schema = 1}) =>
      jsonEncode({
        'schemaVersion': schema,
        'records': [
          V1LessonCheck(lessonId: id, evidence: evidence, at: _day).toJson(),
        ],
      });

  /// Opens the test as a new screen and waits for [until]. The parts are shown
  /// only after the repair has ended, so what is on disk then is final.
  Future<void> open(
    WidgetTester t,
    Finder until, {
    String? account,
    String? checksAccount,
    V1LessonChecks? checks,
  }) async {
    t.view.physicalSize = const Size(900, 3000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(
      practiceHost(
        TestFlowScreen(
          lesson: lesson,
          store: TestFlowStore(
            directoryProvider: root,
            accountUserId: account,
            now: () => _day,
          ),
          checks:
              checks ??
              V1LessonCheckStore(
                directoryProvider: root,
                accountUserId: checksAccount ?? account,
                now: () => _day,
              ),
        ),
      ),
    );
    await pumpUntilTrue(t, () => until.evaluate().isNotEmpty, 'the view');
  }

  final partsView = find.byKey(const Key('test-flow-result'));
  final toDoView = find.byKey(const Key('test-flow-continue'));
  final told = find.text(_told);

  /// Straight from the disk: a store would join the screen's queue.
  Map<String, V1LessonCheck> stored([String? id]) {
    final file = checksFile(id);
    if (!file.existsSync()) return {};
    final decoded = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    return {
      for (final r in decoded['records'] as List<dynamic>)
        (r as Map<String, dynamic>)['lessonId'] as String:
            V1LessonCheck.fromJson(r),
    };
  }

  Future<void> reset(WidgetTester t, Future<Directory> Function() folder) =>
      pumpUntilEvent(
        t,
        ProgressResetSettingCard.resetDevice(null, directoryProvider: folder),
        'the reset',
      );

  test('the test has several required parts', () {
    expect(required.length, greaterThan(1));
  });

  testWidgets('all parts passed, no passed test: opening writes the normal '
      'record and nothing else', (t) async {
    allPassed(account: _u1);
    checksFile(
      _u1,
    ).writeAsStringSync(checksText(_otherLesson, V1CheckEvidence.selfReport));
    final partsBefore = partsFile(_u1).readAsStringSync();
    await open(t, partsView, account: _u1);

    final checks = stored(_u1);
    expect(checks.keys, unorderedEquals([_otherLesson, lesson.id]));
    expect(checks[lesson.id]!.evidence, V1CheckEvidence.testPass);
    expect(checks[lesson.id]!.at, passedAt(required.last));
    expect(checks[_otherLesson]!.evidence, V1CheckEvidence.selfReport);
    expect(partsFile(_u1).readAsStringSync(), partsBefore);
    expect(
      partsFile(_u1).parent.listSync().map((e) => e.uri.pathSegments.last),
      unorderedEquals([TestFlowStore.fileName, V1LessonCheckStore.fileName]),
    );

    // Opened again: the file is not written a second time.
    checksFile(_u1).setLastModifiedSync(DateTime(2020));
    await open(t, partsView, account: _u1);
    expect(checksFile(_u1).lastModifiedSync(), DateTime(2020));
  });

  testWidgets('no checks file at all: written', (t) async {
    allPassed();
    await open(t, partsView);
    expect(stored().keys, [lesson.id]);
  });

  testWidgets('an empty checks file is a fresh start, not damage: written', (
    t,
  ) async {
    allPassed();
    checksFile().writeAsStringSync('');
    await open(t, partsView);
    expect(stored().keys, [lesson.id]);
  });

  for (final weaker in [
    V1CheckEvidence.selfReport,
    V1CheckEvidence.drillPass,
  ]) {
    testWidgets('${weaker.json} of the same test gives way to the pass', (
      t,
    ) async {
      allPassed();
      checksFile().writeAsStringSync(checksText(lesson.id, weaker));
      await open(t, partsView);
      expect(stored()[lesson.id]!.evidence, V1CheckEvidence.testPass);
    });
  }

  testWidgets('the repaired pass clears the gate as a measured one', (t) async {
    final catalog = V1CourseCatalog([lesson], course: 'ear');
    V1GateClear clear() => V1CourseState(
      catalog,
      const {},
      stored(),
    ).gateClear(catalog.lesson(lesson.id)!);
    expect(clear(), V1GateClear.none);
    allPassed();
    await open(t, partsView);
    expect(clear(), V1GateClear.measured);
  });

  group('condition 1: nothing is written', () {
    for (final i in required) {
      testWidgets('required part $i is missing', (t) async {
        writeParts([
          for (final j in required)
            if (j != i) part(j),
        ]);
        await open(t, toDoView);
        expect(checksFile().existsSync(), isFalse);
      });

      testWidgets('required part $i is not passed', (t) async {
        writeParts([for (final j in required) part(j, passed: j != i)]);
        await open(t, toDoView);
        expect(checksFile().existsSync(), isFalse);
      });
    }

    test('a test without a required part cannot be loaded', () {
      final json =
          jsonDecode(File('content/v1/ear/ear-s1-test.json').readAsStringSync())
              as Map<String, dynamic>;
      final practice = json['practice'] as Map<String, dynamic>;
      for (final s in practice['sections'] as List<dynamic>) {
        (s as Map<String, dynamic>)['required'] = false;
      }
      expect(() => V1Lesson.fromJson(json), throwsFormatException);
    });

    testWidgets('the parts belong to another test', (t) async {
      allPassed(test: _otherTest);
      await open(t, toDoView);
      expect(checksFile().existsSync(), isFalse);
    });

    testWidgets('the parts belong to another account', (t) async {
      allPassed(account: _u2);
      await open(t, toDoView, account: _u1);
      expect(checksFile(_u1).existsSync(), isFalse);
      expect(checksFile(_u2).existsSync(), isFalse);
    });

    testWidgets('parts of one account, checks of another', (t) async {
      allPassed(account: _u1);
      allPassed(account: _u2);
      await open(t, partsView, account: _u1, checksAccount: _u2);
      expect(checksFile(_u1).existsSync(), isFalse);
      expect(checksFile(_u2).existsSync(), isFalse);
    });

    testWidgets('checks that do not say whose they are', (t) async {
      allPassed();
      final checks = _FakeChecks();
      await open(t, partsView, checks: checks);
      expect(checks.recorded, isEmpty);
    });
  });

  group('condition 2: newer or damaged file, nothing is written', () {
    testWidgets('newer parts file', (t) async {
      allPassed(schema: 99);
      final before = partsFile().readAsStringSync();
      await open(t, find.text(SettingsCopy.progressNewerVersion.$1));
      expect(checksFile().existsSync(), isFalse);
      expect(partsFile().readAsStringSync(), before);
    });

    testWidgets('newer checks file: bytes stay, no error told', (t) async {
      allPassed();
      final text = checksText(
        lesson.id,
        V1CheckEvidence.selfReport,
        schema: 99,
      );
      checksFile().writeAsStringSync(text);
      await open(t, partsView);
      expect(checksFile().readAsStringSync(), text);
      expect(told, findsNothing);
    });

    testWidgets('damaged parts file', (t) async {
      allPassed();
      // Every part is still in it; only the last bracket is lost.
      final whole = partsFile().readAsStringSync();
      partsFile().writeAsStringSync(whole.substring(0, whole.length - 1));
      await open(t, toDoView);
      expect(find.text(TestFlowCopy.partsQuarantined.$1), findsOneWidget);
      expect(checksFile().existsSync(), isFalse);
    });

    testWidgets('damaged checks file: not now and not on a later opening', (
      t,
    ) async {
      allPassed();
      checksFile().writeAsStringSync('{');
      for (var opening = 1; opening <= 2; opening++) {
        await open(t, partsView);
        expect(checksFile().existsSync(), isFalse, reason: 'opening $opening');
      }
      final copy = File(
        '${checksFile().parent.path}/device_only/damaged/local/'
        '${V1LessonCheckStore.fileName}.corrupt-2026-12-22',
      );
      expect(copy.readAsStringSync(), '{');
      expect(
        V1ProgressQuarantineNotice.takePending(),
        isTrue,
        reason: 'the course still tells it',
      );
    });

    testWidgets('checks file set aside long ago, a sound one since', (t) async {
      allPassed();
      File('${checksFile().path}.corrupt-2026-11-02-2').writeAsStringSync('{');
      final text = checksText(_otherLesson, V1CheckEvidence.selfReport);
      checksFile().writeAsStringSync(text);
      await open(t, partsView);
      expect(checksFile().readAsStringSync(), text);
    });

    testWidgets("another file's or account's set-aside copy does not count", (
      t,
    ) async {
      allPassed(account: _u1);
      for (final other in [partsFile(_u1), checksFile()]) {
        File('${other.path}.corrupt-2026-11-02').writeAsStringSync('{');
      }
      await open(t, partsView, account: _u1);
      expect(stored(_u1).keys, [lesson.id]);
    });

    testWidgets('checks file not readable now: left as it is, parts shown', (
      t,
    ) async {
      allPassed();
      final text = checksText(_otherLesson, V1CheckEvidence.selfReport);
      checksFile().writeAsStringSync(text);
      Process.runSync('chmod', ['000', checksFile().path]);
      await open(t, partsView);
      expect(told, findsNothing);
      Process.runSync('chmod', ['600', checksFile().path]);
      expect(checksFile().readAsStringSync(), text);
    });
  });

  group('condition 3: a progress reset does not bring the pass back', () {
    for (final kept in [false, true]) {
      testWidgets(kept ? 'the pass was stored' : 'the pass was missing', (
        t,
      ) async {
        allPassed();
        if (kept) await open(t, partsView);
        await reset(t, root);
        await open(t, toDoView);
        expect(stored(), isEmpty);
      });
    }

    // The reset stops at every file, in the order it takes them.
    final files = [
      TestFlowStore.fileName,
      practiceProgressFile(Directory('')).uri.pathSegments.last,
      V1LessonCheckStore.fileName,
      EarWeakPointsStore.fileName,
    ];
    for (final (steps, stopAt) in files.indexed) {
      testWidgets('a reset that stops after $steps files', (t) async {
        allPassed();
        checksFile().writeAsStringSync(
          checksText(lesson.id, V1CheckEvidence.testPass),
        );
        // As when the app is closed in the middle.
        await expectLater(
          IOOverrides.runWithIOOverrides(() => reset(t, root), _StopAt(stopAt)),
          throwsA(isA<FileSystemException>()),
        );
        expect(partsFile().existsSync(), steps < 1);
        final passWasDeleted = !checksFile().existsSync();
        expect(passWasDeleted, steps > 2);
        await open(t, partsFile().existsSync() ? partsView : toDoView);
        if (passWasDeleted) expect(checksFile().existsSync(), isFalse);
      });
    }
  });

  group('condition 4: the write fails', () {
    // The temp file's name is taken by a folder: the write itself fails.
    Directory blockWrites() =>
        Directory('${checksFile().path}.tmp')..createSync();

    testWidgets('told; Retry writes the pass, no part is done again', (
      t,
    ) async {
      allPassed();
      final block = blockWrites();
      await open(t, told);
      expect(find.byKey(const Key('test-flow-save-error')), findsOneWidget);
      expect(partsView, findsNothing);
      expect(t.takeException(), isNull);

      // Still full: still told.
      await t.tap(find.byKey(_retry));
      await t.pump();
      expect(told, findsNothing);
      await pumpUntilTrue(t, () => told.evaluate().isNotEmpty, 'told again');
      expect(checksFile().existsSync(), isFalse);

      block.deleteSync();
      await t.tap(find.byKey(_retry));
      await pumpUntilTrue(t, () => partsView.evaluate().isNotEmpty, 'passed');
      expect(told, findsNothing);
      expect(stored().keys, [lesson.id]);
    });

    testWidgets('Retry after the parts are gone writes nothing', (t) async {
      allPassed();
      final block = blockWrites();
      await open(t, told);
      block.deleteSync();
      partsFile().deleteSync();
      await t.tap(find.byKey(_retry));
      await pumpUntilTrue(t, () => toDoView.evaluate().isNotEmpty, 'parts');
      expect(checksFile().existsSync(), isFalse);
    });
  });
}

/// The app ends where it would touch the file [name].
final class _StopAt extends IOOverrides {
  _StopAt(this.name);
  final String name;
  @override
  File createFile(String path) => path.endsWith(name)
      ? throw FileSystemException('stopped', path)
      : super.createFile(path);
}
