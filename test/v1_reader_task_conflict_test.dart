// YENİ-14: a lesson whose drill this build cannot generate showed the banner
// "no on-screen exercise" next to a task that says "Answer 8 questions on the
// screen". The task section is hidden for drill-only (measurement all D)
// lessons whose drill is closed; every other lesson keeps it.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/drill/drill_generator.dart';
import 'package:ostinato/app/piano/piano_copy.dart';
import 'package:ostinato/app/piano/piano_task.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_course_copy.dart';
import 'package:ostinato/app/practice/loop/v1_lesson_reader_screen.dart';

import 'support/localized_widget_ready.dart';

const _closedNote =
    'The on-screen questions in this task are not available in this version. '
    'Do the rest of the task.';

final class _NoChecks implements V1LessonChecks {
  @override
  Future<Map<String, V1LessonCheck>> load() async => const {};
  @override
  Future<V1LessonCheck> record(
    String lessonId,
    V1CheckEvidence evidence, {
    DateTime? at,
  }) async => V1LessonCheck(
    lessonId: lessonId,
    evidence: evidence,
    at: at ?? DateTime.utc(2026, 12, 11),
  );
}

List<V1CourseLesson> _all() {
  final lessons = [
    for (final f in Directory('content/v1').listSync(recursive: true))
      if (f is File && f.path.endsWith('.json'))
        V1Lesson.fromJson(jsonDecode(f.readAsStringSync())),
  ];
  return [
    for (final c in const ['gtr', 'ear', 'pno', 'voc'])
      ...V1CourseCatalog(lessons, course: c).lessons,
  ];
}

/// The lesson with questions no build can ask. The content has no such drill
/// any more, but a newer lesson file can still meet an older app.
V1CourseLesson _withUnknownDrill(V1CourseLesson l) {
  final raw =
      jsonDecode(
            File(
              'content/v1/${l.lesson.course}/${l.id}.json',
            ).readAsStringSync(),
          )
          as Map<String, dynamic>;
  ((raw['practice'] as Map)['drill'] as Map)['params'] = {'set': 'not_made'};
  final lesson = V1Lesson.fromJson(raw);
  final (availability, reason) = V1CourseCatalog.classify(lesson);
  return V1CourseLesson(
    lesson: lesson,
    availability: availability,
    reason: reason,
    unitId: l.unitId,
  );
}

/// The nine piano lessons that were closed until their drills were made.
const _onceClosedOnlyD = ['pno-s2-m06-11', 'pno-s3-m12-01', 'pno-s3-m13-01'];
const _onceClosedMixed = [
  'pno-s1-m01-03', 'pno-s1-m01-05', 'pno-s1-m01-07', 'pno-s1-m04-07', //
  'pno-s2-m08-10', 'pno-s3-m12-05',
];

bool _onlyD(V1CourseLesson l) =>
    l.lesson.practice.measurement.every((c) => c == 'D');
bool _closedDrill(V1CourseLesson l) =>
    l.availability == V1LessonAvailability.drillSoon && !l.drillReady;

/// Open without the Rust library, which this test does not load (O2-143).
bool _dartDrill(V1CourseLesson l) =>
    l.drillReady && supportsDrill(l.lesson.practice.anyDrill!);

Future<void> _open(WidgetTester tester, V1CourseLesson lesson) async {
  tester.view.physicalSize = const Size(800, 4000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('en'),
      supportedLocales: appSupportedLocales,
      localizationsDelegates: appLocalizationsDelegates,
      home: V1LessonReaderScreen(
        key: ValueKey(lesson.id),
        lesson: lesson,
        checks: _NoChecks(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

String _banner(WidgetTester tester) => tester
    .widget<Text>(
      find
          .descendant(
            of: find.byKey(const Key('v1-reader-banner')),
            matching: find.byType(Text),
          )
          .first,
    )
    .data!;

void main() {
  setUpAll(prepareRootTranslations);
  final all = _all();

  List<V1CourseLesson> closed(List<String> ids) => [
    for (final id in ids) _withUnknownDrill(all.firstWhere((l) => l.id == id)),
  ];
  final onlyDClosed = closed(_onceClosedOnlyD);
  final mixedClosed = closed(_onceClosedMixed);

  testWidgets('closed drill, D-only: no screen-question task, banner shown', (
    tester,
  ) async {
    final lesson = onlyDClosed.first;
    await _open(tester, lesson);
    expect(find.textContaining('Answer 8 questions'), findsNothing);
    expect(find.text(V1CourseCopy.readerTask.$1), findsNothing);
    expect(_banner(tester), V1CourseCopy.bannerDrill.$1);
  });

  testWidgets('open drill, D-only: task text stays', (tester) async {
    final lesson = all.firstWhere((l) => _dartDrill(l) && _onlyD(l));
    await _open(tester, lesson);
    expect(find.text(V1CourseCopy.readerTask.$1), findsOneWidget);
    expect(find.text(lesson.lesson.practice.task.en), findsOneWidget);
  });

  testWidgets('measurement beyond D: task text stays', (tester) async {
    final lesson = all.firstWhere(
      (l) => !_onlyD(l) && l.lesson.practice.measurement.contains('D'),
      orElse: () => all.firstWhere((l) => !_onlyD(l)),
    );
    await _open(tester, lesson);
    expect(find.text(V1CourseCopy.readerTask.$1), findsOneWidget);
    // A camera lesson shows its task without the camera (O2-096).
    final practice = lesson.lesson.practice;
    final task = practice.withoutCamera?.task ?? practice.task;
    expect(find.text(task.en), findsOneWidget);
  });

  // O2-158: the questions of these voice lessons exist now, so they left the
  // two sets above (13 and 13 before). Their task, with the number of its
  // questions, is what the screen asks.
  const opened = {
    'voc-s1-m01-01': 'Answer 8 situation questions.',
    'voc-s1-m01-07': 'Answer 5 questions.',
    'voc-s2-m06-01': 'Six questions.',
    'voc-s3-m11-01': 'Answer 5 questions.',
    'voc-s4-m15-01': 'Answer 8 questions.',
    'voc-s4-m17-01': 'Answer 5 questions.',
    'voc-s2-m08-06': 'Part 1: 8 questions.',
    'voc-s2-m09-10': 'answer 5 map questions on screen.',
    'voc-s3-m11-11': 'Part 1: answer 5 questions.',
    'voc-s3-m12-07': 'Part 1: 4 questions.',
    'voc-s3-m13-09': 'Part 1: 4 questions.',
    'voc-s4-m19-01': 'Part 1: answer 5 questions.',
  };
  const counts = {'Six': 6, '8': 8, '5': 5, '4': 4};

  test('no lesson has a closed drill; the nine here are made closed', () {
    // 3 D-only and 6 mixed piano lessons were closed before their sets came.
    expect([
      for (final l in all)
        if (_closedDrill(l) && l.lesson.practice.anyDrill != null) l.id,
    ], isEmpty);
    for (final l in onlyDClosed) {
      expect((_closedDrill(l), _onlyD(l)), (true, true), reason: l.id);
    }
    for (final l in mixedClosed) {
      expect((_closedDrill(l), _onlyD(l)), (true, false), reason: l.id);
      expect(l.lesson.practice.measurement, contains('D'), reason: l.id);
    }
  });

  testWidgets('the 12 opened voice lessons: task shown, its number is right, '
      'no closed-drill note', (tester) async {
    for (final MapEntry(key: id, value: says) in opened.entries) {
      final lesson = all.firstWhere((l) => l.id == id);
      expect(lesson.drillReady, isTrue, reason: id);
      final practice = lesson.lesson.practice;
      expect(practice.task.en, contains(says), reason: id);
      final number = RegExp(r'Six|(?<!Part )\b[458]\b').firstMatch(says)![0]!;
      expect(practice.anyDrill!.count, counts[number], reason: id);
      await _open(tester, lesson);
      expect(find.text(practice.task.en), findsOneWidget, reason: id);
      expect(find.text(_closedNote), findsNothing, reason: id);
      expect(_banner(tester), isNot(V1CourseCopy.bannerDrill.$1), reason: id);
    }
  });

  testWidgets(
    'all 3 closed-drill D-only lessons: no task, no task self-check',
    (tester) async {
      for (final lesson in onlyDClosed) {
        await _open(tester, lesson);
        final reason = lesson.id;
        expect(
          find.text(V1CourseCopy.readerTask.$1),
          findsNothing,
          reason: reason,
        );
        expect(
          find.text(lesson.lesson.practice.task.en),
          findsNothing,
          reason: reason,
        );
        expect(_banner(tester), V1CourseCopy.bannerDrill.$1, reason: reason);
        // The self-check must not refer to a task that is not shown.
        expect(
          find.text(V1CourseCopy.genericTaskDone.$1),
          findsNothing,
          reason: reason,
        );
        expect(
          find.text(V1CourseCopy.earTaskDone.$1),
          findsNothing,
          reason: reason,
        );
      }
    },
  );

  testWidgets('all 6 closed-drill mixed lessons: playing task kept, '
      'screen-question part flagged as unavailable', (tester) async {
    for (final lesson in mixedClosed) {
      await _open(tester, lesson);
      final reason = lesson.id;
      expect(
        find.text(V1CourseCopy.readerTask.$1),
        findsOneWidget,
        reason: reason,
      );
      expect(
        find.text(lesson.lesson.practice.task.en),
        findsOneWidget,
        reason: reason,
      );
      expect(find.text(_closedNote), findsOneWidget, reason: reason);
      expect(
        _banner(tester),
        // O2-164: its written line has a page of its own.
        PianoTask.of(lesson.lesson) != null
            ? PianoCopy.banner.$1
            : V1CourseCopy.bannerDrill.$1,
        reason: reason,
      );
    }
  });

  testWidgets('open-drill mixed lesson: no closed-drill note', (tester) async {
    final lesson = all.firstWhere(
      (l) =>
          _dartDrill(l) &&
          !_onlyD(l) &&
          l.lesson.practice.measurement.contains('D'),
    );
    await _open(tester, lesson);
    expect(find.text(_closedNote), findsNothing);
    expect(find.text(lesson.lesson.practice.task.en), findsOneWidget);
  });
}
