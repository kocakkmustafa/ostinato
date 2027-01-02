// OST-180 (karar H-19): THE definition of "number of lessons".
//
//   lessons = lesson files of the course catalogue the user can open in the
//             app (content/v1/<course>/), WITHOUT the level tests;
//   tests   = the level-test units (`gtr-s1-test`, `gtr-s4-test-a`, ...);
//   written as "N lessons + M tests".
//
// "My path" journey steps are NOT lessons (they are called steps / modules).
//
// One count, three independent ways that must agree:
//   1. the runtime loader (V1CourseCatalog.load: strict V1Lesson parsing of
//      every bundled file, through the AssetManifest),
//   2. the files on disk (name pattern, no parsing),
//   3. the expected numbers below (the single place a store text, the README
//      or the listing may take them from; `tool/count_lessons.py` prints the
//      same numbers with the source commit).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';

import 'support/course_file_counts.dart';

typedef Counts = ({int lessons, int tests});

/// THE expected counts, per open course. YENİ-11: no longer a literal here;
/// `content/meta/lesson_counts.v1.json` is written by `tool/lesson_tool.py sync`
/// (and `check` fails in CI when it is stale), so adding a lesson never means
/// editing this test. It is still the third, independent leg of the check: the
/// runtime loader and the files on disk are compared to it.
final Map<String, Counts> _expected = () {
  final json =
      jsonDecode(File('content/meta/lesson_counts.v1.json').readAsStringSync())
          as Map<String, dynamic>;
  return {
    for (final e in (json['courses'] as Map<String, dynamic>).entries)
      e.key: (
        lessons: (e.value as Map<String, dynamic>)['lessons'] as int,
        tests: (e.value as Map<String, dynamic>)['tests'] as int,
      ),
  };
}();

/// The one number typed by hand, on purpose (YENİ-11 review): lessons + tests
/// of the open courses. `lesson_counts.v1.json` is generated from the files, so
/// on its own it cannot notice a lesson that appeared or vanished by accident.
/// This literal can: adding or removing a lesson changes it in the same
/// reviewed diff (`python3 tool/lesson_tool.py new` prints the new total).
const int _pinnedLessonsPlusTests = 745;

/// The posture lessons of `guitar.foundations` (assets/content/library.json):
/// the user reaches them from the Library (guitar card -> course list) but
/// they are NOT part of the course catalogue count (Orchestration, H-19
/// addendum 2026-12-03): outside says "N lessons, M level tests; also 10
/// posture lessons", never one summed total.
const int _postureLessons = 10;

Future<Counts> _loaded(String course) async {
  final catalog = await V1CourseCatalog.load(course: course);
  final tests = catalog.units
      .where((u) => u.isTest)
      .fold<int>(0, (a, u) => a + u.lessons.length);
  return (lessons: catalog.lessons.length - tests, tests: tests);
}

List<String> _fileNames(String course) => courseFileNames(course);

Counts _onDisk(String course) => courseFileCounts(course);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final course in _expected.keys) {
    group('course $course', () {
      test('the runtime loader accepts every bundled lesson file', () async {
        final catalog = await V1CourseCatalog.load(course: course);
        expect(catalog.lessons.length, _fileNames(course).length);
        expect(
          catalog.lessons.map((l) => l.id).toSet().length,
          catalog.lessons.length,
          reason: 'duplicate lesson ids',
        );
      });

      test('runtime count == files on disk', () async {
        expect(await _loaded(course), _onDisk(course));
      });

      // "In the file" is not "the user can open it": the course list screen
      // builds level -> unit -> lesson from the catalogue and has no filter
      // (no `where`, no hidden availability). Every loaded lesson must sit in
      // exactly one unit of one level, i.e. in the list.
      test('every loaded lesson is listed (level -> unit -> lesson)', () async {
        final catalog = await V1CourseCatalog.load(course: course);
        final listed = [
          for (final level in catalog.levels)
            for (final unit in level.units)
              for (final lesson in unit.lessons) lesson.id,
        ];
        expect(listed.length, catalog.lessons.length);
        expect(listed.toSet(), catalog.lessons.map((l) => l.id).toSet());
        // Every unit is either a module or a level test, never both.
        final testUnits = catalog.units.where((u) => u.isTest);
        expect(testUnits, isNotEmpty);
        for (final u in testUnits) {
          expect(u.module, isNull, reason: u.id);
        }
      });

      test('runtime count == the expected count (N lessons + M tests)', () async {
        expect(
          await _loaded(course),
          _expected[course],
          reason:
              'Lesson count changed: run `python3 tool/lesson_tool.py sync` '
              '(rewrites lesson_counts.v1.json), then `python3 tool/count_lessons.py`, then bring the README and '
              'the store listing to the same numbers (H-19).',
        );
      });
    });
  }

  test('the generated counts equal the hand-pinned total', () {
    final total = _expected.values.fold<int>(
      0,
      (a, c) => a + c.lessons + c.tests,
    );
    expect(
      total,
      _pinnedLessonsPlusTests,
      reason:
          'the lesson set changed: if intended, update _pinnedLessonsPlusTests '
          'in this diff; if not, a lesson file was added or lost',
    );
  });

  test('the shipped courses (pubspec assets) are exactly the counted ones', () {
    final shipped = RegExp(r'^\s*-\s+content/v1/([a-z]+)/\s*$', multiLine: true)
        .allMatches(File('pubspec.yaml').readAsStringSync())
        .map((m) => m[1]!)
        .toSet();
    expect(
      shipped,
      _expected.keys.toSet(),
      reason:
          'a course was added to or removed from pubspec assets: '
          'add it to _expected (and to tool/count_lessons.py output checks)',
    );
  });

  test(
    'the 10 posture lessons are counted apart, never in the total',
    () async {
      final repo = await ContentRepository.load();
      final guitar = repo.disciplines.singleWhere((d) => d.id == 'guitar');
      expect(guitar.courses.map((c) => c.id), ['guitar.foundations']);
      final posture = guitar.courses.expand((c) => c.lessons).toList();
      expect(posture.length, _postureLessons);
      // The total is the sum of the loaded catalogues only: none of the posture
      // lessons is in either catalogue (their ids are not in content/v1).
      for (final course in _expected.keys) {
        final catalog = await V1CourseCatalog.load(course: course);
        final ids = catalog.lessons.map((l) => l.id).toSet();
        expect(
          posture.where((l) => ids.contains(l.id)),
          isEmpty,
          reason: course,
        );
      }
    },
  );

  test('all open courses together', () async {
    expect(_expected.keys, ['gtr', 'ear', 'voc', 'pno']);
    var lessons = 0, tests = 0;
    for (final course in _expected.keys) {
      final c = await _loaded(course);
      lessons += c.lessons;
      tests += c.tests;
    }
    expect(lessons, _expected.values.fold<int>(0, (a, c) => a + c.lessons));
    expect(tests, _expected.values.fold<int>(0, (a, c) => a + c.tests));
  });
}
