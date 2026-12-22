import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:ostinato/app/course_access.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';

/// OST-126: native asset-bundle smoke for the TWO open courses (guitar and
/// ear training). Only the device or emulator run (H1) sees the real bundle
/// of the built app; `test/integration_host/` runs the same bodies headless.
///
/// What it proves, on the real bundle of the installed build: the shipped
/// course set is exactly the open courses, every course catalogue loads
/// through the production loader, and the FIRST lesson of each course is
/// open (no unit gate) and free (no membership) on a fresh install.
/// What it does NOT prove: microphone/camera, audio DSP, purchases, or any
/// screen (the boot test `production_main_boot_test.dart` reaches the first
/// screen; the rest is the device list in the device-test note).
///
/// The count of lessons per course is NOT repeated here: the one source is
/// `test/lesson_counts_test.dart` (OST-180, `tool/count_lessons.py`). The
/// course set below must equal that file's `_expected` keys.
const Set<String> _openCourses = {'gtr', 'ear'};

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the bundle ships exactly the open courses', (tester) async {
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    final shipped = <String>{
      for (final p in manifest.listAssets())
        if (p.startsWith('content/v1/') && p.endsWith('.json'))
          p.split('/')[2],
    };
    expect(
      shipped,
      _openCourses,
      reason: 'voice/piano lesson files must not be bundled (OST-180)',
    );
  });

  for (final course in _openCourses) {
    testWidgets('$course: catalogue loads and the first lesson opens free', (
      tester,
    ) async {
      final catalog = await V1CourseCatalog.load(course: course);
      expect(catalog.lessons, isNotEmpty, reason: '$course catalogue is empty');
      expect(catalog.units, isNotEmpty);

      final first = catalog.units.first.lessons.first;
      final state = V1CourseState(catalog, const {}, const {});
      expect(
        state.isOpen(first.id),
        isTrue,
        reason: 'fresh install: first lesson ${first.id} must be open',
      );
      expect(
        isFreeV1Lesson(first.id, paidFeaturesAvailable: true),
        isTrue,
        reason: 'first lesson ${first.id} must not need a membership',
      );
    });
  }
}
