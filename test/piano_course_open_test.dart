// Opening the piano course (ORD-OSTINATO-040): the bundled lessons, the free
// level, and the pages a lesson leads to. No real piano, keyboard or phone is
// in here (O2-165).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/course_access.dart';
import 'package:ostinato/app/ostinato_release_policy.dart';
import 'package:ostinato/app/piano/lesson_sounds.dart' show kPianoTuningLesson;
import 'package:ostinato/app/piano/piano_task.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_lesson_reader_screen.dart';

import 'support/course_file_counts.dart';
import 'support/piano_rig.dart' show pianoLesson;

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
  TestWidgetsFlutterBinding.ensureInitialized();

  test('bundled: every piano lesson; only level 1 is free', () async {
    expect(ostinatoPianoAvailable, isTrue);
    expect(ostinatoOpenInstruments, contains('piano'));
    final course = await V1CourseCatalog.load(course: 'pno');
    final counts = courseFileCounts('pno');
    expect((counts.lessons, counts.tests), (157, 3));
    expect(course.lessons, hasLength(160));
    var free = 0;
    for (final l in course.lessons) {
      final open = isFreeV1Lesson(l.id, paidFeaturesAvailable: true);
      expect(open, l.id.startsWith('pno-s1-'), reason: l.id);
      if (open) free++;
    }
    // 39 lessons and the test of level 1, as the store and support texts say.
    expect(free, 40);
  });

  testWidgets('a lesson leads to the page it needs, and only to that one', (
    t,
  ) async {
    t.view.physicalSize = const Size(800, 6000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    expect(PianoTask.of(pianoLesson('pno-s1-m02-01')), isNotNull);
    for (final (id, piano, tuning) in const [
      ('pno-s1-m02-01', true, false),
      (kPianoTuningLesson, false, true),
      ('pno-s1-m01-01', false, false),
    ]) {
      await t.pumpWidget(
        MaterialApp(
          home: V1LessonReaderScreen(
            key: ValueKey(id),
            lesson: V1CourseCatalog([
              pianoLesson(id),
            ], course: 'pno').lessons.single,
            checks: _NoChecks(),
          ),
        ),
      );
      await t.pumpAndSettle();
      Matcher shown(bool yes) => yes ? findsOneWidget : findsNothing;
      expect(
        find.byKey(const Key('v1-reader-piano')),
        shown(piano),
        reason: id,
      );
      expect(
        find.byKey(const Key('v1-reader-piano-tuning')),
        shown(tuning),
        reason: id,
      );
    }
  });
}
