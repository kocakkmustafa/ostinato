// The six courses registered ahead of their lessons. A course order writes
// `content/v1/<code>/`, its language files and nothing here: every folder that
// exists is held to `courseProblems` by this test.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/course/new_courses.dart';
import 'package:ostinato/app/course_access.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/ostinato_release_policy.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';

import 'support/course_checks.dart';
import 'support/sample_course.dart';

void main() {
  test('all six are registered and closed', () {
    expect(ostinatoNewCourses.keys, ['uke', 'bas', 'vln', 'flt', 'rhy', 'rth']);
    for (final code in ostinatoNewCourses.keys) {
      expect(ostinatoOpenedCourses, isNot(contains(code)));
      expect(ostinatoV1FreeStages, isNot(contains(code)));
      expect(
        File('pubspec.yaml').readAsStringSync(),
        isNot(contains('content/v1/$code/')),
        reason: '$code: a closed course is not packaged',
      );
    }
  });

  group('a sample course, written to a temporary folder', () {
    late Directory root;
    setUp(() {
      root = Directory.systemTemp.createTempSync('sample_course');
      writeSampleCourse(root, 'uke');
    });
    tearDown(() => root.deleteSync(recursive: true));

    List<String> problems() => courseProblems('uke', root: root.path);
    File at(String path) => File('${root.path}/$path');

    test('passes, with its stages, level tests and measured lessons', () {
      expect(problems(), isEmpty);
      final catalog = V1CourseCatalog([
        for (final lesson in sampleCourse('uke').values)
          V1Lesson.decode(utf8.encode(jsonEncode(lesson))),
      ], course: 'uke');
      expect([for (final l in catalog.levels) l.level], [1, 2, 3, 4]);
      expect(catalog.lessons.first.lesson.programme!.stage, 0);
      expect(catalog.lessons, hasLength(9));
      expect(
        catalog.lesson('uke-s1-m01-01')!.availability,
        V1LessonAvailability.measured,
      );
      expect(catalog.lesson('uke-s1-test')!.hasTestFlow, isTrue);
      expect(catalog.unit('uke-s1-m01')!.requiredGateIds, ['uke-s1-m00-01']);
    });

    test('a changed lesson is unread', () {
      final file = at('content/v1/uke/uke-s1-m01-01.json');
      file.writeAsStringSync(
        file.readAsStringSync().replaceFirst('"minutes":10', '"minutes":11'),
      );
      expect(problems(), ['uke-s1-m01-01: not read as it stands']);
    });

    test('a missing level test, founder list and language are named', () {
      at('content/v1/uke/uke-s2-test.json').deleteSync();
      at('content/v1/uke/review/FOUNDER-LIST.md').deleteSync();
      at('assets/l10n/de.uke.json').deleteSync();
      expect(
        problems(),
        containsAll([
          'stage 2: no level test',
          'uke: no founder list marked NOT APPROVED',
          'de: no language file',
        ]),
      );
    });

    test('a part that moved or was renamed is named', () {
      final file = at('content/v1/uke/uke-s2-test.json');
      file.writeAsStringSync(
        file.readAsStringSync().replaceFirst('Eight claps', 'Nine claps'),
      );
      expect(
        problems(),
        contains('uke-s2-test: parts differ from review/PARTS.md'),
      );
    });

    test('a JSON file that is no lesson is named', () {
      at('content/v1/uke/review/notes.json').writeAsStringSync('{}');
      expect(problems(), ['notes.json: only lessons are .json files']);
    });

    test('a lesson without its programme place is refused', () {
      final file = at('content/v1/uke/uke-s3-m01-01.json');
      final lesson = jsonDecode(file.readAsStringSync()) as Map;
      (lesson['practice'] as Map).remove('programme');
      file.writeAsStringSync(jsonEncode(lesson));
      expect(problems().first, contains('needs a programme'));
    });
  });

  for (final code in ostinatoNewCourses.keys) {
    if (!Directory('content/v1/$code').existsSync()) continue;
    test('$code: lessons, level tests, reading record and languages', () {
      expect(courseProblems(code), isEmpty);
    });
  }
}
