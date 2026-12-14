// 1.0.3 (Apple 2.3): the open courses (guitar, ear training) show no
// "coming soon" / "yakında" wording. Lessons whose measurement is not in this
// build are completed with the checklist and recorded as self-reported, and
// say so with the plain self-check copy. No new text was written; the six old
// "… coming soon" pairs were replaced by the existing self-check copy.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_course_copy.dart';
import 'package:ostinato/app/practice/loop/v1_lesson_reader_screen.dart';
import 'package:ostinato/app/practice/loop/v1_practice_list_screen.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';
import 'package:ostinato/app/ui_copy.dart';

import 'support/practice_host.dart';

final RegExp _soon = RegExp(r'coming soon|yakında', caseSensitive: false);

final class _NoProgress implements V1PracticeProgress {
  @override
  Future<Map<String, V1PracticeRecord>> load() async => const {};
  @override
  Future<V1PracticeRecord> recordRun(
    String lessonId,
    PracticeRunSummary summary, {
    DateTime? at,
  }) => throw UnimplementedError();
}

final class _NoChecks implements V1LessonChecks {
  @override
  Future<Map<String, V1LessonCheck>> load() async => const {};
  @override
  Future<V1LessonCheck> record(
    String lessonId,
    V1CheckEvidence evidence, {
    DateTime? at,
  }) async => V1LessonCheck(
    lessonId: lessonId,
    evidence: evidence,
    at: at ?? DateTime.utc(2026, 12, 1),
  );
}

List<V1Lesson> _bundledGuitar() => [
  for (final f in Directory('content/v1/gtr').listSync())
    if (f is File && f.path.endsWith('.json'))
      V1Lesson.fromJson(jsonDecode(f.readAsStringSync())),
];

void _tall(WidgetTester tester) {
  tester.view.physicalSize = const Size(900, 12000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  late V1CourseCatalog guitar;
  late V1CourseCatalog ear;
  setUpAll(() async {
    guitar = V1CourseCatalog(_bundledGuitar());
    ear = await V1CourseCatalog.load(course: 'ear');
  });

  test('copy level: no chip or banner the screens can pick says "soon"', () {
    // Every chip the list picks and every banner the reader picks.
    final copies = <(String, UiCopy)>[
      ('chipMeasured', V1CourseCopy.chipMeasured),
      ('chipTuner', V1CourseCopy.chipTuner),
      ('chipSelfCheck', V1CourseCopy.chipSelfCheck),
      ('chipSelfCheckLesson', V1CourseCopy.chipSelfCheckLesson),
      ('chipCamera', V1CourseCopy.chipCamera),
      ('chipDrillReady', V1CourseCopy.chipDrillReady),
      ('chipDrill', V1CourseCopy.chipDrill),
      ('chipHeld', V1CourseCopy.chipHeld),
      ('bannerSelfCheck', V1CourseCopy.bannerSelfCheck),
      ('bannerSelfCheckLesson', V1CourseCopy.bannerSelfCheckLesson),
      ('bannerCamera', V1CourseCopy.bannerCamera),
      ('bannerDrill', V1CourseCopy.bannerDrill),
      ('bannerHeld', V1CourseCopy.bannerHeld),
      ('bannerTuner', V1CourseCopy.bannerTuner),
    ];
    for (final (name, copy) in copies) {
      expect(_soon.hasMatch(copy.$1), isFalse, reason: '$name (en)');
      expect(_soon.hasMatch(copy.$2), isFalse, reason: '$name (tr)');
    }
  });

  for (final tag in ['en', 'tr']) {
    for (final entry in <(String, V1CourseCatalog Function())>[
      ('guitar', () => guitar),
      ('ear', () => ear),
    ]) {
      final (courseName, catalogOf) = entry;

      testWidgets('$courseName reader: no soon wording for any availability '
          '($tag)', (tester) async {
        _tall(tester);
        final catalog = catalogOf();
        var shownAny = 0;
        for (final availability in V1LessonAvailability.values) {
          final matching = catalog.lessons.where(
            (l) => l.availability == availability,
          );
          if (matching.isEmpty) continue;
          await tester.pumpWidget(
            practiceHost(
              locale: tag,
              V1LessonReaderScreen(
                // A fresh State per lesson: the reader keeps its tick list.
                key: ValueKey<String>('$tag-$courseName-${availability.name}'),
                lesson: matching.first,
                checks: _NoChecks(),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(
            find.byKey(const Key('v1-reader-banner')),
            findsOneWidget,
            reason: '$courseName/${availability.name} banner is on screen',
          );
          expect(
            find.textContaining(_soon),
            findsNothing,
            reason: '$courseName/${availability.name} ($tag)',
          );
          shownAny++;
        }
        expect(shownAny, greaterThan(0), reason: 'the loop checked nothing');
      });

      testWidgets('$courseName course list: no soon wording ($tag)', (
        tester,
      ) async {
        _tall(tester);
        await tester.pumpWidget(
          practiceHost(
            locale: tag,
            courseName == 'ear'
                ? V1PracticeListScreen(
                    course: 'ear',
                    catalog: Future.value(catalogOf()),
                    progressFactory: (_) => _NoProgress(),
                    checksFactory: (_) => _NoChecks(),
                    setupStore: MemorySetupProfileStore(),
                    paidFeaturesAvailable: true,
                  )
                : V1PracticeListScreen(
                    catalog: Future.value(catalogOf()),
                    progressFactory: (_) => _NoProgress(),
                    checksFactory: (_) => _NoChecks(),
                    setupStore: MemorySetupProfileStore(),
                    paidFeaturesAvailable: true,
                  ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byType(ListView),
          findsWidgets,
          reason: 'list is on screen',
        );
        expect(find.textContaining(_soon), findsNothing);
      });
    }
  }
}
