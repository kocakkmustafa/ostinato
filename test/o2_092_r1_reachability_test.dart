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
  if (sections.any((s) => s.required) &&
      sections.every((s) => s.drill == null || supportsDrill(s.drill!))) {
    return V1CheckEvidence.testPass;
  }
  if (l.drillReady) return V1CheckEvidence.drillPass;
  return V1CheckEvidence.selfReport;
}

/// A held checkpoint this build can check on screen (test flow or drill). A
/// test in parts the learner checks alone is none (O2-116 P3). Said here by the
/// lesson file, not by [V1CourseLesson.passable], which these tests check.
bool _checkable(V1CourseLesson l) =>
    l.availability == V1LessonAvailability.held &&
    (l.lesson.practice.sections.any((s) => s.required) || l.drillReady);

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
  for (final course in ['gtr', 'ear', 'voc', 'pno']) {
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

    test('$course: self-reports alone open units, but never as measured', () {
      final state = _playThrough(
        catalog,
        evidence: (l) => l.selfReportable && !_checkable(l)
            ? V1CheckEvidence.selfReport
            : _best(l),
      );
      expect(_locked(state), isEmpty);
      final held = catalog.lessons.where(
        (l) => l.availability == V1LessonAvailability.held && !_checkable(l),
      );
      // Every held ear lesson can be checked on screen; guitar has none that can.
      if (course == 'gtr') expect(held, isNotEmpty);
      for (final l in held) {
        expect(state.checks[l.id]!.measured, isFalse, reason: l.id);
        expect(state.gateClear(l), V1GateClear.selfReported, reason: l.id);
        expect(
          state.status(l),
          V1LessonStatus.heldSelfReported,
          reason: '${l.id}: never passed, never a passed level test',
        );
        expect(state.hasHeldSelfReport(catalog.unitOf(l.id)), isTrue);
      }
      for (final u in catalog.units) {
        final measured = u.requiredGateIds.every((id) {
          final gate = catalog.lesson(id)!;
          // O2-096: a test answered on screen only is not a measured pass.
          return !gate.selfReportable || gate.requiredParts.measured > 0;
        });
        expect(
          state.units[u.id],
          measured ? V1UnitOpen.open : V1UnitOpen.openNotMeasured,
          reason: u.id,
        );
      }
    });

    test('$course: a held gate nobody practised opens nothing', () {
      for (final u in catalog.units) {
        final held = [
          for (final id in u.requiredGateIds)
            if (catalog.lesson(id)!.availability == V1LessonAvailability.held)
              id,
        ];
        if (held.isEmpty) continue;
        final others = {
          for (final id in u.requiredGateIds)
            if (!held.contains(id)) id: _passed(id),
        };
        final state = V1CourseState(catalog, others, const {});
        expect(state.units[u.id], V1UnitOpen.locked, reason: u.id);
      }
    });

    test('$course: earlier progress stays open, with or without the gate', () {
      for (final u in catalog.units) {
        if (u.requiredGateIds.isEmpty) continue;
        final id = u.lessons.first.id;
        final selfDone = {id: _check(id, V1CheckEvidence.selfReport)};
        for (final (records, checks) in [
          ({id: _passed(id)}, const <String, V1LessonCheck>{}),
          (const <String, V1PracticeRecord>{}, selfDone),
        ]) {
          expect(
            V1CourseState(catalog, records, checks).units[u.id],
            V1UnitOpen.openEarlierProgress,
            reason: u.id,
          );
          final withGates = V1CourseState(catalog, records, {
            ...checks,
            for (final g in u.requiredGateIds)
              g: _check(g, V1CheckEvidence.selfReport),
          });
          expect(withGates.isOpen(id), isTrue, reason: u.id);
        }
      }
    });
  }

  test('a checkpoint this build can measure still needs its pass', () {
    var flows = 0, drills = 0;
    for (final course in ['gtr', 'ear', 'voc', 'pno']) {
      final catalog = _course(course);
      for (final u in catalog.units) {
        for (final id in u.requiredGateIds) {
          final gate = catalog.lesson(id)!;
          if (!_checkable(gate)) continue;
          gate.hasTestFlow ? flows++ : drills++;
          V1UnitOpen open(V1CheckEvidence e) => V1CourseState(
            catalog,
            {
              for (final other in u.requiredGateIds)
                if (other != id) other: _passed(other),
            },
            {id: _check(id, e)},
          ).units[u.id]!;
          expect(
            open(V1CheckEvidence.selfReport),
            V1UnitOpen.locked,
            reason: '$id: ticking the checklist opens nothing',
          );
          // A passed test with a clapped part is measured; one answered on
          // screen, or a passed drill, opens its unit as "not measured".
          expect(
            open(_best(gate)!),
            gate.requiredParts.measured > 0
                ? V1UnitOpen.open
                : V1UnitOpen.openNotMeasured,
            reason: id,
          );
        }
      }
    }
    expect(flows, isPositive);
    expect(drills, isPositive);
  });
}
