// YENİ-20 artığı: taze kurulumda "Sıradaki" rozeti, "Sonraki dersi başlat"ın
// (V1CourseState.startNext) açtığı derse konur; ikisi aynı satırı işaret eder.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_practice_list_screen.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';

import 'support/practice_host.dart';

final class _EmptyProgress implements V1PracticeProgress {
  @override
  Future<Map<String, V1PracticeRecord>> load() async => {};
  @override
  Future<V1PracticeRecord> recordRun(
    String lessonId,
    PracticeRunSummary summary, {
    DateTime? at,
  }) => throw UnimplementedError();
}

final class _EmptyChecks implements V1LessonChecks {
  @override
  Future<Map<String, V1LessonCheck>> load() async => {};
  @override
  Future<V1LessonCheck> record(
    String lessonId,
    V1CheckEvidence evidence, {
    DateTime? at,
  }) => throw UnimplementedError();
}

void main() {
  testWidgets('fresh install: the Next chip sits on the startNext lesson', (
    tester,
  ) async {
    final course = V1CourseCatalog([
      for (final f in Directory('content/v1/gtr').listSync())
        if (f is File && f.path.endsWith('.json'))
          V1Lesson.fromJson(jsonDecode(f.readAsStringSync())),
    ]);
    final state = V1CourseState(course, const {}, const {});
    final start = state.startNext!;
    // The two rules differ on a fresh install (reading lessons come first).
    expect(start.id, isNot(state.next!.id));
    tester.view.physicalSize = const Size(800, 5000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final skip = SetupStepRecord(
      SetupStepState.skipped,
      DateTime.utc(2026, 11, 1),
    );
    await tester.pumpWidget(
      practiceHost(
        V1PracticeListScreen(
          catalog: Future.value(course),
          progressFactory: (_) => _EmptyProgress(),
          checksFactory: (_) => _EmptyChecks(),
          setupStore: MemorySetupProfileStore(
            SetupProfile.empty.copyWith(
              placement: skip,
              roomStep: skip,
              latencyStep: skip,
              tuningStep: skip,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(Key('v1-course-next-${start.id}')), findsOne);
    expect(find.text('Next'), findsOneWidget);
  });
}
