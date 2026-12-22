import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_lesson_reader_screen.dart';
import 'package:ostinato/app/practice/loop/v1_practice_list_screen.dart';
import 'package:ostinato/app/screens/library_screen.dart';
import 'package:ostinato/app/screens/onboarding_screen.dart';
import 'package:ostinato/app/stage/stage_home_screen.dart';
import 'package:ostinato/app/stage/stage_intro_screen.dart';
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

    // A card that loads late can move the target after it was scrolled into
    // view, so the target must be reachable in the very frame of the tap.
    Future<void> tap(Finder finder, String reason) async {
      for (var i = 0; i < 100 && !_shows(finder.hitTestable()); i++) {
        if (_shows(finder)) await tester.ensureVisible(finder);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(finder.hitTestable(), findsOneWidget, reason: reason);
      await tester.tap(finder);
      await tester.pump();
    }

    final welcome = find.byType(OnboardingScreen);
    final changed = find.byType(StageIntroScreen);
    final stage = find.byType(StageHomeScreen);
    final library = find.byType(LibraryScreen);
    await boot();
    await _until(
      tester,
      () => _shows(welcome) || _shows(changed) || _shows(stage),
      'main() must reach the welcome page or the stage',
    );
    if (_shows(welcome)) {
      await tap(
        find.byKey(const Key('onboarding-primary')),
        'the welcome button can be tapped',
      );
      final skip = find.byKey(const Key('fm-skip'));
      await _until(tester, () => _shows(skip), 'the first minutes follow once');
      await tap(skip, 'the first minutes can be skipped');
    } else if (_shows(changed)) {
      await tap(
        find.byKey(const Key('stage-intro-done')),
        '"Home has changed" can be closed',
      );
    }
    await _until(tester, () => _shows(stage), 'the stage opens');

    // The library is one of the stage's ways: "Another practice", then "Open
    // the library".
    await tap(
      find.byKey(const Key('stage-handle-other')),
      '"Another practice" can be tapped',
    );
    await tap(
      find.byKey(const Key('stage-library-entry')),
      '"Open the library" can be tapped',
    );
    await _until(tester, () => _shows(library), 'the library opens');

    await tap(
      find.byKey(const Key('guitar-card-measured')),
      'the guitar card can be tapped',
    );
    final openCourse = find.byKey(const Key('guitar-course-entry'));
    await _until(tester, () => _shows(openCourse), 'guitar page opens');
    await tap(openCourse, 'the course card can be tapped');

    final row = find.byKey(Key('v1-practice-${firstLesson.id}'));
    final list = find.byType(V1PracticeListScreen);
    final scroll = find.descendant(of: list, matching: find.byType(Scrollable));
    await _until(tester, () => _shows(scroll), 'the course list opens');
    // The list is lazy: on a small screen the row exists only after a scroll.
    for (var i = 0; i < 100 && !_shows(row); i++) {
      await tester.drag(scroll.first, const Offset(0, -120));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tap(row, 'the first lesson is in the list and can be tapped');

    final reader = find.byType(V1LessonReaderScreen);
    await _until(tester, () => _shows(reader), 'the first lesson opens');
    expect(
      tester.widget<V1LessonReaderScreen>(reader).lesson.id,
      firstLesson.id,
    );
    expect(tester.takeException(), isNull);
  });
}
