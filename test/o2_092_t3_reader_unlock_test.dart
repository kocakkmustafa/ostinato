// O2-092-T3: the lesson reader's done line comes from the real unlock state
// (V1CourseState.readerUnlock over the bundled catalog), never from the lesson
// type. Four states: opened as measured, opened as "not measured", nothing
// opened (its drill or test is still needed), nothing depends on the lesson.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_course_copy.dart';
import 'package:ostinato/app/practice/loop/v1_lesson_reader_screen.dart';

import 'support/ear_singing_rig.dart';
import 'support/practice_host.dart';

final DateTime _at = DateTime.utc(2026, 12, 22);

V1LessonCheck _check(String id, V1CheckEvidence e) =>
    V1LessonCheck(lessonId: id, evidence: e, at: _at);

final class _Checks implements V1LessonChecks {
  @override
  Future<Map<String, V1LessonCheck>> load() async => const {};
  @override
  Future<V1LessonCheck> record(
    String lessonId,
    V1CheckEvidence evidence, {
    DateTime? at,
  }) async => _check(lessonId, evidence);
}

void _tall(WidgetTester tester) {
  tester.view.physicalSize = const Size(900, 6000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// The four held ear checkpoints whose checklist opens nothing.
const _needPass = [
  'ear-s1-test',
  'ear-s2-m08-06',
  'ear-s1-m02-07',
  'ear-s2-m06-07',
];

/// Does the sentence promise that the next module is open?
bool _claimsOpen(String en) => en.contains('next module is open');

/// The rule this task replaces: the sentence by lesson type.
String _legacy(V1CourseLesson l) => l.availability == V1LessonAvailability.held
    ? V1CourseCopy.readerHeldDone.$1
    : V1CourseCopy.readerDoneSelf.$1;

Future<void> _pump(
  WidgetTester tester,
  V1CourseState state,
  V1CourseLesson lesson, {
  V1LessonCheck? existing,
  double scale = 1,
}) async {
  await tester.pumpWidget(
    practiceHost(
      Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: V1LessonReaderScreen(
            key: ValueKey('${lesson.id}-${existing?.evidence}'),
            lesson: lesson,
            checks: _Checks(),
            existing: existing,
            courseState: state,
            earSinging: adultSings,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tickAndMark(WidgetTester tester) async {
  for (var i = 0; ; i++) {
    final f = find.byKey(Key('v1-reader-check-$i'));
    if (f.evaluate().isEmpty) break;
    await tester.ensureVisible(f);
    await tester.tap(f);
    await tester.pump();
  }
  final mark = find.byKey(const Key('v1-reader-mark-done'));
  await tester.ensureVisible(mark);
  await tester.tap(mark);
  await tester.pumpAndSettle();
}

String _status(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const Key('v1-reader-status'))).data!;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late V1CourseCatalog ear;
  late V1CourseCatalog gtr;
  late V1CourseState earFresh;
  late V1CourseState gtrFresh;
  setUpAll(() async {
    ear = await V1CourseCatalog.load(course: 'ear');
    gtr = await V1CourseCatalog.load(course: 'gtr');
    earFresh = V1CourseState(ear, const {}, const {});
    gtrFresh = V1CourseState(gtr, const {}, const {});
  });

  Set<String> gates(V1CourseCatalog c) => {
    for (final u in c.units) ...u.requiredGateIds,
  };

  V1ReaderUnlock after(V1CourseState s, String id, V1CheckEvidence e) =>
      V1CourseState(s.catalog, s.records, {
        ...s.checks,
        id: _check(id, e),
      }).readerUnlock(s.catalog.lesson(id)!);

  group('state, over the real catalog', () {
    test('the four ear checkpoints: ticking opens nothing', () {
      for (final id in _needPass) {
        final l = ear.lesson(id)!;
        expect(l.availability, V1LessonAvailability.held, reason: id);
        expect(gates(ear), contains(id), reason: id);
        expect(
          after(earFresh, id, V1CheckEvidence.selfReport),
          V1ReaderUnlock.needsPass,
          reason: id,
        );
      }
    });

    test('a real pass opens the next unit: test as measured, drill as "not'
        ' measured"', () {
      for (final id in _needPass) {
        final l = ear.lesson(id)!;
        if (l.hasTestFlow) {
          // O2-096: measured only when a required part is clapped.
          expect(
            after(earFresh, id, V1CheckEvidence.testPass),
            l.requiredParts.measured > 0
                ? V1ReaderUnlock.openedMeasured
                : V1ReaderUnlock.openedNotMeasured,
            reason: id,
          );
        } else {
          expect(l.drillReady, isTrue, reason: id);
          expect(
            after(earFresh, id, V1CheckEvidence.drillPass),
            V1ReaderUnlock.openedNotMeasured,
            reason: id,
          );
        }
      }
    });

    test('every held lesson: the state agrees with the real unlock', () {
      for (final c in [ear, gtr]) {
        final fresh = V1CourseState(c, const {}, const {});
        for (final l in c.lessons) {
          if (l.availability != V1LessonAvailability.held) continue;
          for (final e in V1CheckEvidence.values) {
            final s = V1CourseState(c, const {}, {l.id: _check(l.id, e)});
            final got = s.readerUnlock(l);
            final dependents = [
              for (final u in c.units)
                if (u.requiredGateIds.contains(l.id)) u,
            ];
            if (dependents.isEmpty) {
              expect(got, V1ReaderUnlock.opensNothing, reason: l.id);
              continue;
            }
            // Opened means some unit that was closed is open now.
            final opened = [
              for (final u in dependents)
                if (fresh.units[u.id] == V1UnitOpen.locked &&
                    s.units[u.id] != V1UnitOpen.locked)
                  u,
            ];
            final claims =
                got == V1ReaderUnlock.openedMeasured ||
                got == V1ReaderUnlock.openedNotMeasured;
            expect(
              claims,
              opened.isNotEmpty,
              reason: '${l.id} $e → $got, opened ${opened.map((u) => u.id)}',
            );
          }
        }
      }
    });

    test('broken example: the lesson-type rule is caught', () {
      // Ticking the checklist of a lesson the old rule still sentenced as
      // "next module open" while it stayed locked.
      for (final id in _needPass) {
        final l = ear.lesson(id)!;
        final truth = after(earFresh, id, V1CheckEvidence.selfReport);
        final legacyClaims = _claimsOpen(_legacy(l));
        final claimsOpen =
            truth == V1ReaderUnlock.openedMeasured ||
            truth == V1ReaderUnlock.openedNotMeasured;
        expect(legacyClaims, isTrue, reason: id);
        expect(claimsOpen, isFalse, reason: id);
        expect(legacyClaims == claimsOpen, isFalse, reason: 'caught: $id');
      }
    });
  });

  group('reader sentence', () {
    testWidgets('nothing opened: drill or test still needed (4 lessons)', (
      tester,
    ) async {
      _tall(tester);
      for (final id in _needPass) {
        await _pump(tester, earFresh, ear.lesson(id)!);
        await _tickAndMark(tester);
        final text = _status(tester);
        expect(text, V1CourseCopy.readerStillNeeded.$1, reason: id);
        expect(_claimsOpen(text), isFalse, reason: id);
        expect(find.text(V1CourseCopy.readerHeldDone.$1), findsNothing);
      }
    });

    testWidgets('opened as measured: a real test pass', (tester) async {
      _tall(tester);
      final l = ear.lesson('ear-s1-test')!;
      await _pump(
        tester,
        earFresh,
        l,
        existing: _check(l.id, V1CheckEvidence.testPass),
      );
      // O2-096: the parts by how each was judged, then what opened.
      expect(
        _status(tester),
        'Test passed: ${l.requiredParts.measured} measured, '
        '${l.requiredParts.answered} answered. '
        '${V1CourseCopy.readerModuleOpen.$1}\n'
        'Level 1 is free · later levels need a membership',
        reason: 'the end of the free level says what comes next',
      );
    });

    testWidgets('a test of questions only: open, labelled not measured', (
      tester,
    ) async {
      _tall(tester);
      final l = ear.lesson('ear-s2-m08-06')!;
      expect(l.requiredParts.measured, 0);
      final others = V1CourseState(ear, const {}, {
        for (final id in gates(ear))
          if (id != l.id) id: _check(id, V1CheckEvidence.testPass),
      });
      await _pump(
        tester,
        others,
        l,
        existing: _check(l.id, V1CheckEvidence.testPass),
      );
      expect(
        _status(tester),
        endsWith(V1CourseCopy.readerModuleOpenAnswered.$1),
      );
    });

    testWidgets('a passed drill that opens nothing is saved already', (
      tester,
    ) async {
      _tall(tester);
      final l = ear.lessons.firstWhere(
        (l) => l.drillReady && !gates(ear).contains(l.id),
      );
      await _pump(
        tester,
        earFresh,
        l,
        existing: _check(l.id, V1CheckEvidence.drillPass),
      );
      expect(_status(tester), contains('The lesson is saved as done'));
    });

    testWidgets('opened as "not measured": a passed drill', (tester) async {
      _tall(tester);
      final l = ear.lesson('ear-s2-m06-07')!;
      await _pump(
        tester,
        earFresh,
        l,
        existing: _check(l.id, V1CheckEvidence.drillPass),
      );
      expect(_status(tester), startsWith(V1CourseCopy.readerOpenedDrill.$1));
      expect(_status(tester), isNot(contains('membership')));
    });

    testWidgets('opened as "not measured": a self-report on a gate this build'
        ' cannot check', (tester) async {
      _tall(tester);
      final l = gtr.lessons.firstWhere(
        (l) =>
            l.availability == V1LessonAvailability.held &&
            !l.hasTestFlow &&
            !l.drillReady &&
            gates(gtr).contains(l.id),
      );
      await _pump(tester, gtrFresh, l);
      await _tickAndMark(tester);
      expect(_status(tester), V1CourseCopy.readerHeldDone.$1);
    });

    testWidgets('nothing depends on the lesson: no claim about a next module', (
      tester,
    ) async {
      _tall(tester);
      final lone = [
        for (final c in [ear, gtr])
          for (final l in c.lessons)
            if (l.availability == V1LessonAvailability.held &&
                !gates(c).contains(l.id))
              (c, l),
      ];
      // O2-116 P3: these are tests in parts; the page has no list to tick.
      // Their last word is said on the page once the parts are done.
      expect(lone, isNotEmpty);
      for (final (c, l) in lone) {
        final state = c == ear ? earFresh : gtrFresh;
        if (l.isOwnCheckTest) {
          await _pump(tester, state, l);
          expect(find.byKey(const Key('v1-reader-mark-done')), findsNothing);
          await _pump(
            tester,
            state,
            l,
            existing: _check(l.id, V1CheckEvidence.selfReport),
          );
        } else {
          await _pump(tester, state, l);
          await _tickAndMark(tester);
        }
        final text = _status(tester);
        expect(text, V1CourseCopy.readerDoneSelf.$1, reason: l.id);
        expect(_claimsOpen(text), isFalse, reason: l.id);
      }
    });

    testWidgets('without a course state the line claims nothing', (
      tester,
    ) async {
      _tall(tester);
      final l = ear.lesson('ear-s1-test')!;
      await tester.pumpWidget(
        practiceHost(
          V1LessonReaderScreen(
            lesson: l,
            checks: _Checks(),
            existing: _check(l.id, V1CheckEvidence.selfReport),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(_claimsOpen(_status(tester)), isFalse);
    });

    testWidgets('large text: the three new lines fit without overflow', (
      tester,
    ) async {
      _tall(tester);
      for (final (id, e) in [
        ('ear-s1-test', V1CheckEvidence.selfReport),
        ('ear-s1-test', V1CheckEvidence.testPass),
        ('ear-s2-m06-07', V1CheckEvidence.drillPass),
      ]) {
        final l = ear.lesson(id)!;
        await _pump(tester, earFresh, l, existing: _check(id, e), scale: 2);
        expect(tester.takeException(), isNull, reason: '$id $e');
        expect(find.byKey(const Key('v1-reader-status')), findsOneWidget);
      }
    });
  });
}
