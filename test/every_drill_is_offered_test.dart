// Every drill written in a lesson of the four courses is asked by this build,
// and the learner can start it: on the lesson page, in the practice loop or as
// a part of a test. Nine piano lessons once named questions nobody asked; the
// content check knows the names of the sets, not what the app can ask.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart'
    show ExternalLibrary;
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/drill/drill_generator.dart';
import 'package:ostinato/app/drill/rust_drills.dart';
import 'package:ostinato/app/practice/loop/practice_loop_controller_factory.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_lesson_reader_screen.dart';
import 'package:ostinato/app/voice/voice_drill.dart';
import 'package:ostinato/src/rust/frb_generated.dart';

import 'support/practice_host.dart';
import 'support/rust_host_library.dart';

/// The only drill that never finishes its lesson: one part of a held test.
const _partOfATest = {'gtr-s1-test'};

/// The only drill that is half of a camera lesson.
const _besideTheCamera = {'gtr-s1-m01-03'};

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

/// How many `drill` blocks [json] holds, wherever they are.
int _blocks(Object? json) => switch (json) {
  final Map<String, dynamic> m => m.entries.fold(
    0,
    (n, e) => n + (e.key == 'drill' && e.value is Map ? 1 : _blocks(e.value)),
  ),
  final List<dynamic> l => l.fold(0, (n, x) => n + _blocks(x)),
  _ => 0,
};

Map<String, dynamic> _raw(String course, String id) =>
    jsonDecode(File('content/v1/$course/$id.json').readAsStringSync())
        as Map<String, dynamic>;

void main() {
  final lessons = [
    for (final course in const ['gtr', 'ear', 'pno', 'voc'])
      ...V1CourseCatalog([
        for (final f in Directory('content/v1/$course').listSync())
          if (f is File && f.path.endsWith('.json'))
            V1Lesson.fromJson(jsonDecode(f.readAsStringSync())),
      ], course: course).lessons,
  ];
  bool inParts(V1CourseLesson l) =>
      l.lesson.practice.sections.any((part) => part.drill != null);
  final withDrill = [
    for (final l in lessons)
      if (l.lesson.practice.anyDrill != null || inParts(l)) l,
  ];

  setUpAll(() async {
    await RustLib.init(
      externalLibrary: ExternalLibrary.open(
        rustHostLibraryPath('ostinato_native'),
      ),
    );
    RustDrills.shared = RustDrills();
    await RustDrills.shared.load();
  });
  tearDownAll(() {
    RustDrills.shared = RustDrills();
    RustLib.dispose();
  });

  test('no drill block of a lesson is outside this check', () {
    expect(lessons.length, greaterThan(700));
    expect(withDrill.length, greaterThan(100));
    for (final l in lessons) {
      final p = l.lesson.practice;
      expect(
        [
          p.drill,
          p.alternative?.drill,
          for (final part in p.sections) part.drill,
        ].nonNulls.length,
        _blocks(_raw(l.lesson.course, l.id)),
        reason: l.id,
      );
      // [V1Practice.anyDrill] shows one of the two.
      expect(
        p.drill != null && p.alternative?.drill != null,
        isFalse,
        reason: l.id,
      );
    }
  });

  test('every drill gives its questions, also inside a test', () async {
    /// The questions as the drill screen gets them.
    int? asked(V1Drill d) => isRustDrill(d)
        ? RustDrills.shared
              .questions(d, seed: 7)
              ?.fold<int>(
                0,
                (n, q) => n + (q.order.isEmpty ? 1 : q.order.length),
              )
        : supportsDrill(d)
        ? generateDrill(d, seed: 7).length
        : null;

    final unasked = <String>[];
    for (final l in lessons) {
      final p = l.lesson.practice;
      if (p.anyDrill case final drill?) {
        final n = l.lesson.course == 'voc'
            ? (await const RustVoiceDrill().round(drill, 7)).length
            : asked(drill);
        if (n != drill.count) unasked.add('${l.id}: $n of ${drill.count}');
      }
      for (final part in p.sections) {
        if (part.drill case final drill?) {
          final n = asked(drill);
          if (n != drill.count) {
            unasked.add('${l.id} ${part.title.en}: $n of ${drill.count}');
          }
        }
      }
    }
    expect(unasked, isEmpty);
  });

  test('the drills that do not finish their lesson are these two', () {
    expect({
      for (final l in lessons)
        for (final d in [
          l.lesson.practice.anyDrill,
          for (final part in l.lesson.practice.sections) part.drill,
        ].nonNulls)
          if (isPartDrill(d)) l.id,
    }, _partOfATest);
    expect({
      for (final l in withDrill)
        if (l.availability == V1LessonAvailability.camera) l.id,
    }, _besideTheCamera);
  });

  testWidgets('every drill can be started', (tester) async {
    tester.view.physicalSize = const Size(800, 6000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final notOffered = <String>[];
    for (final l in withDrill) {
      if (l.availability == V1LessonAvailability.measured) {
        // The practice loop has the button for this drill.
        if (supportedDrillOf(l.lesson) == null) notOffered.add(l.id);
        continue;
      }
      await tester.pumpWidget(
        practiceHost(
          V1LessonReaderScreen(
            key: ValueKey(l.id),
            lesson: l,
            checks: _NoChecks(),
          ),
        ),
      );
      await tester.pump();
      final start = find.byKey(
        Key(l.hasTestFlow ? 'v1-reader-test-flow' : 'v1-reader-drill'),
      );
      if (start.evaluate().isEmpty) notOffered.add(l.id);
    }
    expect(notOffered, isEmpty);
  });
}
