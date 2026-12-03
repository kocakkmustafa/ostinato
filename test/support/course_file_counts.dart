import 'dart:io';

/// The course lesson count of OST-180 (decision H-19), from the files alone:
/// lessons = `content/v1/<course>/*.json` without the level tests, tests = the
/// level-test files (`<course>-s<n>-test.json`, `-test-a|b.json`). Tests that
/// check a user-facing count take the expected numbers from here, never from a
/// literal. `test/lesson_counts_test.dart` proves these equal the runtime
/// loader's numbers.
typedef CourseCounts = ({int lessons, int tests});

final RegExp levelTestFile = RegExp(r'-test(-[ab])?\.json$');

List<String> courseFileNames(String course) =>
    Directory('content/v1/$course')
        .listSync()
        .whereType<File>()
        .map((f) => f.uri.pathSegments.last)
        .where((n) => n.endsWith('.json'))
        .toList()
      ..sort();

CourseCounts courseFileCounts(String course) {
  final names = courseFileNames(course);
  final tests = names.where(levelTestFile.hasMatch).length;
  return (lessons: names.length - tests, tests: tests);
}
