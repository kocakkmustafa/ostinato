// O2-146: naming an open string by ear (gtr-s1-m01-13), and the Level 1 test,
// whose part 5 asks for it but must never pass the whole test on its own.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/drill/drill_generator.dart';
import 'package:ostinato/app/drill/drill_screen.dart';
import 'package:ostinato/app/drill/drill_sound.dart';
import 'package:ostinato/app/drill/rust_drills.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_lesson_reader_screen.dart';

import 'support/practice_host.dart';

const _lessonId = 'gtr-s1-m01-13', _testId = 'gtr-s1-test';

V1Lesson _lesson(String id) => V1Lesson.fromJson(
  jsonDecode(File('content/v1/gtr/$id.json').readAsStringSync()),
);

V1CourseCatalog _course(String course) => V1CourseCatalog([
  for (final f in Directory('content/v1/$course').listSync())
    if (f is File && f.path.endsWith('.json'))
      V1Lesson.fromJson(jsonDecode(f.readAsStringSync())),
], course: course);

/// MIDI of the open strings 6 to 1 in standard tuning: E2 A2 D3 G3 B3 E4.
const _open = {'6': 40, '5': 45, '4': 50, '3': 55, '2': 59, '1': 64};

V1Drill _drill(Map<String, Object?> params) =>
    V1Drill('diagram_match', 8, {'set': 'open_string_by_ear', ...params});

void main() {
  group('the questions', () {
    test('string 6 sounds first in five questions, in the last three the '
        'asked string is alone', () {
      final drill = _lesson(_lessonId).practice.drill!;
      final asked = <String>{};
      for (var seed = 0; seed < 60; seed++) {
        final set = generateDrill(drill, seed: seed);
        expect(set, hasLength(8));
        for (var i = 0; i < set.length; i++) {
          final q = set[i];
          final aided = i < 5;
          expect(
            q.kind,
            aided
                ? DrillPromptKind.openStringAfter
                : DrillPromptKind.openString,
          );
          expect(q.values, aided ? {'v0': 6} : isEmpty);
          expect(q.options, ['6', '5', '4', '3', '2', '1']);
          final notes = q.sound!.notes;
          expect(notes, hasLength(aided ? 2 : 1));
          expect(notes.last.midi, _open[q.expected]);
          if (aided) {
            expect(notes.first.midi, 40);
            expect(notes.last.at, greaterThanOrEqualTo(notes.first.end));
          }
          for (final n in notes) {
            expect(n.timbre, DrillTimbre.string, reason: 'our own sound');
          }
          // "Play my answer": the answered string alone.
          expect([
            for (final s in q.optionSounds!) s!.notes.single.midi,
          ], _open.values.toList());
          if (i > 0) expect(q.expected, isNot(set[i - 1].expected));
          asked.add(q.expected);
        }
      }
      expect(asked, _open.keys.toSet());
    });

    test('without a reference one string sounds, with nothing before it', () {
      for (final q in generateDrill(_drill({}), seed: 3)) {
        expect(q.kind, DrillPromptKind.openString);
        expect(q.values, isEmpty);
        expect(q.sound!.notes.single.midi, _open[q.expected]);
      }
    });

    test('unusable settings are refused', () {
      for (final params in <Map<String, Object?>>[
        {
          'strings': [6],
        },
        {
          'strings': [6, 6, 5],
        },
        {
          'strings': [6, 7],
        },
        {'reference': 0},
        {'reference': 7},
        {'reference': 'E2'},
        {'aided': 5},
        {'reference': 6, 'aided': 0},
        {'reference': 6, 'aided': '5'},
      ]) {
        expect(
          () => generateDrill(_drill(params), seed: 1),
          throwsFormatException,
          reason: '$params',
        );
      }
      expect(supportsDrill(_drill({'diagram': 'keyboard'})), isFalse);
      expect(supportsDrill(_drill({'diagram': 'guitar'})), isFalse);
      expect(supportsDrill(_drill({'diagram': 'fretboard'})), isFalse);
    });
  });

  group('the gate', () {
    final gtr = _course('gtr');
    V1CourseState state(Map<String, V1CheckEvidence> checks) =>
        V1CourseState(gtr, const {}, {
          for (final e in checks.entries)
            e.key: V1LessonCheck(
              lessonId: e.key,
              evidence: e.value,
              at: DateTime.utc(2026),
            ),
        });

    test('the lesson is a drill the learner can pass; module 1 keeps its '
        'gate', () {
      final l = gtr.lesson(_lessonId)!;
      expect(l.drillReady, isTrue);
      expect(gtr.unit('gtr-s1-m01')!.gate.id, 'gtr-s1-m01-08');
      final s = state({_lessonId: V1CheckEvidence.drillPass});
      expect(s.status(l), V1LessonStatus.drillPassed);
      expect(s.isOpen('gtr-s1-m02-01'), isFalse);
    });

    test('part 5 can be asked (by Rust, O2-143), yet no drill passes the '
        'test', () {
      final l = gtr.lesson(_testId)!;
      final part = l.lesson.practice.sections[4].drill!;
      expect(isRustDrill(part), isTrue);
      expect(isPartDrill(part), isTrue);
      final mine = gtr.lesson(_lessonId)!.lesson.practice.drill!;
      expect(isRustDrill(mine), isFalse);
      expect(isPartDrill(mine), isFalse);
      expect(l.drillReady, isFalse);
      expect(l.passable, isFalse);
      expect(state({}).status(l), isNot(V1LessonStatus.drillPassed));
      // As before: the learner's own word opens Level 2 as "not measured".
      final own = state({_testId: V1CheckEvidence.selfReport});
      expect(own.gateClear(l), V1GateClear.selfReported);
      expect(own.units['gtr-s2-m05'], V1UnitOpen.openNotMeasured);
    });

    test('a drill this build can ask on its own does not pass the test '
        'either', () {
      Map<String, dynamic> raw(String id) =>
          jsonDecode(File('content/v1/gtr/$id.json').readAsStringSync())
              as Map<String, dynamic>;
      final test = raw(_testId);
      (test['practice'] as Map<String, dynamic>)['drill'] =
          (raw(_lessonId)['practice'] as Map<String, dynamic>)['drill'];
      final l = V1CourseCatalog([V1Lesson.fromJson(test)]).lesson(_testId)!;
      expect(canRunDrill(l.lesson.practice.drill!), isTrue);
      expect(l.drillReady, isFalse);
      // The same drill inside part 5.
      final inPart = raw(_testId);
      final practice = inPart['practice'] as Map<String, dynamic>;
      ((practice['sections'] as List)[4] as Map<String, dynamic>)['drill'] =
          (raw(_lessonId)['practice'] as Map<String, dynamic>)['drill'];
      final p = V1CourseCatalog([V1Lesson.fromJson(inPart)]).lesson(_testId)!;
      expect(canRunDrill(p.lesson.practice.sections[4].drill!), isTrue);
      expect(p.passable, isFalse);
    });

    test('no level test is passed by a single drill, in any course', () {
      for (final course in ['gtr', 'ear', 'pno', 'voc']) {
        final tests = _course(course).units.where((u) => u.isTest);
        expect(tests, isNotEmpty);
        for (final u in tests) {
          expect(u.gate.drillReady, isFalse, reason: u.id);
        }
      }
    });

    test('the test sends the learner back to the lesson', () {
      expect(_lesson(_testId).practice.goBack, contains(_lessonId));
    });
  });

  // The page of the test, with its part 5: test/o2_143_six_lessons_test.dart.
  testWidgets('page of the lesson: offers the drill', (tester) async {
    tester.view.physicalSize = const Size(900, 6000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      practiceHost(
        V1LessonReaderScreen(
          lesson: V1CourseCatalog([_lesson(_lessonId)]).lesson(_lessonId)!,
          checks: _Checks(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('v1-reader-drill')), findsOneWidget);
  });

  for (final (locale, question, first, last) in [
    (
      'en',
      'String 6 sounds first. Which open string do you hear after it?',
      'String 6 · E',
      'String 1 · E',
    ),
    (
      'tr',
      'Önce 6. tel çalar. Ondan sonra hangi açık teli duyuyorsun?',
      '6. tel · E (Mi)',
      '1. tel · E (Mi)',
    ),
  ]) {
    testWidgets('screen ($locale): six strings by number and note, and both '
        'sounds after a differing answer', (tester) async {
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final drill = _lesson(_lessonId).practice.drill!;
      await tester.pumpWidget(
        practiceHost(
          locale: locale,
          DrillScreen(drill: drill, title: 'x', seed: 1),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(question), findsOneWidget);
      expect(find.text(first), findsOneWidget);
      expect(find.text(last), findsOneWidget);
      expect(find.byKey(const Key('drill-play-question')), findsOneWidget);
      final q = generateDrill(drill, seed: 1).first;
      final other = (q.answer + 1) % 6;
      await tester.tap(find.byKey(Key('drill-option-$other')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('drill-play-mine')), findsOneWidget);
      expect(find.byKey(const Key('drill-play-expected')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}

final class _Checks implements V1LessonChecks {
  final Map<String, V1LessonCheck> checks = {};
  @override
  Future<Map<String, V1LessonCheck>> load() async => Map.of(checks);
  @override
  Future<V1LessonCheck> record(
    String lessonId,
    V1CheckEvidence evidence, {
    DateTime? at,
  }) async => checks[lessonId] = mergeLessonCheck(
    checks[lessonId],
    V1LessonCheck(
      lessonId: lessonId,
      evidence: evidence,
      at: at ?? DateTime.utc(2026, 11, 3),
    ),
  );
}
