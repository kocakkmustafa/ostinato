import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/programme/level_view.dart';
import 'package:ostinato/app/programme/placement.dart';
import 'package:ostinato/app/programme/review.dart';
import 'package:ostinato/app/retention/weekly_goal.dart';

final _catalog = V1CourseCatalog([
  for (final f in Directory('content/v1/gtr').listSync().whereType<File>())
    if (f.path.endsWith('.json')) V1Lesson.decode(f.readAsBytesSync()),
]);

final _at = DateTime.utc(2027, 1, 1, 12);

V1LessonCheck _check(String id, V1CheckEvidence e, [DateTime? at]) =>
    V1LessonCheck(lessonId: id, evidence: e, at: at ?? _at);

V1CourseState _state({
  Map<String, V1PracticeRecord> records = const {},
  List<V1LessonCheck> checks = const [],
}) => V1CourseState(_catalog, records, {for (final c in checks) c.lessonId: c});

LocalDay _dayOf(DateTime at) => LocalDay(at.year, at.month, at.day);

void main() {
  group('level view', () {
    test('a fresh learner has every test and no level', () {
      final view = levelView(_state());
      expect(view.levels.map((l) => l.level), [1, 2, 3, 4]);
      expect(view.levels.last.tests.map((t) => t.track), ['a', 'b']);
      expect(view.reached, 0);
    });

    test('a measured pass reaches a level, an own report does not', () {
      final view = levelView(
        _state(
          records: {
            'gtr-s1-test': V1PracticeRecord(
              lessonId: 'gtr-s1-test',
              passedAt: _at,
            ),
          },
          checks: [_check('gtr-s2-test', V1CheckEvidence.selfReport)],
        ),
      );
      expect(view.levels[0].evidence, LevelEvidence.measured);
      expect(view.levels[1].evidence, LevelEvidence.selfReported);
      expect(view.reached, 1);
    });

    test('one track is enough for its level, not for the levels below', () {
      final view = levelView(
        _state(checks: [_check('gtr-s4-test-b', V1CheckEvidence.testPass)]),
      );
      expect(view.levels[3].evidence, LevelEvidence.answered);
      expect(view.reached, 0);
    });
  });

  test('a level test drill stored by an older app is an own report', () {
    final courses = [
      for (final d in Directory('content/v1').listSync().whereType<Directory>())
        d.uri.pathSegments.lastWhere((s) => s.isNotEmpty),
    ]..sort();
    final tested = <String>[];
    for (final course in courses) {
      final catalog = V1CourseCatalog([
        for (final f in Directory(
          'content/v1/$course',
        ).listSync().whereType<File>())
          if (f.path.endsWith('.json')) V1Lesson.decode(f.readAsBytesSync()),
      ], course: course);
      final tests = [
        for (final u in catalog.units)
          if (u.isTest) u.gate.id,
      ];
      if (tests.isEmpty) continue;
      tested.add(course);
      // No criteria version: how the older app stored it.
      final view = levelView(
        V1CourseState(catalog, const {}, {
          for (final id in tests) id: _check(id, V1CheckEvidence.drillPass),
        }),
      );
      for (final t in view.levels.expand((l) => l.tests)) {
        expect(t.evidence, LevelEvidence.selfReported, reason: t.testId);
      }
      expect(view.reached, 0, reason: course);
      expect(provenOutcomes(view), isEmpty, reason: course);
    }
    expect(tested, containsAll(['ear', 'gtr']));
  });

  group('review', () {
    const a = 'gtr-s1-m01-01', b = 'gtr-s1-m01-02', c = 'gtr-s1-m01-03';

    List<String> due(
      List<V1LessonCheck> checks, {
      LocalDay? today,
      Map<String, LocalDay> reviewedOn = const {},
      int limit = 5,
    }) => reviewDue(
      state: _state(checks: checks),
      today: today ?? LocalDay(2027, 1, 20),
      dayOf: _dayOf,
      reviewedOn: reviewedOn,
      limit: limit,
    );

    V1LessonCheck done(String id, int day) => _check(
      id,
      // Tuner lessons are finished by the tuner, the others by the tick.
      _catalog.lesson(id)!.availability == V1LessonAvailability.tuner
          ? V1CheckEvidence.tunerCheck
          : V1CheckEvidence.selfReport,
      DateTime.utc(2027, 1, day, 12),
    );

    test('only finished lessons, longest ago first, up to the limit', () {
      final checks = [done(a, 5), done(b, 2), done(c, 5)];
      final result = due(checks);
      expect(result, [b, a, c]);
      expect(due(checks, limit: 1), [b]);
      expect(due(const []), isEmpty);
    });

    test('due after seven days, and a later review puts it back', () {
      final checks = [done(b, 10)];
      expect(due(checks, today: LocalDay(2027, 1, 16)), isEmpty);
      expect(due(checks, today: LocalDay(2027, 1, 17)), [b]);
      expect(due(checks, reviewedOn: {b: LocalDay(2027, 1, 18)}), isEmpty);
    });

    test('level tests are not review material', () {
      expect(due([_check('gtr-s1-test', V1CheckEvidence.testPass)]), isEmpty);
    });
  });
}
