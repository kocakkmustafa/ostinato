// YENİ-32c: a failing progress read (corrupt JSON, schemaVersion != 1) must
// not leave the test flow on an endless busy indicator. It shows an error
// view with a retry button; a successful retry shows the list; nothing is
// written to the file while the load is broken.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/design/busy.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/test_flow/test_flow_screen.dart';
import 'package:ostinato/app/test_flow/test_flow_store.dart';

import 'support/practice_host.dart';

V1Lesson _lesson() => V1Lesson.fromJson(
  jsonDecode(File('content/v1/ear/ear-s2-m08-06.json').readAsStringSync())
      as Map<String, dynamic>,
);

final class _FlakyFlow implements TestFlowProgress {
  int loads = 0;
  int records = 0;
  bool broken = true;
  @override
  Future<Map<int, TestSectionResult>> load(String lessonId) async {
    loads++;
    if (broken) throw const FormatException('corrupt progress file');
    return {};
  }

  @override
  Future<TestSectionResult> record(
    String lessonId,
    int index, {
    required bool passed,
    DateTime? at,
  }) async {
    records++;
    throw StateError('record must not be called');
  }
}

final class _Checks implements V1LessonChecks {
  int records = 0;
  @override
  Future<Map<String, V1LessonCheck>> load() async => {};
  @override
  Future<V1LessonCheck> record(
    String lessonId,
    V1CheckEvidence evidence, {
    DateTime? at,
  }) async {
    records++;
    throw StateError('record must not be called');
  }
}

void main() {
  testWidgets('broken load: no endless busy, error view and retry', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final flow = _FlakyFlow();
    final checks = _Checks();
    await tester.pumpWidget(
      practiceHost(
        TestFlowScreen(lesson: _lesson(), store: flow, checks: checks),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(OstinatoBusy), findsNothing);
    expect(find.byKey(const Key('test-flow-load-error')), findsOneWidget);
    expect(find.text('Your practice could not be loaded.'), findsOneWidget);
    expect(find.byKey(const Key('test-flow-continue')), findsNothing);
    final retry = find.byKey(const Key('test-flow-load-retry'));
    expect(retry, findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);

    // Retry that still fails stays on the error view.
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(flow.loads, 2);
    expect(find.byKey(const Key('test-flow-load-error')), findsOneWidget);
    expect(find.byType(OstinatoBusy), findsNothing);

    // Retry that succeeds shows the list.
    flow.broken = false;
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(flow.loads, 3);
    expect(find.byKey(const Key('test-flow-load-error')), findsNothing);
    expect(find.byKey(const Key('test-flow-result')), findsOneWidget);
    expect(find.byKey(const Key('test-flow-continue')), findsOneWidget);

    // Nothing was written at any point.
    expect(flow.records, 0);
    expect(checks.records, 0);
  });
}
