// O2-144: every finished practice event reaches the weekly goal, and one event
// is never counted twice, neither there nor in the ear repetition list.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/account_connection.dart';
import 'package:ostinato/app/course/ear_weak_points_store.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/drill/drill_screen.dart';
import 'package:ostinato/app/practice/loop/practice_loop_frame.dart';
import 'package:ostinato/app/practice/loop/practice_loop_screen.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_lesson_reader_screen.dart';
import 'package:ostinato/app/retention/weekly_goal.dart';
import 'package:ostinato/app/retention/weekly_goal_card.dart';
import 'package:ostinato/app/retention/weekly_goal_store.dart';
import 'package:ostinato/app/test_flow/test_flow_screen.dart';
import 'package:ostinato/app/test_flow/test_flow_store.dart';
import 'package:ostinato/app/voice/voice_session.dart' show VoiceOutcome;

import 'support/practice_host.dart';
import 'support/pump_until.dart';

const _user = '11111111-1111-4111-8111-111111111111';
const _channel = MethodChannel('plugins.flutter.io/path_provider');

V1Lesson _lesson(String id) => V1Lesson.fromJson(
  jsonDecode(
    File('content/v1/${id.split('-').first}/$id.json').readAsStringSync(),
  ),
);

final class _Checks implements V1LessonChecks {
  _Checks({this.fails = false});
  bool fails;
  @override
  Future<Map<String, V1LessonCheck>> load() async => {};
  @override
  Future<V1LessonCheck> record(
    String lessonId,
    V1CheckEvidence evidence, {
    DateTime? at,
  }) async => fails
      ? throw const FileSystemException('full')
      : V1LessonCheck(
          lessonId: lessonId,
          evidence: evidence,
          at: DateTime.utc(2026, 12, 23),
        );
}

final class _Flow implements TestFlowProgress {
  final parts = <int, TestSectionResult>{};
  @override
  Future<Map<int, TestSectionResult>> load(String lessonId) async =>
      Map.of(parts);
  @override
  Future<TestSectionResult> record(
    String lessonId,
    int index, {
    required bool passed,
    DateTime? at,
  }) async => parts[index] = TestSectionResult(
    index: index,
    passed: passed,
    at: DateTime.utc(2026, 12, 23),
  );
}

final _score = PracticeScore.parse('4/4: q q q q');
final _summary = PracticeRunSummary.of(
  score: _score,
  outcomes: const [],
  bpm: 60,
  openBpm: 60,
  targetBpm: 60,
  completed: true,
  loopUsed: false,
  waitUsed: false,
);

void main() {
  late Directory dir;
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('o2144');
    // The app's own stores, on a temporary folder.
    messenger.setMockMethodCallHandler(_channel, (_) async => dir.path);
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(_channel, null);
    dir.deleteSync(recursive: true);
  });

  File file(String name) => File('${dir.path}/accounts/$_user/$name');

  // Straight from the disk: a store would wait in the screens' queue.
  List<PracticeEntry> entries() {
    final goal = file(WeeklyGoalStore.fileName);
    if (!goal.existsSync()) return [];
    final json = jsonDecode(goal.readAsStringSync()) as Map<String, dynamic>;
    return [...WeeklyGoalData.fromJson(json).entries];
  }

  int repetitions(String lessonId) {
    final list = file(EarWeakPointsStore.fileName);
    if (!list.existsSync()) return 0;
    final json = jsonDecode(list.readAsStringSync()) as Map<String, dynamic>;
    for (final r in json['records'] as List) {
      if ((r as Map)['lessonId'] == lessonId) {
        return (r['results'] as List).length;
      }
    }
    return 0;
  }

  /// Every write of the goal file raises this once.
  int writes() => WeeklyGoalStore.revision.value;

  Matcher onlyEntry(PracticeEntryKind kind, PracticeCourse course) =>
      isA<List<PracticeEntry>>()
          .having((l) => l.length, 'length', 1)
          .having((l) => l.single.kind, 'kind', kind)
          .having((l) => l.single.course, 'course', course);

  Future<void> show(WidgetTester t, Widget home) async {
    t.view.physicalSize = const Size(900, 3000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      AccountScope(
        connection: null,
        currentUserId: _user,
        child: practiceHost(home),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> press(WidgetTester t, Key key) async {
    await t.ensureVisible(find.byKey(key));
    await t.tap(find.byKey(key));
    await t.pump();
  }

  /// Answers every question; [right] false misses each first try.
  Future<void> finishSet(WidgetTester t, {bool right = true}) async {
    final session = t.state<DrillScreenState>(find.byType(DrillScreen)).session;
    while (!session.finished) {
      final q = session.current;
      final miss = !right && !session.isReview;
      final option = miss ? (q.answer + 1) % q.options.length : q.answer;
      await press(t, Key('drill-option-$option'));
      // Tapped twice before the screen is drawn again: still one set.
      await t.ensureVisible(find.byKey(const Key('drill-next')));
      await t.tap(find.byKey(const Key('drill-next')));
      await press(t, const Key('drill-next'));
    }
  }

  Future<void> written(WidgetTester t, int before) =>
      pumpUntilTrue(t, () => writes() > before, 'the weekly goal is written');

  /// Real time for a write that must not come.
  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 20; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await t.pump();
    }
  }

  test('each lesson course has its weekly course', () {
    expect(
      ['gtr', 'ear', 'pno', 'voc', 'x'].map(PracticeCourse.forLessonCourse),
      [
        PracticeCourse.guitar,
        PracticeCourse.ear,
        PracticeCourse.piano,
        PracticeCourse.voice,
        PracticeCourse.other,
      ],
    );
  });

  testWidgets('an ear set, not passed: one session and one repetition row; a '
      'second set the same day adds a row, not a session', (t) async {
    final lesson = _lesson('ear-s1-m04-05');
    await show(
      t,
      DrillScreen(
        drill: lesson.practice.drill!,
        title: 'x',
        lessonId: lesson.id,
        course: 'ear',
      ),
    );
    final before = writes();
    await settle(t);
    expect(writes(), before, reason: 'nothing before the set is finished');
    await finishSet(t, right: false);
    await written(t, before);
    await pumpUntilTrue(t, () => repetitions(lesson.id) == 1, 'one row');
    expect(
      entries(),
      onlyEntry(PracticeEntryKind.lessonPractice, PracticeCourse.ear),
    );
    // Redrawn: the same set is not taken again.
    for (var i = 0; i < 3; i++) {
      t.element(find.byType(DrillScreen)).markNeedsBuild();
      await t.pump();
    }
    await settle(t);
    expect((writes(), repetitions(lesson.id)), (before + 1, 1));

    await press(t, const Key('drill-new-set'));
    await finishSet(t);
    await written(t, before + 1);
    await pumpUntilTrue(t, () => repetitions(lesson.id) == 2, 'two rows');
    expect(entries(), hasLength(1));
    final day = entries().single.day;
    final status = evaluateWeeklyGoal(
      entries: entries().toSet(),
      goalChanges: const [],
      today: day,
    );
    expect(status.practiceDays, 1);
  });

  testWidgets('a guitar lesson: the drill, then "done": one session, no '
      'repetition list', (t) async {
    final lesson = _lesson('gtr-s2-m09-02');
    final course = V1CourseCatalog([lesson]);
    await show(
      t,
      V1LessonReaderScreen(
        lesson: course.lesson(lesson.id)!,
        checks: _Checks(),
      ),
    );
    final before = writes();
    await press(t, const Key('v1-reader-drill'));
    await t.pumpAndSettle();
    await finishSet(t);
    await written(t, before);
    await press(t, const Key('drill-back'));
    await t.pumpAndSettle();
    await settle(t);
    expect(writes(), before + 1, reason: 'the pass itself adds nothing');
    expect(
      entries(),
      onlyEntry(PracticeEntryKind.lessonPractice, PracticeCourse.guitar),
    );
    expect(file(EarWeakPointsStore.fileName).existsSync(), isFalse);
  });

  testWidgets('the questions of a clapping lesson count, and an open weekly '
      'card shows it at once', (t) async {
    final lesson = _lesson('ear-s1-m04-05');
    await show(
      t,
      Scaffold(
        body: Column(
          children: [
            const WeeklyGoalCard(),
            PracticeDrillButton(drill: lesson.practice.drill!, lesson: lesson),
          ],
        ),
      ),
    );
    final progress = find.byKey(const Key('weekly-goal-progress'));
    String shown() => t.widget<Text>(progress).data!;
    await pumpUntilTrue(t, () => progress.evaluate().isNotEmpty, 'the card');
    expect(shown(), startsWith('0'));
    final before = writes();
    await press(t, const Key('practice-drill'));
    await t.pumpAndSettle();
    await finishSet(t);
    await written(t, before);
    await press(t, const Key('drill-back'));
    await t.pumpAndSettle();
    await pumpUntilTrue(t, () => shown().startsWith('1'), 'the card counts');
  });

  testWidgets('a sung lesson, ticked as done, is practice in the app', (
    t,
  ) async {
    final lesson = _lesson('voc-s1-m04-01');
    await show(
      t,
      V1LessonReaderScreen(
        lesson: V1CourseCatalog([lesson], course: 'voc').lesson(lesson.id)!,
        checks: _Checks(),
        voiceScreen: (_, _) async => VoiceOutcome.sung,
      ),
    );
    final before = writes();
    await press(t, const Key('v1-reader-voice'));
    await t.pumpAndSettle();
    for (var i = 0; ; i++) {
      final box = find.byKey(Key('v1-reader-check-$i'));
      if (box.evaluate().isEmpty) break;
      await press(t, Key('v1-reader-check-$i'));
    }
    await press(t, const Key('v1-reader-mark-done'));
    await written(t, before);
    expect(
      entries(),
      onlyEntry(PracticeEntryKind.lessonPractice, PracticeCourse.voice),
    );
  });

  testWidgets('"done" in a lesson counts once it is saved, not before', (
    t,
  ) async {
    final lesson = _lesson('gtr-s2-m08-09');
    expect(
      V1CourseCatalog.classify(lesson).$1,
      V1LessonAvailability.selfCheckLesson,
    );
    final checks = _Checks(fails: true);
    await show(
      t,
      V1LessonReaderScreen(
        lesson: V1CourseCatalog([lesson]).lesson(lesson.id)!,
        checks: checks,
      ),
    );
    final before = writes();
    for (var i = 0; ; i++) {
      final box = find.byKey(Key('v1-reader-check-$i'));
      if (box.evaluate().isEmpty) break;
      await press(t, Key('v1-reader-check-$i'));
    }
    await press(t, const Key('v1-reader-mark-done'));
    await settle(t);
    expect(writes(), before);
    expect(entries(), isEmpty);
    checks.fails = false;
    await press(t, const Key('v1-reader-mark-done'));
    await written(t, before);
    expect(
      entries(),
      onlyEntry(PracticeEntryKind.offApp, PracticeCourse.guitar),
    );
    // A tick is the learner's own mark, and the card says so.
    expect(
      evaluateWeeklyGoal(
        entries: entries().toSet(),
        goalChanges: const [],
        today: entries().single.day,
      ).ownMarkDays,
      1,
    );
  });

  group('a test, part by part', () {
    final lesson = _lesson('ear-s2-test');
    final sections = lesson.practice.sections;
    int first(V1SectionKind kind) => sections.indexWhere((s) => s.kind == kind);

    Future<void> openPart(WidgetTester t, V1SectionKind kind) async {
      await show(
        t,
        TestFlowScreen(lesson: lesson, store: _Flow(), checks: _Checks()),
      );
      final part = find.byKey(Key('test-flow-part-${first(kind)}'));
      await t.ensureVisible(part);
      await t.tap(part);
      await t.pump();
      await t.pump(const Duration(seconds: 1));
    }

    testWidgets('a set of questions: a session, no repetition row', (t) async {
      final before = writes();
      await openPart(t, V1SectionKind.drill);
      await finishSet(t);
      await written(t, before);
      expect(
        entries(),
        onlyEntry(PracticeEntryKind.lessonPractice, PracticeCourse.ear),
      );
      expect(file(EarWeakPointsStore.fileName).existsSync(), isFalse);
    });

    testWidgets('clapping: a measured session by the 60 second rule', (
      t,
    ) async {
      await openPart(t, V1SectionKind.clap);
      final loop = t.widget<PracticeLoopScreen>(
        find.byType(PracticeLoopScreen),
      );
      final before = writes();
      void finished(int seconds) => loop.onSessionFinished!(
        PracticeSessionFinished(
          lessonId: lesson.id,
          course: 'ear',
          activeDuration: Duration(seconds: seconds),
          heardEvents: 8,
          summary: _summary,
        ),
      );
      finished(59);
      await settle(t);
      expect(writes(), before);
      expect(entries(), isEmpty);
      finished(60);
      await written(t, before);
      expect(
        entries(),
        onlyEntry(PracticeEntryKind.measuredSession, PracticeCourse.ear),
      );
      await settle(t);
      expect(writes(), before + 1, reason: 'the 59 seconds came to nothing');
    });

    testWidgets('a singing part ticked as done; not when it is left', (
      t,
    ) async {
      final before = writes();
      await openPart(t, V1SectionKind.selfCheck);
      await t.pageBack();
      await t.pumpAndSettle();
      await settle(t);
      expect(writes(), before);
      await openPart(t, V1SectionKind.selfCheck);
      for (var i = 0; ; i++) {
        if (find.byKey(Key('test-flow-self-$i')).evaluate().isEmpty) break;
        await press(t, Key('test-flow-self-$i'));
      }
      await press(t, const Key('test-flow-self-done'));
      await written(t, before);
      expect(
        entries(),
        onlyEntry(PracticeEntryKind.offApp, PracticeCourse.ear),
      );
    });
  });
}
