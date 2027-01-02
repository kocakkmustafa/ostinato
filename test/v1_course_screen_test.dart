// v1 full guitar course screen: levels → modules → lessons with status chips;
// measured lessons open the practice loop, the others the lesson reader
// (self-check, held checkpoint, tuner); "Start next lesson" in course order.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/practice/loop/practice_loop_screen.dart';
import 'package:ostinato/app/practice/loop/practice_marks.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_lesson_reader_screen.dart';
import 'package:ostinato/app/practice/loop/v1_practice_list_screen.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';
import 'package:ostinato/app/tuner/tuner_check_memory.dart';

import 'support/course_file_counts.dart';
import 'support/practice_host.dart';

Map<String, dynamic> _json(String id) =>
    jsonDecode(File('content/v1/gtr/$id.json').readAsStringSync())
        as Map<String, dynamic>;

/// A measured lesson (m02-02's body) under another id.
V1Lesson measuredAs(String id) =>
    V1Lesson.fromJson(_json('gtr-s1-m02-02')..['id'] = id);

List<V1Lesson> bundled() => [
  for (final f in Directory('content/v1/gtr').listSync())
    if (f is File && f.path.endsWith('.json'))
      V1Lesson.fromJson(jsonDecode(f.readAsStringSync())),
];

final _score = PracticeScore.parse('E2 F2 G2 F2 | E2 F2 G2 F2');

PracticeRunSummary _passing() => PracticeRunSummary.of(
  score: _score,
  outcomes: [
    for (var i = 0; i < 8; i++)
      NoteOutcome(
        eventIndex: i,
        bar: _score.events[i].bar,
        pass: 0,
        mark: PracticeMark.correct,
        expectedMidi: _score.events[i].midi,
      ),
  ],
  bpm: 60,
  openBpm: 50,
  targetBpm: 60,
  completed: true,
  loopUsed: false,
  waitUsed: false,
  criteria: const PassCriteria(minAccuracy: .8),
);

final class _MemoryProgress implements V1PracticeProgress {
  final Map<String, V1PracticeRecord> records = {};
  @override
  Future<Map<String, V1PracticeRecord>> load() async => Map.of(records);
  @override
  Future<V1PracticeRecord> recordRun(
    String lessonId,
    PracticeRunSummary summary, {
    DateTime? at,
  }) async => records[lessonId] =
      (records[lessonId] ?? V1PracticeRecord(lessonId: lessonId)).withRun(
        summary,
        at ?? DateTime.utc(2026, 11, 1),
      );
}

final class _MemoryChecks implements V1LessonChecks {
  final Map<String, V1LessonCheck> checks = {};
  bool fail = false;
  @override
  Future<Map<String, V1LessonCheck>> load() async => Map.of(checks);
  @override
  Future<V1LessonCheck> record(
    String lessonId,
    V1CheckEvidence evidence, {
    DateTime? at,
  }) async {
    if (fail) throw const FileSystemException('disk full');
    return checks[lessonId] = mergeLessonCheck(
      checks[lessonId],
      V1LessonCheck(
        lessonId: lessonId,
        evidence: evidence,
        at: at ?? DateTime.utc(2026, 11, 2),
      ),
    );
  }
}

class _FakePractice extends StatefulWidget {
  const _FakePractice({required this.onOpen, required this.pass});
  final VoidCallback onOpen;
  final Future<Object?> Function() pass;
  @override
  State<_FakePractice> createState() => _FakePracticeState();
}

class _FakePracticeState extends State<_FakePractice> {
  @override
  void initState() {
    super.initState();
    widget.onOpen();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(
      children: [
        TextButton(
          onPressed: () async {
            await widget.pass();
            if (context.mounted) {
              Navigator.of(context).pop(PracticeExit.openNextLesson);
            }
          },
          child: const Text('pass'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(PracticeExit.closed),
          child: const Text('close'),
        ),
      ],
    ),
  );
}

SetupProfileStore _visitedSetup() {
  final skip = SetupStepRecord(
    SetupStepState.skipped,
    DateTime.utc(2026, 11, 1),
  );
  return MemorySetupProfileStore(
    SetupProfile.empty.copyWith(
      placement: skip,
      roomStep: skip,
      latencyStep: skip,
      tuningStep: skip,
    ),
  );
}

void _tall(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 5000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  final course = V1CourseCatalog(bundled());

  testWidgets(
    'measured: module lock, no wizard in front, a gate pass opens the '
    'next module and its first lesson',
    (tester) async {
      _tall(tester);
      final progress = _MemoryProgress();
      final catalog = V1CourseCatalog([
        measuredAs('gtr-s1-m01-08'),
        measuredAs('gtr-s1-m02-01'),
        measuredAs('gtr-s1-m02-02'),
      ]);
      final opened = <String>[];
      final setupOpened = <int>[];
      final setup = MemorySetupProfileStore();
      await tester.pumpWidget(
        practiceHost(
          V1PracticeListScreen(
            catalog: Future.value(catalog),
            progressFactory: (_) => progress,
            checksFactory: (_) => _MemoryChecks(),
            setupStore: setup,
            openSetup: (_) async {
              setupOpened.add(1);
              final skip = SetupStepRecord(
                SetupStepState.skipped,
                DateTime.utc(2026, 11, 1),
              );
              await setup.update(
                (p) => p.copyWith(
                  placement: skip,
                  roomStep: skip,
                  latencyStep: skip,
                  tuningStep: skip,
                ),
              );
            },
            practiceScreenBuilder: (l, p, hasNext) => _FakePractice(
              onOpen: () => opened.add(l.id),
              pass: () => p.recordRun(l.id, _passing()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Guitar course'), findsOneWidget);
      expect(
        find.text('Locked · clear the checkpoint before'),
        findsOneWidget,
        reason: 'module 2 waits for the module 1 gate',
      );
      await tester.tap(find.byKey(const Key('v1-course-unit-gtr-s1-m02')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('v1-practice-gtr-s1-m02-01')));
      await tester.pumpAndSettle();
      expect(opened, isEmpty, reason: 'a locked lesson does not open');
      expect(find.text('With the microphone'), findsNWidgets(3));
      await tester.tap(find.byKey(const Key('v1-practice-gtr-s1-m01-08')));
      await tester.pumpAndSettle();
      expect(
        setupOpened,
        isEmpty,
        reason:
            'YENİ-20: the wizard no longer stands in front of a measured '
            'lesson',
      );
      await tester.tap(find.text('pass'));
      await tester.pumpAndSettle();
      expect(opened, ['gtr-s1-m01-08', 'gtr-s1-m02-01']);
      await tester.tap(find.text('close'));
      await tester.pumpAndSettle();
      expect(find.text('MEASURED · COMPLETED · ♩=60'), findsOneWidget);
      expect(find.text('Open · 0 of 2 done'), findsOneWidget);
      // Inside an open module there is no lock.
      expect(find.text('OPEN'), findsNWidgets(2));
      await tester.tap(find.byKey(const Key('v1-practice-gtr-s1-m02-02')));
      await tester.pumpAndSettle();
      expect(opened.last, 'gtr-s1-m02-02');
      expect(setupOpened, isEmpty);
    },
  );

  testWidgets('"Next" chip: the "Start next lesson" lesson, others tappable', (
    tester,
  ) async {
    _tall(tester);
    final progress = _MemoryProgress();
    final checks = _MemoryChecks();
    for (final id in ['gtr-s1-m01-08', 'gtr-s1-m02-11']) {
      await progress.recordRun(id, _passing());
    }
    // M01 and M02 done otherwise too: the next lesson is M03's first.
    for (final unit in ['gtr-s1-m01', 'gtr-s1-m02']) {
      for (final l in course.unit(unit)!.lessons) {
        if (l.availability == V1LessonAvailability.measured ||
            l.availability == V1LessonAvailability.tuner) {
          await progress.recordRun(l.id, _passing());
        } else {
          await checks.record(l.id, V1CheckEvidence.selfReport);
        }
      }
    }
    final opened = <String>[];
    await tester.pumpWidget(
      practiceHost(
        V1PracticeListScreen(
          catalog: Future.value(course),
          progressFactory: (_) => progress,
          checksFactory: (_) => checks,
          setupStore: _visitedSetup(),
          practiceScreenBuilder: (l, p, hasNext) => _FakePractice(
            onOpen: () => opened.add(l.id),
            pass: () => p.recordRun(l.id, _passing()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final state = V1CourseState(
      course,
      await progress.load(),
      await checks.load(),
    );
    expect(state.next!.id, 'gtr-s1-m03-01');
    // The unit holding the next lesson is expanded; exactly one chip.
    expect(find.byKey(const Key('v1-course-next-gtr-s1-m03-01')), findsOne);
    expect(find.text('Next'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Suggested next lesson')), findsOne);
    // The rhythm checkpoint is measured now and opens the practice loop.
    expect(
      tester
          .widget<Text>(find.byKey(const Key('v1-course-chip-gtr-s1-m03-01')))
          .data,
      'With the microphone',
    );
    // No lock inside the module: a later lesson opens directly.
    await tester.tap(find.byKey(const Key('v1-practice-gtr-s1-m03-05')));
    await tester.pumpAndSettle();
    expect(opened, ['gtr-s1-m03-05']);
    await tester.tap(find.text('pass'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('close'));
    await tester.pumpAndSettle();
    // Passing another lesson does not move the chip past an open one.
    expect(find.byKey(const Key('v1-course-next-gtr-s1-m03-01')), findsOne);
    await tester.tap(find.byKey(const Key('v1-practice-gtr-s1-m03-01')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('pass'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('close'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('v1-course-next-gtr-s1-m03-01')), findsNothing);
    expect(find.byKey(const Key('v1-course-next-gtr-s1-m03-02')), findsOne);
    expect(find.text('Next'), findsOneWidget);
  });

  testWidgets('Turkish "Next" chip reads "Sıradaki"', (tester) async {
    _tall(tester);
    await tester.pumpWidget(
      practiceHost(
        locale: 'tr',
        V1PracticeListScreen(
          catalog: Future.value(course),
          progressFactory: (_) => _MemoryProgress(),
          checksFactory: (_) => _MemoryChecks(),
          setupStore: _visitedSetup(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // Fresh install: the chip follows "Start next lesson" (YENİ-20).
    expect(find.byKey(const Key('v1-course-next-gtr-s1-m01-06')), findsOne);
    expect(find.text('Sıradaki'), findsOneWidget);
  });

  testWidgets('"Start next lesson": first open lesson not done, course order', (
    tester,
  ) async {
    final progress = _MemoryProgress();
    await progress.recordRun('gtr-s1-m01-08', _passing());
    final catalog = V1CourseCatalog([
      measuredAs('gtr-s1-m01-08'),
      measuredAs('gtr-s1-m02-01'),
    ]);
    final opened = <String>[];
    await tester.pumpWidget(
      practiceHost(
        V1PracticeListScreen(
          startNext: true,
          catalog: Future.value(catalog),
          progressFactory: (_) => progress,
          checksFactory: (_) => _MemoryChecks(),
          setupStore: _visitedSetup(),
          practiceScreenBuilder: (l, p, hasNext) => _FakePractice(
            onOpen: () => opened.add(l.id),
            pass: () => p.recordRun(l.id, _passing()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(opened, ['gtr-s1-m02-01']);
    await tester.tap(find.text('close'));
    await tester.pumpAndSettle();
    expect(find.byType(V1PracticeListScreen), findsOneWidget);
    expect(opened, ['gtr-s1-m02-01'], reason: 'opens once, not on return');
  });

  testWidgets('"Start next lesson" on a fresh course opens the first measured '
      'lesson, not the first reading lesson (YENİ-20)', (tester) async {
    _tall(tester);
    final opened = <String>[];
    final firstMeasured = course.lessons.firstWhere(
      (l) => l.availability == V1LessonAvailability.measured,
    );
    await tester.pumpWidget(
      practiceHost(
        V1PracticeListScreen(
          startNext: true,
          catalog: Future.value(course),
          progressFactory: (_) => _MemoryProgress(),
          checksFactory: (_) => _MemoryChecks(),
          setupStore: MemorySetupProfileStore(),
          practiceScreenBuilder: (l, p, hasNext) => _FakePractice(
            onOpen: () => opened.add(l.id),
            pass: () => p.recordRun(l.id, _passing()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(V1LessonReaderScreen), findsNothing);
    expect(opened, [firstMeasured.id]);
    expect(firstMeasured.id, isNot('gtr-s1-m01-01'));
  });

  test('startNext: fresh install goes to the first measured lesson, any '
      'progress returns to course order', () {
    final fresh = V1CourseState(course, {}, {});
    final first = course.lessons.firstWhere(
      (l) => l.availability == V1LessonAvailability.measured,
    );
    expect(fresh.startNext?.id, first.id);
    expect(fresh.next?.id, 'gtr-s1-m01-01', reason: 'course order unchanged');
    final withCheck = V1CourseState(course, {}, {
      'gtr-s1-m01-01': V1LessonCheck(
        lessonId: 'gtr-s1-m01-01',
        evidence: V1CheckEvidence.selfReport,
        at: DateTime.utc(2026, 12, 13),
      ),
    });
    expect(withCheck.startNext?.id, withCheck.next?.id);
  });

  testWidgets('full course: levels, modules and honest chips', (tester) async {
    _tall(tester);
    await tester.pumpWidget(
      practiceHost(
        V1PracticeListScreen(
          catalog: Future.value(course),
          progressFactory: (_) => _MemoryProgress(),
          checksFactory: (_) => _MemoryChecks(),
          setupStore: _visitedSetup(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final level in [1, 2, 3, 4]) {
      expect(find.text('Level $level'), findsOneWidget);
    }
    // OST-195 (H-19): "N lessons and M level tests", the numbers from the
    // lesson files (test/support), never the catalogue length (it counts tests).
    final counts = courseFileCounts('gtr');
    expect(
      find.textContaining(
        'The guitar course has ${counts.lessons} lessons and '
        '${counts.tests} level tests',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('All 240 lessons'), findsNothing);
    expect(find.text('Module 19A · Acoustic track'), findsOneWidget);
    expect(find.text('Level 4 test · Electric track'), findsOneWidget);
    // Module 1 (the next lesson's) is expanded.
    String chip(String id) =>
        tester.widget<Text>(find.byKey(Key('v1-course-chip-$id'))).data!;
    expect(chip('gtr-s1-m01-01'), 'On-screen drill');
    // O2-078: the camera parts are open; the chip says which one it is.
    expect(chip('gtr-s1-m01-02'), 'Checklist · camera hint');
    expect(chip('gtr-s1-m01-03'), 'Checklist · camera mirror');
    expect(chip('gtr-s1-m01-04'), 'Tuner');
    expect(chip('gtr-s1-m01-06'), 'With the microphone');
    expect(chip('gtr-s1-m01-07'), 'With the microphone');
    expect(find.text('Open · 0 of 13 done'), findsOneWidget);
    // Module 4 is locked; its chord lessons are self-checks and its gate is
    // held.
    await tester.tap(find.byKey(const Key('v1-course-unit-gtr-s1-m04')));
    await tester.pumpAndSettle();
    expect(
      chip('gtr-s1-m04-01'),
      'Self-check · no mic feedback in this lesson',
    );
    expect(chip('gtr-s1-m04-11'), 'Self-check · cannot be measured');
    expect(
      tester
          .widget<Text>(find.byKey(const Key('v1-course-status-gtr-s1-m04-11')))
          .data,
      'LOCKED · CLEAR THE CHECKPOINT BEFORE',
    );
  });

  testWidgets('reader: self-check needs every tick, saves self-reported', (
    tester,
  ) async {
    _tall(tester);
    final checks = _MemoryChecks();
    // Every lesson of Module 1 without a reference is now heard by the app, so
    // the self-check page is shown with m01-06 as it is without its line.
    final unheard = V1CourseCatalog([
      for (final l in bundled())
        if (l.id == 'gtr-s1-m01-06')
          V1Lesson.fromJson(
            _json(l.id)
              ..update('practice', (p) => (p as Map)..remove('sequence')),
          )
        else
          l,
    ]);
    await tester.pumpWidget(
      practiceHost(
        V1PracticeListScreen(
          catalog: Future.value(unheard),
          progressFactory: (_) => _MemoryProgress(),
          checksFactory: (_) => checks,
          setupStore: _visitedSetup(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('v1-practice-gtr-s1-m01-06')));
    await tester.pumpAndSettle();
    expect(find.byType(V1LessonReaderScreen), findsOneWidget);
    expect(
      find.textContaining('This lesson gives no feedback from the microphone'),
      findsOneWidget,
    );
    // It names no reference, so the page speaks of none (O2-164).
    expect(find.byKey(const Key('v1-reader-reference')), findsNothing);
    final lesson = unheard.lesson('gtr-s1-m01-06')!.lesson;
    expect(find.text(lesson.goal.en), findsOneWidget);
    for (final item in lesson.selfCheck) {
      expect(find.text(item.en), findsOneWidget);
    }
    FilledButton mark() => tester.widget<FilledButton>(
      find.byKey(const Key('v1-reader-mark-done')),
    );
    expect(mark().onPressed, isNull);
    for (var i = 0; i < lesson.selfCheck.length - 1; i++) {
      await tester.tap(find.byKey(Key('v1-reader-check-$i')));
    }
    await tester.pump();
    expect(mark().onPressed, isNull, reason: 'one item left');
    await tester.tap(
      find.byKey(Key('v1-reader-check-${lesson.selfCheck.length - 1}')),
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('v1-reader-mark-done')));
    await tester.pumpAndSettle();
    expect(find.text('Practised by myself, not measured'), findsOneWidget);
    expect(
      checks.checks['gtr-s1-m01-06']!.evidence,
      V1CheckEvidence.selfReport,
    );
    // Next lesson in course order opens from the reader.
    await tester.tap(find.byKey(const Key('v1-reader-next')));
    await tester.pumpAndSettle();
    expect(
      find.text(course.lesson('gtr-s1-m01-07')!.lesson.title.en),
      findsWidgets,
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<Text>(find.byKey(const Key('v1-course-status-gtr-s1-m01-06')))
          .data,
      'PRACTISED BY MYSELF',
    );
    expect(find.text('Open · 1 of 13 done · 1 by yourself'), findsOneWidget);
  });

  testWidgets('held checkpoint: practised as self-check, next module opens '
      '"not measured"', (tester) async {
    _tall(tester);
    final progress = _MemoryProgress();
    for (final id in [
      'gtr-s1-m01-08',
      'gtr-s1-m01-10',
      'gtr-s1-m02-10',
      'gtr-s1-m02-11',
      'gtr-s1-m03-10',
      'gtr-s1-m03-11',
    ]) {
      await progress.recordRun(id, _passing());
    }
    final checks = _MemoryChecks();
    await tester.pumpWidget(
      practiceHost(
        V1PracticeListScreen(
          catalog: Future.value(course),
          progressFactory: (_) => progress,
          checksFactory: (_) => checks,
          setupStore: _visitedSetup(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('v1-course-unit-gtr-s1-m04')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<Text>(find.byKey(const Key('v1-course-status-gtr-s1-m04-11')))
          .data,
      'HELD · CANNOT BE PASSED YET',
    );
    await tester.tap(find.byKey(const Key('v1-practice-gtr-s1-m04-11')));
    await tester.pumpAndSettle();
    expect(find.textContaining('cannot be passed now'), findsOneWidget);
    // No checklist of its own: the generic one, with the target tempo.
    final target = course
        .lesson('gtr-s1-m04-11')!
        .lesson
        .practice
        .tempo!
        .target;
    expect(find.text('I played it at the target tempo, ♩=$target.'), findsOne);
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byKey(Key('v1-reader-check-$i')));
    }
    await tester.pump();
    await tester.tap(find.byKey(const Key('v1-reader-mark-done')));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('The checkpoint does not count as passed'),
      findsOneWidget,
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<Text>(find.byKey(const Key('v1-course-status-gtr-s1-m04-11')))
          .data,
      'PRACTISED BY MYSELF · NOT MEASURED',
    );
    // The level test after M04 opens, labelled "not measured".
    final testStatus = find.byKey(
      const Key('v1-course-unit-status-gtr-s1-test'),
    );
    await tester.scrollUntilVisible(testStatus, 300);
    expect(
      tester.widget<Text>(testStatus).data,
      'Open · checkpoint not measured · 0 of 1 done',
    );
  });

  testWidgets('a level test done as a self-check never looks passed', (
    tester,
  ) async {
    _tall(tester);
    final checks = _MemoryChecks();
    Future<void> pump() async {
      await tester.pumpWidget(
        practiceHost(
          V1PracticeListScreen(
            key: UniqueKey(),
            catalog: Future.value(course),
            progressFactory: (_) => _MemoryProgress(),
            checksFactory: (_) => checks,
            setupStore: _visitedSetup(),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    final unit = find.byKey(const PageStorageKey('v1-course-unit-gtr-s1-test'));
    Finder icon(IconData i) =>
        find.descendant(of: unit, matching: find.byIcon(i));
    await checks.record('gtr-s1-test', V1CheckEvidence.selfReport);
    await pump();
    expect(icon(Icons.task_alt), findsWidgets);
    expect(icon(Icons.check_circle), findsNothing);
    expect(
      tester
          .widget<Text>(
            find.byKey(const Key('v1-course-unit-status-gtr-s2-m05')),
          )
          .data,
      startsWith('Open · checkpoint not measured'),
    );
    // A test that was really passed keeps the check mark.
    await checks.record('gtr-s1-test', V1CheckEvidence.testPass);
    await pump();
    expect(icon(Icons.check_circle), findsWidgets);
  });

  testWidgets('tuner lesson: only an all-in-tune tuner check completes it', (
    tester,
  ) async {
    _tall(tester);
    final checks = _MemoryChecks();
    TunerCheck? next;
    await tester.pumpWidget(
      practiceHost(
        V1PracticeListScreen(
          catalog: Future.value(course),
          progressFactory: (_) => _MemoryProgress(),
          checksFactory: (_) => checks,
          setupStore: _visitedSetup(),
          tuner: (_) async => next,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('v1-practice-gtr-s1-m01-04')));
    await tester.pumpAndSettle();
    expect(find.textContaining('±5 cents'), findsOneWidget);
    expect(find.byKey(const Key('v1-reader-mark-done')), findsNothing);
    next = TunerCheck(
      presetId: 'guitar.standard',
      inTune: 5,
      total: 6,
      at: DateTime.utc(2026, 11, 2),
    );
    await tester.tap(find.byKey(const Key('v1-reader-tuner')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Not every string was in tune'), findsOneWidget);
    expect(checks.checks, isEmpty);
    next = TunerCheck(
      presetId: 'guitar.standard',
      inTune: 6,
      total: 6,
      at: DateTime.utc(2026, 11, 2),
    );
    await tester.tap(find.byKey(const Key('v1-reader-tuner')));
    await tester.pumpAndSettle();
    expect(
      find.text('Tuned · all strings in tune, measured by the tuner'),
      findsOneWidget,
    );
    expect(
      checks.checks['gtr-s1-m01-04']!.evidence,
      V1CheckEvidence.tunerCheck,
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<Text>(find.byKey(const Key('v1-course-status-gtr-s1-m01-04')))
          .data,
      'MEASURED · IN TUNE',
    );
  });

  testWidgets('reader: a failed save says so; Turkish copy', (tester) async {
    _tall(tester);
    final checks = _MemoryChecks()..fail = true;
    final lesson = course.lesson('gtr-s2-m08-09')!;
    expect(lesson.availability, V1LessonAvailability.selfCheckLesson);
    await tester.pumpWidget(
      practiceHost(
        locale: 'tr',
        V1LessonReaderScreen(lesson: lesson, checks: checks),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Bu ders bir öz-kontrol dersidir'), findsOne);
    for (var i = 0; i < lesson.lesson.selfCheck.length; i++) {
      await tester.tap(find.byKey(Key('v1-reader-check-$i')));
    }
    await tester.pump();
    await tester.tap(find.byKey(const Key('v1-reader-mark-done')));
    await tester.pumpAndSettle();
    expect(find.text('Kaydedilemedi. Tekrar dene.'), findsOneWidget);
    expect(checks.checks, isEmpty);
  });
}
