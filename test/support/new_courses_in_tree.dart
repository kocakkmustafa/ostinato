// The new courses that have a folder (docs/course-factory.md). The checks
// written for the first four courses count or leave out their files by this;
// what those checks hold for the first four, `course_checks.dart` holds for
// these.
import 'dart:io';

import 'package:ostinato/app/course/new_courses.dart';

List<String> newCoursesInTree() => [
  for (final code in ostinatoNewCourses.keys)
    if (Directory('content/v1/$code').existsSync()) code,
];

bool inNewCourseFolder(String path) => ostinatoNewCourses.keys.any(
  (code) => path.replaceAll(r'\', '/').startsWith('content/v1/$code/'),
);
