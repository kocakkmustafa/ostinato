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
import 'package:ostinato/app/piano/piano_copy.dart';
import 'package:ostinato/app/piano/piano_task.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_course_copy.dart';
import 'package:ostinato/app/practice/loop/v1_lesson_reader_screen.dart';
import 'package:ostinato/app/voice/voice_copy.dart';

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

bool _onlyD(V1CourseLesson l) =>
    l.lesson.practice.measurement.every((c) => c == 'D');
bool _closedDrill(V1CourseLesson l) =>
    l.availability == V1LessonAvailability.drillSoon && !l.drillReady;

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

  testWidgets('closed drill, D-only: no screen-question task, banner shown', (
    tester,
  ) async {
    final lesson = all.firstWhere((l) => l.id == 'gtr-s1-m01-09');
    expect(_closedDrill(lesson) && _onlyD(lesson), isTrue);
    await _open(tester, lesson);
    expect(find.textContaining('Answer 8 questions'), findsNothing);
    expect(find.text(V1CourseCopy.readerTask.$1), findsNothing);
    expect(_banner(tester), V1CourseCopy.bannerDrill.$1);
  });

  testWidgets('open drill, D-only: task text stays', (tester) async {
    final lesson = all.firstWhere((l) => l.drillReady && _onlyD(l));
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

  // The ids below are the lessons this fix is about; the counts are pinned so
  // that any change to the set (new lesson, drill opened) breaks the test.
  final onlyDClosed = [
    for (final l in all)
      if (_closedDrill(l) && _onlyD(l) && l.lesson.practice.anyDrill != null) l,
  ];
  final mixedClosed = [
    for (final l in all)
      if (_closedDrill(l) &&
          !_onlyD(l) &&
          l.lesson.practice.measurement.contains('D') &&
          l.lesson.practice.anyDrill != null)
        l,
  ];

  // O2-155: sung on the voice screen, so the banner speaks of that screen.
  const sung = {
    'voc-s2-m08-06',
    'voc-s2-m09-10',
    'voc-s3-m12-07',
    'voc-s3-m13-09',
  };

  test('closed-drill lesson sets are pinned (13 D-only, 13 mixed)', () {
    expect(onlyDClosed, hasLength(13));
    expect(mixedClosed, hasLength(13));
    expect(mixedClosed.map((l) => l.id), containsAll(sung));
  });

  testWidgets(
    'all 13 closed-drill D-only lessons: no task, no task self-check',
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

  testWidgets('all 13 closed-drill mixed lessons: playing task kept, '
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
        sung.contains(lesson.id)
            ? VoiceCopy.banner.$1
            // O2-164: its written line has a page of its own.
            : PianoTask.of(lesson.lesson) != null
            ? PianoCopy.banner.$1
            : V1CourseCopy.bannerDrill.$1,
        reason: reason,
      );
    }
  });

  testWidgets('open-drill mixed lesson: no closed-drill note', (tester) async {
    final lesson = all.firstWhere(
      (l) =>
          l.drillReady &&
          !_onlyD(l) &&
          l.lesson.practice.measurement.contains('D'),
    );
    await _open(tester, lesson);
    expect(find.text(_closedNote), findsNothing);
    expect(find.text(lesson.lesson.practice.task.en), findsOneWidget);
  });
}
