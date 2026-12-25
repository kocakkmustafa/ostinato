import 'dart:convert';
import 'dart:io';

import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';

import 'course_file_counts.dart';

/// A course read from `content/v1/<course>/`, also one that is not in the
/// package (`V1CourseCatalog.load` reads only packaged ones).
V1CourseCatalog courseFromFiles(String course) => V1CourseCatalog([
  for (final name in courseFileNames(course))
    V1Lesson.fromJson(
      jsonDecode(File('content/v1/$course/$name').readAsStringSync()),
    ),
], course: course);
