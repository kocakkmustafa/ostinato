// O2-096: guitar lessons 2 and 3 (and every other camera lesson) explained
// where to put the phone while this build does not run the camera part. The
// page now fits the build: with the camera part closed nothing on it speaks of
// the camera or the phone, except the one line that says the check is not here.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/practice/camera/camera_lesson.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_lesson_reader_screen.dart';

import 'support/practice_host.dart';

final class _NoChecks implements V1LessonChecks {
  @override
  Future<Map<String, V1LessonCheck>> load() async => const {};

  @override
  Future<V1LessonCheck> record(
    String lessonId,
    V1CheckEvidence evidence, {
    DateTime? at,
  }) async => throw UnimplementedError();
}

final _device = {
  'en': RegExp(r'camera|phone|in view', caseSensitive: false),
  'tr': RegExp(r'kamera|telefon', caseSensitive: false),
};

void main() {
  final lessons = <V1CourseLesson>[];
  setUpAll(() async {
    for (final course in ['gtr', 'pno', 'voc']) {
      // From the files: piano and voice are written but not bundled yet.
      final c = V1CourseCatalog([
        for (final f in Directory('content/v1/$course').listSync())
          if (f is File && f.path.endsWith('.json'))
            V1Lesson.decode(f.readAsBytesSync()),
      ], course: course);
      lessons.addAll(
        c.lessons.where((l) => l.availability == V1LessonAvailability.camera),
      );
    }
  });
  setUp(() => rootBundle.evict('assets/config/posture-contract.json'));

  Future<List<String>> texts(
    WidgetTester tester,
    V1CourseLesson lesson, {
    required bool open,
    required String locale,
  }) async {
    tester.view.physicalSize = const Size(1200, 6000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      practiceHost(
        V1LessonReaderScreen(
          key: ValueKey('${lesson.id}$open$locale'),
          lesson: lesson,
          checks: _NoChecks(),
          cameraLessonsOpen: open,
        ),
        locale: locale,
      ),
    );
    await tester.pumpAndSettle();
    return [
      for (final t in tester.widgetList<Text>(find.byType(Text)))
        t.data ?? t.textSpan?.toPlainText() ?? '',
    ];
  }

  test('every camera lesson has a page without the camera', () {
    expect(
      lessons.map((l) => l.id),
      containsAll(['gtr-s1-m01-02', 'gtr-s1-m01-03']),
    );
    expect(lessons, hasLength(5));
    for (final l in lessons) {
      expect(l.lesson.practice.withoutCamera, isNotNull, reason: l.id);
    }
  });

  for (final locale in ['en', 'tr']) {
    testWidgets('$locale, camera part closed: no phone, no camera', (
      tester,
    ) async {
      for (final l in lessons) {
        final shown = await texts(tester, l, open: false, locale: locale);
        final about = [
          for (final t in shown)
            if (_device[locale]!.hasMatch(t)) t,
        ];
        expect(about, hasLength(1), reason: '${l.id}: $about');
        expect(
          about.single,
          contains(locale == 'en' ? 'not in this build' : 'bu sürümde yok'),
        );
        final task = l.lesson.practice.withoutCamera!.task;
        expect(shown, contains(locale == 'en' ? task.en : task.tr));
      }
    });

    testWidgets('$locale, camera part open: the page explains the phone', (
      tester,
    ) async {
      // Only a lesson whose camera part the build can run has an open page.
      final run = [
        for (final l in lessons)
          if (v1CameraLessons.containsKey(l.id)) l,
      ];
      expect(run, hasLength(2));
      // The others keep the page without the camera, also with the part open.
      for (final l in lessons.where((l) => !run.contains(l))) {
        final shown = await texts(tester, l, open: true, locale: locale);
        final task = l.lesson.practice.withoutCamera!.task;
        expect(
          shown,
          contains(locale == 'en' ? task.en : task.tr),
          reason: l.id,
        );
      }
      for (final l in run) {
        final shown = await texts(tester, l, open: true, locale: locale);
        for (final i in l.lesson.practice.withoutCamera!.hide) {
          final p = l.lesson.explanation[i];
          expect(
            shown.any((t) => t.contains(locale == 'en' ? p.en : p.tr)),
            isTrue,
            reason: '${l.id} $i',
          );
        }
      }
    });
  }

  test('a lesson that names a line it does not have is refused', () {
    Map<String, dynamic> raw() =>
        jsonDecode(File('content/v1/gtr/gtr-s1-m01-02.json').readAsStringSync())
            as Map<String, dynamic>;
    expect(V1Lesson.fromJson(raw()).practice.withoutCamera!.hide, [3, 4, 5]);

    final range = raw();
    range['practice']['withoutCamera']['hide'] = [3, 99];
    expect(() => V1Lesson.fromJson(range), throwsA(anything));

    final notCamera = raw();
    notCamera['practice']['measurement'] = ['Ö'];
    expect(() => V1Lesson.fromJson(notCamera), throwsA(anything));
  });
}
