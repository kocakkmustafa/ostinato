// O2-096: what was measured, answered or practised alone stays apart, and a
// part that did not pass names the lesson to go back to.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/drill/drill_copy.dart';
import 'package:ostinato/app/drill/drill_screen.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_course_copy.dart';
import 'package:ostinato/app/practice/loop/v1_lesson_reader_screen.dart';
import 'package:ostinato/app/practice/loop/v1_practice_list_screen.dart';
import 'package:ostinato/app/practice/loop/way_back.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';
import 'package:ostinato/app/test_flow/test_flow_copy.dart';
import 'package:ostinato/app/test_flow/test_flow_screen.dart';
import 'package:ostinato/app/test_flow/test_flow_store.dart';

import 'support/practice_host.dart';

V1Lesson _lesson(String id) => V1Lesson.fromJson(
  jsonDecode(
    File('content/v1/${id.split('-').first}/$id.json').readAsStringSync(),
  ),
);

V1CourseCatalog _catalog(List<String> ids) =>
    V1CourseCatalog(ids.map(_lesson), course: ids.first.split('-').first);

V1LessonCheck _check(String id, V1CheckEvidence evidence) =>
    V1LessonCheck(lessonId: id, evidence: evidence, at: DateTime.utc(2026));

V1CourseState _state(
  V1CourseCatalog catalog, [
  Map<String, V1CheckEvidence> checks = const {},
]) => V1CourseState(catalog, const {}, {
  for (final e in checks.entries) e.key: _check(e.key, e.value),
});

final class _Progress implements V1PracticeProgress {
  @override
  Future<Map<String, V1PracticeRecord>> load() async => {};
  @override
  Future<V1PracticeRecord> recordRun(
    String lessonId,
    PracticeRunSummary summary, {
    DateTime? at,
  }) => throw UnimplementedError();
}

final class _Checks implements V1LessonChecks {
  _Checks([Map<String, V1CheckEvidence> start = const {}])
    : checks = {for (final e in start.entries) e.key: _check(e.key, e.value)};
  final Map<String, V1LessonCheck> checks;
  @override
  Future<Map<String, V1LessonCheck>> load() async => Map.of(checks);
  @override
  Future<V1LessonCheck> record(
    String lessonId,
    V1CheckEvidence evidence, {
    DateTime? at,
  }) async => checks[lessonId] = mergeLessonCheck(
    checks[lessonId],
    _check(lessonId, evidence),
  );
}

final class _Flow implements TestFlowProgress {
  _Flow(this.results);
  final Map<int, bool> results;
  @override
  Future<Map<int, TestSectionResult>> load(String lessonId) async => {
    for (final e in results.entries)
      e.key: TestSectionResult(
        index: e.key,
        passed: e.value,
        at: DateTime.utc(2026),
      ),
  };
  @override
  Future<TestSectionResult> record(
    String lessonId,
    int index, {
    required bool passed,
    DateTime? at,
  }) async =>
      TestSectionResult(index: index, passed: passed, at: DateTime.utc(2026));
}

void _tall(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 5000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

String _text(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key(key))).data!;

Widget _list(V1CourseCatalog catalog, _Checks checks, {String locale = 'en'}) =>
    practiceHost(
      V1PracticeListScreen(
        catalog: Future.value(catalog),
        course: catalog.course,
        progressFactory: (_) => _Progress(),
        checksFactory: (_) => checks,
        setupStore: MemorySetupProfileStore(),
        paidFeaturesAvailable: false,
      ),
      locale: locale,
    );

void main() {
  group('course state', () {
    test('a checkpoint that can be passed now is open, not on hold', () {
      final catalog = _catalog(['ear-s1-test']);
      final l = catalog.lessons.single;
      expect(l.passable, isTrue);
      expect(_state(catalog).status(l), V1LessonStatus.open);
      final ticked = _state(catalog, {l.id: V1CheckEvidence.selfReport});
      expect(ticked.status(l), V1LessonStatus.heldSelfReported);
      expect(ticked.isDone(l), isFalse, reason: 'a tick does not finish it');
      expect(
        ticked.ownCount(catalog.units.single),
        0,
        reason: 'and it is not counted as practised alone either',
      );
      final passed = _state(catalog, {l.id: V1CheckEvidence.testPass});
      expect(passed.isDone(l), isTrue);

      final gtr = _catalog(['gtr-s2-m07-10']);
      final held = gtr.lessons.single;
      expect(held.passable, isFalse);
      expect(_state(gtr).status(held), V1LessonStatus.held);
      final own = _state(gtr, {held.id: V1CheckEvidence.selfReport});
      expect(own.isDone(held), isTrue);
      expect(own.ownCount(gtr.units.single), 1);
    });

    test('a test counts its measured and its answered parts', () {
      for (final id in ['ear-s1-test', 'ear-s2-test', 'ear-s2-m08-06']) {
        final parts = _lesson(id).practice.sections;
        final counts = V1CourseLesson.requiredPartsOf(parts);
        expect(
          counts.measured + counts.answered,
          parts.where((p) => p.required).length,
          reason: id,
        );
        expect(
          counts.measured,
          parts.where((p) => p.kind == V1SectionKind.clap).length,
          reason: id,
        );
      }
    });

    test('a module opened by questions says so, one opened by a tick '
        'does not', () {
      var answered = 0, tests = 0, ticked = 0;
      for (final course in ['ear', 'gtr']) {
        final all = V1CourseCatalog([
          for (final f in Directory('content/v1/$course').listSync())
            if (f is File && f.path.endsWith('.json'))
              V1Lesson.fromJson(jsonDecode(f.readAsStringSync())),
        ], course: course);
        for (final u in all.units.where((u) => u.requiredGateIds.length == 1)) {
          final gate = all.lesson(u.requiredGateIds.single)!;
          if (gate.hasTestFlow) {
            final s = _state(all, {gate.id: V1CheckEvidence.testPass});
            final onlyAnswers = gate.requiredParts.measured == 0;
            expect(s.openedByAnswers(u), onlyAnswers, reason: u.id);
            if (onlyAnswers) tests++;
          } else if (gate.drillReady) {
            final s = _state(all, {gate.id: V1CheckEvidence.drillPass});
            expect(s.openedByAnswers(u), isTrue, reason: u.id);
            answered++;
          } else if (gate.selfReportable && !gate.passable) {
            final s = _state(all, {gate.id: V1CheckEvidence.selfReport});
            expect(s.openedByAnswers(u), isFalse, reason: u.id);
            ticked++;
          }
        }
      }
      expect(answered, greaterThan(0));
      expect(tests, greaterThan(0));
      expect(ticked, greaterThan(0));
    });

    test('"the next module is open" only when this pass opened it', () {
      final catalog = _catalog([
        'gtr-s1-m02-02',
        'gtr-s1-m02-10',
        'gtr-s1-m03-02',
      ]);
      final gate = catalog.lesson('gtr-s1-m02-10')!;
      expect(_state(catalog).passOpensUnit(gate), isTrue);
      expect(
        _state(catalog).passOpensUnit(catalog.lesson('gtr-s1-m02-02')!),
        isFalse,
        reason: 'a lesson inside the module opens nothing',
      );
      expect(
        _state(catalog, {
          'gtr-s1-m03-02': V1CheckEvidence.selfReport,
        }).passOpensUnit(gate),
        isFalse,
        reason: 'the module was open already',
      );
    });
  });

  test('every place a drill runs has its own verdict', () {
    final notes = {for (final n in DrillPassNote.values) n.copy};
    expect(notes, hasLength(DrillPassNote.values.length));
    // On the lesson page nobody still has to go back.
    for (final n in DrillPassNote.values) {
      expect(n.saved.$1, isNot(contains('Going back')), reason: n.name);
    }
  });

  testWidgets('a missed part names its lesson; tapping opens it', (
    tester,
  ) async {
    _tall(tester);
    final test = _lesson('ear-s1-test');
    final parts = test.practice.sections;
    final failed = parts.indexWhere((p) => p.kind == V1SectionKind.drill);
    final passed = parts.lastIndexWhere((p) => p.kind == V1SectionKind.drill);
    final catalog = _catalog([...parts[failed].goBack, 'ear-s1-test']);
    final opened = <String>[];
    await tester.pumpWidget(
      practiceHost(
        TestFlowScreen(
          lesson: test,
          store: _Flow({failed: false, passed: true}),
          checks: _Checks(),
          wayBack: WayBack(
            state: _state(catalog),
            onOpen: (l) => opened.add(l.id),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(V1CourseCopy.wayBackFailed.$1), findsOneWidget);
    expect(find.byKey(Key('test-flow-way-back-$failed')), findsOneWidget);
    expect(
      _text(tester, 'test-flow-status-$passed'),
      DrillCopy.statusPassed.$1,
      reason: 'an answered part is not called measured',
    );
    final id = parts[failed].goBack.first;
    await tester.tap(find.byKey(Key('way-back-$id')));
    expect(opened, [id]);
  });

  testWidgets('a clapped part that was missed names its lesson too', (
    tester,
  ) async {
    _tall(tester);
    final test = _lesson('ear-s1-test');
    final parts = test.practice.sections;
    final clap = parts.indexWhere((p) => p.kind == V1SectionKind.clap);
    final id = parts[clap].goBack.first;
    final catalog = _catalog([id, 'ear-s1-test']);
    final opened = <String>[];
    await tester.pumpWidget(
      practiceHost(
        TestFlowScreen(
          lesson: test,
          store: _Flow({clap: false}),
          checks: _Checks(),
          wayBack: WayBack(
            state: _state(catalog),
            onOpen: (l) => opened.add(l.id),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(V1CourseCopy.wayBackFailed.$1), findsOneWidget);
    await tester.tap(find.byKey(Key('way-back-$id')));
    expect(opened, [id]);
  });

  testWidgets('a lesson that is still locked is named without a button', (
    tester,
  ) async {
    final catalog = _catalog(['gtr-s1-m02-10', 'gtr-s1-m03-02']);
    await tester.pumpWidget(
      practiceHost(
        Scaffold(
          body: WayBackCard(
            wayBack: WayBack(state: _state(catalog), onOpen: (_) {}),
            ids: const ['gtr-s1-m03-02', 'gtr-s1-m99-01'],
            heading: V1CourseCopy.wayBackHard,
          ),
        ),
      ),
    );
    expect(find.byKey(const Key('way-back')), findsOneWidget);
    expect(find.byType(TextButton), findsNothing);
    expect(
      find.text(catalog.lesson('gtr-s1-m03-02')!.lesson.title.en),
      findsOneWidget,
    );
  });

  testWidgets('course list → held checkpoint → "if this feels hard" lesson', (
    tester,
  ) async {
    _tall(tester);
    final held = _lesson('gtr-s2-m07-10');
    final back = held.practice.goBack.first;
    final catalog = _catalog([back, held.id]);
    await tester.pumpWidget(_list(catalog, _Checks()));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('v1-practice-${held.id}')));
    await tester.pumpAndSettle();
    expect(find.text(V1CourseCopy.wayBackHard.$1), findsOneWidget);
    await tester.tap(find.byKey(Key('way-back-$back')));
    await tester.pumpAndSettle();
    final reader = tester.widget<V1LessonReaderScreen>(
      find.byType(V1LessonReaderScreen),
    );
    expect(reader.lesson.id, back);
    Navigator.of(tester.element(find.byType(V1LessonReaderScreen))).pop();
    await tester.pumpAndSettle();
    expect(find.byType(V1LessonReaderScreen), findsNothing);
    expect(
      find.byType(V1PracticeListScreen),
      findsOneWidget,
      reason: 'back from the lesson is the course list, not the checkpoint',
    );
  });

  testWidgets('a reader without a way back shows no list', (tester) async {
    _tall(tester);
    final catalog = _catalog(['gtr-s2-m07-10']);
    await tester.pumpWidget(
      practiceHost(
        V1LessonReaderScreen(lesson: catalog.lessons.single, checks: _Checks()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('way-back')), findsNothing);
  });

  testWidgets('course list says how many lessons were practised alone', (
    tester,
  ) async {
    _tall(tester);
    final catalog = _catalog(['gtr-s2-m07-06', 'gtr-s2-m07-10']);
    final one = {'gtr-s2-m07-10': V1CheckEvidence.selfReport};
    expect(_state(catalog, one).ownCount(catalog.units.single), 1);
    for (final (locale, words) in [
      ('en', V1CourseCopy.ownCount.$1.replaceAll('{v0}', '1')),
      ('tr', V1CourseCopy.ownCount.$2.replaceAll('{v0}', '1')),
    ]) {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(_list(catalog, _Checks(one), locale: locale));
      await tester.pumpAndSettle();
      expect(
        _text(tester, 'v1-course-level-own-2'),
        contains(words),
        reason: locale,
      );
      expect(
        _text(tester, 'v1-course-unit-status-gtr-s2-m07'),
        contains(words),
        reason: locale,
      );
    }
  });

  testWidgets('a finished test says measured and answered apart', (
    tester,
  ) async {
    _tall(tester);
    for (final id in ['ear-s1-test', 'ear-s2-test', 'ear-s2-m08-06']) {
      final test = _lesson(id);
      final parts = test.practice.sections;
      final counts = V1CourseLesson.requiredPartsOf(parts);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        practiceHost(
          TestFlowScreen(
            lesson: test,
            store: _Flow({for (var i = 0; i < parts.length; i++) i: true}),
            checks: _Checks({id: V1CheckEvidence.testPass}),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        _text(tester, 'test-flow-result'),
        counts.measured == 0
            ? TestFlowCopy.resultAnswered.$1
            : TestFlowCopy.resultPassed.$1
                  .replaceAll('{v0}', '${counts.measured}')
                  .replaceAll('{v1}', '${counts.answered}'),
        reason: id,
      );
    }
  });

  testWidgets('way back fits a small phone with very large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final catalog = _catalog(['gtr-s2-m07-06', 'gtr-s2-m07-13']);
    await tester.pumpWidget(
      practiceHost(
        MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(3)),
          child: Scaffold(
            body: SingleChildScrollView(
              child: WayBackCard(
                wayBack: WayBack(state: _state(catalog), onOpen: (_) {}),
                ids: const ['gtr-s2-m07-06', 'gtr-s2-m07-13'],
                heading: V1CourseCopy.wayBackFailed,
              ),
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    for (final b in find.byType(TextButton).evaluate()) {
      expect(b.size!.height, greaterThanOrEqualTo(48));
    }
  });
}
