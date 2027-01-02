// A lesson of a new course opens on the lesson page like any other.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_lesson_reader_screen.dart';

import 'support/practice_host.dart';
import 'support/sample_course.dart';

final class _NoChecks implements V1LessonChecks {
  @override
  Future<Map<String, V1LessonCheck>> load() async => const {};
  @override
  Future<V1LessonCheck> record(
    String lessonId,
    V1CheckEvidence evidence, {
    DateTime? at,
  }) => throw UnimplementedError();
}

void main() {
  for (final id in ['uke-s1-m00-01', 'uke-s1-test']) {
    testWidgets('$id of the sample course on the lesson page', (tester) async {
      tester.view.physicalSize = const Size(900, 12000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final lesson = V1Lesson.decode(
        utf8.encode(jsonEncode(sampleCourse('uke')[id])),
      );
      await tester.pumpWidget(
        practiceHost(
          locale: 'en',
          V1LessonReaderScreen(
            lesson: V1CourseCatalog([lesson], course: 'uke').lessons.single,
            checks: _NoChecks(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.textContaining('Sample $id'), findsWidgets);
      expect(
        find.textContaining('Hold the instrument and play each note once.'),
        findsOneWidget,
      );
    });
  }
}
