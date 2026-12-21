// O2-092-R1: a new learner must be able to reach every unit of a course that
// this build opens. Computed from the bundled lessons and the real unlock code
// (V1CourseCatalog + V1CourseState): no unit list and no count is typed here.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/drill/drill_generator.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';

final DateTime _at = DateTime.utc(2026, 12, 22);

V1CourseCatalog _course(String course) => V1CourseCatalog([
  for (final f in Directory('content/v1/$course').listSync())
    if (f is File && f.path.endsWith('.json'))
      V1Lesson.fromJson(jsonDecode(f.readAsStringSync())),
], course: course);

V1PracticeRecord _passed(String id) =>
    V1PracticeRecord(lessonId: id, runs: 1, passedAt: _at, passedBpm: 50);

V1LessonCheck _check(String id, V1CheckEvidence evidence) =>
    V1LessonCheck(lessonId: id, evidence: evidence, at: _at);

/// The strongest evidence the lesson screens of this build can record for [l]
/// (`V1LessonReaderScreen`, the practice loop): null = the practice loop's
/// measured pass.
V1CheckEvidence? _best(V1CourseLesson l) {
  final sections = l.lesson.practice.sections;
  if (l.availability == V1LessonAvailability.measured) return null;
  if (l.availability == V1LessonAvailability.tuner) {
    return V1CheckEvidence.tunerCheck;
  }
  if (sections.isNotEmpty &&
      sections.every((s) => s.drill == null || supportsDrill(s.drill!))) {
    return V1CheckEvidence.testPass;
  }
  if (l.drillReady) return V1CheckEvidence.drillPass;
  return V1CheckEvidence.selfReport;
}

/// Starts from an empty install and finishes every open lesson until nothing
/// new opens.
V1CourseState _playThrough(
  V1CourseCatalog catalog, {
  V1CheckEvidence? Function(V1CourseLesson) evidence = _best,
}) {
  final records = <String, V1PracticeRecord>{};
  final checks = <String, V1LessonCheck>{};
  while (true) {
    final state = V1CourseState(catalog, records, checks);
    final todo = [
      for (final l in catalog.lessons)
        if (state.isOpen(l.id) &&
            !records.containsKey(l.id) &&
            !checks.containsKey(l.id))
          l,
    ];
    if (todo.isEmpty) return state;
    for (final l in todo) {
      final e = evidence(l);
      if (e == null) {
        records[l.id] = _passed(l.id);
      } else {
        checks[l.id] = _check(l.id, e);
      }
    }
  }
}

List<String> _locked(V1CourseState s) => [
  for (final u in s.catalog.units)
    if (s.units[u.id] == V1UnitOpen.locked)
      '${u.id} (needs ${u.requiredGateIds.join(', ')})',
];

void main() {
  for (final course in ['gtr', 'ear']) {
    final catalog = _course(course);

    test('$course: every unit is reachable by a new learner', () {
      expect(catalog.units, isNotEmpty);
      final fresh = V1CourseState(catalog, const {}, const {});
      expect(
        _locked(fresh),
        hasLength(catalog.units.length - 1),
        reason: 'a new learner starts with the first unit only',
      );
      expect(_locked(_playThrough(catalog)), isEmpty);
    });
  }
}
