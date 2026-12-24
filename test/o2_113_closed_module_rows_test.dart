import 'dart:collection';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_practice_list_screen.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';
import 'support/practice_host.dart';

/// No record of any lesson; remembers which lesson was asked for.
final class _AskedRecords
    extends UnmodifiableMapBase<String, V1PracticeRecord> {
  final asked = <String>[];

  @override
  V1PracticeRecord? operator [](Object? key) {
    asked.add(key! as String);
    return null;
  }

  @override
  Iterable<String> get keys => const [];
}

final class _Progress implements V1PracticeProgress {
  _Progress(this.records);
  final _AskedRecords records;

  @override
  Future<Map<String, V1PracticeRecord>> load() async => records;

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
  }) => throw UnimplementedError();
}

/// O2-113: the course list has 273 guitar lessons; the rows of a closed
/// module are not built.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the rows of a module are built when it opens, not before', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final catalog = (await tester.runAsync(
      () => V1CourseCatalog.load(course: 'ear'),
    ))!;
    final closed = catalog.units[1];
    final records = _AskedRecords();
    await tester.pumpWidget(
      practiceHost(
        V1PracticeListScreen(
          course: 'ear',
          catalog: Future.value(catalog),
          progressFactory: (_) => _Progress(records),
          checksFactory: (_) => _NoChecks(),
          setupStore: MemorySetupProfileStore(),
          paidFeaturesAvailable: false,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final row = find.byKey(Key('v1-practice-${closed.lessons.first.id}'));
    final header = find.byKey(Key('v1-course-unit-${closed.id}'));
    expect(header, findsOneWidget);
    expect(row, findsNothing);

    // Opening builds this module only: its rows ask for their records now.
    records.asked.clear();
    await tester.tap(header);
    await tester.pumpAndSettle();
    expect(row, findsOneWidget);
    expect(records.asked.toSet(), {for (final l in closed.lessons) l.id});

    // Closing builds no row.
    records.asked.clear();
    await tester.tap(header);
    await tester.pumpAndSettle();
    expect(row, findsNothing);
    expect(records.asked, isEmpty);
  });
}
