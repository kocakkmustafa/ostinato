import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_lesson_reader_screen.dart';
import 'package:ostinato/app/stage/ghost_store.dart';
import 'package:ostinato/app/stage/next_day_repeat.dart';
import 'package:ostinato/app/stage/stage_home_screen.dart';

import '../tool/guitar/lessons.dart';
import '../tool/guitar/yesterday.dart';
import 'integration_host/support/host_platform.dart';
import 'support/localized_widget_ready.dart';
import 'support/practice_host.dart';
import 'support/ux_05f_rig.dart';

/// O2-079: the desk's app has a bar of yesterday waiting, as the stage reads it.
void main() {
  setUpAll(prepareRootTranslations);
  setUp(resetAudioCaptureCoordinatorForTest);

  test('without the made-up guitar the entry is the normal start', () {
    expect(
      File('tool/guitar/app.dart').readAsStringSync(),
      contains('if (!kFakeMicEnabled) return production.main();'),
    );
  });

  test(
    'the file has the bar of the day before, also over a new year',
    () async {
      final folder = Directory.systemTemp.createTempSync('ostinato_guitar_');
      addTearDown(() => folder.deleteSync(recursive: true));
      FileGhostStore store() =>
          FileGhostStore(directoryProvider: () async => folder);
      await leaveBarOfYesterday(store(), DateTime(2027, 1, 1, 0, 5));
      expect((await store().load()).repeats.item!.day, '2026-12-31');
      // Opened again a day later: the waiting bar is not written over.
      await leaveBarOfYesterday(store(), DateTime(2027, 1, 2));
      expect((await store().load()).repeats.item!.day, '2026-12-31');
    },
  );

  testWidgets('the stage offers it', (t) async {
    final rig = Rig05f(), store = MemoryGhostStore();
    final now = DateTime(2026, 12, 25, 9);
    await leaveBarOfYesterday(store, now);
    expect(store.state.repeats.item!.tries, [RepeatResult.notYet]);
    await boot05f(
      t,
      practiceHost(
        locale: 'en',
        StageHomeScreen(
          catalog: catalog05f(),
          progressFactory: (_) => Mem05f(),
          checksFactory: (_) => Checks05f(),
          controllerFactory: rig.factory,
          ghostStore: store,
          weeklyGoalLoader: () async => null,
          now: () => now,
        ),
      ),
    );
    expect(find.byKey(const Key('stage-repeat-due')), findsOneWidget);
    await dispose05f(t, rig);
  });

  group('any lesson', () {
    test('every lesson of both courses opens, and only its own way', () async {
      for (final course in ['gtr', 'ear']) {
        final catalog = await V1CourseCatalog.load(course: course);
        final shut = V1CourseState(catalog, const {}, const {});
        expect(catalog.lessons.where((l) => !shut.isOpen(l.id)), isNotEmpty);
        for (final lesson in catalog.lessons) {
          final gates = gatesBefore(catalog, lesson.id);
          final real = Checks05f();
          final state = V1CourseState(
            catalog,
            const {},
            await DoorOpen(real, gates).load(),
          );
          expect(state.isOpen(lesson.id), isTrue, reason: lesson.id);
          expect(gates, isNot(contains(lesson.id)));
          expect(await real.load(), isEmpty, reason: 'nothing is written');
        }
      }
    });
  });

  group('in the library', () {
    useFreshInstall();

    testWidgets('the library opens a locked one', (t) async {
      t.view.physicalSize = const Size(420, 900);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      Future<void> until(Finder f) async {
        for (var i = 0; i < 300 && f.evaluate().isEmpty; i++) {
          await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 5)),
          );
          await t.pump(const Duration(milliseconds: 50));
        }
        expect(f, findsOneWidget);
      }

      await t.pumpWidget(practiceHost(const OpenLessons()));
      const id = 'gtr-s3-m14-13';
      await until(find.byKey(const Key('trial-find')));
      await t.enterText(find.byKey(const Key('trial-find')), 'M14-13');
      await until(find.byKey(const Key('trial-$id')));
      await t.tap(find.byKey(const Key('trial-$id')));
      await until(find.byType(V1LessonReaderScreen));
      expect(
        t
            .widget<V1LessonReaderScreen>(find.byType(V1LessonReaderScreen))
            .lesson
            .id,
        id,
      );
      expect(t.takeException(), isNull);
    });
  });
}
