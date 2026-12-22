import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_lesson_reader_screen.dart';
import 'package:ostinato/app/practice/loop/v1_practice_list_screen.dart';
import 'package:ostinato/app/screens/library_screen.dart';
import 'package:ostinato/app/screens/onboarding_screen.dart';
import 'package:ostinato/main.dart' as production;

/// O2-100 (YENİ-34): the first user journey through the production `main()`:
/// welcome (only on a fresh install) → library → guitar → course list → the
/// first lesson, opened by its real list row.
///
/// Runs on a device (`tools/h1_integration_run.sh`) and, with the storage
/// channel faked, on every PR (`test/integration_host/`). It never starts the
/// microphone, the camera, an account or a purchase.
Future<void> _until(
  WidgetTester tester,
  bool Function() ready,
  String reason,
) async {
  for (var i = 0; i < 300 && !ready(); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(ready(), isTrue, reason: reason);
}

bool _shows(Finder finder) => finder.evaluate().isNotEmpty;

/// [boot]: see `production_main_boot_test.dart`.
void main({Future<void> Function() boot = production.main}) {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('welcome to the first guitar lesson through real taps', (
    tester,
  ) async {
    final catalog = await V1CourseCatalog.load(course: 'gtr');
    final firstLesson = catalog.units.first.lessons.first;

    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(finder);
      await tester.pump();
    }

    final welcome = find.byType(OnboardingScreen);
    final library = find.byType(LibraryScreen);
    await boot();
    await _until(
      tester,
      () => _shows(welcome) || _shows(library),
      'main() must reach the welcome page or the library',
    );
    if (_shows(welcome)) {
      await tap(find.byKey(const Key('onboarding-primary')));
      await _until(tester, () => _shows(library), 'welcome opens the library');
    }

    await tap(find.byKey(const Key('guitar-card-measured')));
    final openCourse = find.byKey(const Key('guitar-course-entry'));
    await _until(tester, () => _shows(openCourse), 'guitar page opens');
    await tap(openCourse);

    final row = find.byKey(Key('v1-practice-${firstLesson.id}'));
    await _until(tester, () => _shows(row), 'the first lesson is in the list');
    expect(find.byType(V1PracticeListScreen), findsOneWidget);
    await tap(row);

    final reader = find.byType(V1LessonReaderScreen);
    await _until(tester, () => _shows(reader), 'the first lesson opens');
    expect(
      tester.widget<V1LessonReaderScreen>(reader).lesson.id,
      firstLesson.id,
    );
    expect(tester.takeException(), isNull);
  });
}
