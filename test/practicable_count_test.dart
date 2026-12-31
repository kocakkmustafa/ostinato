// YENİ-43: the "practicable lesson" count. `tool/count_practicable.py` is a
// Python port of V1PracticeCatalog.isPracticable; this test pins the same
// numbers against the real Dart predicate, so a drift in either side fails.
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_practice_catalog.dart';

/// Must equal `python3 tool/count_practicable.py` (practicable / files).
const Map<String, int> _expected = {
  'gtr': 110,
  'ear': 14,
  'voc': 0,
  'pno': 0,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final entry in _expected.entries) {
    test('${entry.key}: practicable lessons = ${entry.value}', () async {
      final catalog = await V1CourseCatalog.load(course: entry.key);
      final n = catalog.lessons
          .where((l) => V1PracticeCatalog.isPracticable(l.lesson))
          .length;
      expect(n, entry.value);
    });
  }
}
