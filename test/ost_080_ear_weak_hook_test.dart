// OST-080 (interface slice, hook): a finished on-screen ear drill leaves ONE
// local first-try result per finished set (`EarWeakPointsStore`); guitar
// drills, drills without a lesson id and half-done sets leave nothing; a
// rebuild never records twice. The store itself is covered by
// `ear_weak_points_store_test.dart`; this file proves the screen's wiring.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/course/ear_weak_points_store.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/drill/drill_screen.dart';

import 'support/practice_host.dart';

V1Drill _drillOf(String course, String id) => V1Lesson.fromJson(
  jsonDecode(File('content/v1/$course/$id.json').readAsStringSync()),
).practice.drill!;

const String _earLesson = 'ear-s1-m04-01';
const String _gtrLesson = 'gtr-s2-m09-02';

/// File I/O completes on the real event loop and each completion needs a
/// frame in the test zone: yield to the real loop and pump until [done] holds
/// (bounded; the test timeout catches a genuine hang).
Future<void> _until(WidgetTester tester, bool Function() done) async {
  for (var i = 0; i < 2000 && !done(); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 2)),
    );
    await tester.pump();
  }
}

/// A short real-time pause, so a write that must NOT happen has had every
/// chance to.
Future<void> _grace(WidgetTester tester) async {
  for (var i = 0; i < 25; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 4)),
    );
    await tester.pump();
  }
}

void main() {
  late Directory root;

  EarWeakPointsStore store() =>
      EarWeakPointsStore(directoryProvider: () async => root);

  File recordFile() => File('${root.path}/${EarWeakPointsStore.fileName}');

  /// The stored file read directly and synchronously: the store serialises
  /// its operations on a queue that lives in the widget test zone, so a store
  /// read from inside `runAsync` would wait on it forever.
  Map<String, List<Map<String, Object?>>> readRecord() {
    final decoded =
        jsonDecode(recordFile().readAsStringSync()) as Map<String, Object?>;
    return {
      for (final r in decoded['records']! as List<Object?>)
        (r! as Map<String, Object?>)['lessonId']! as String: [
          for (final x
              in (r as Map<String, Object?>)['results']! as List<Object?>)
            x! as Map<String, Object?>,
        ],
    };
  }

  setUp(() async {
    root = await Directory.systemTemp.createTemp('ost_080_hook_');
  });

  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  void tall(WidgetTester tester) {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> open(
    WidgetTester tester, {
    required V1Drill drill,
    String? lessonId,
    String? course,
    EarWeakPointsStore? weakStore,
  }) async {
    tall(tester);
    await tester.pumpWidget(
      practiceHost(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push<bool>(
              MaterialPageRoute(
                builder: (_) => DrillScreen(
                  drill: drill,
                  title: 'Drill',
                  lessonId: lessonId,
                  course: course,
                  weakPointsStore: weakStore ?? store(),
                ),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  /// Plays the on-screen set from its own session until the result shows;
  /// the first [wrongFirst] first-pass questions are answered differently.
  Future<void> playSet(WidgetTester tester, {int wrongFirst = 0}) async {
    var asked = 0;
    while (!tester
        .state<DrillScreenState>(find.byType(DrillScreen))
        .session
        .finished) {
      final session = tester
          .state<DrillScreenState>(find.byType(DrillScreen))
          .session;
      final q = session.current;
      final pick = (!session.isReview && asked < wrongFirst)
          ? (q.answer + 1) % q.options.length
          : q.answer;
      if (!session.isReview) asked++;
      final option = find.byKey(Key('drill-option-$pick'));
      await tester.ensureVisible(option);
      await tester.tap(option);
      await tester.pump();
      final next = find.byKey(const Key('drill-next'));
      await tester.ensureVisible(next);
      await tester.tap(next);
      await tester.pumpAndSettle();
    }
  }

  testWidgets('ear lesson: a finished set records one first-try result', (
    tester,
  ) async {
    await open(
      tester,
      drill: _drillOf('ear', _earLesson),
      lessonId: _earLesson,
      course: 'ear',
    );
    await playSet(tester);
    await _until(tester, () => recordFile().existsSync());
    expect(recordFile().existsSync(), isTrue, reason: 'no record was written');

    final all = readRecord();
    expect(all.keys, [_earLesson]);
    final result = all[_earLesson]!.single;
    expect(result['firstTries'], 10);
    expect(result['matched'], 10);
    expect(result['passed'], isTrue);
  });

  testWidgets('guitar lesson: nothing is written, not even a file', (
    tester,
  ) async {
    await open(
      tester,
      drill: _drillOf('gtr', _gtrLesson),
      lessonId: _gtrLesson,
      course: 'gtr',
    );
    await playSet(tester);
    await _grace(tester);
    expect(root.listSync(), isEmpty);
  });

  testWidgets('a drill opened without a lesson id writes nothing', (
    tester,
  ) async {
    await open(tester, drill: _drillOf('ear', _earLesson));
    await playSet(tester);
    await _grace(tester);
    expect(root.listSync(), isEmpty);
  });

  testWidgets('leaving a set half done records nothing', (tester) async {
    await open(
      tester,
      drill: _drillOf('ear', _earLesson),
      lessonId: _earLesson,
      course: 'ear',
    );
    final session = tester
        .state<DrillScreenState>(find.byType(DrillScreen))
        .session;
    await tester.ensureVisible(
      find.byKey(Key('drill-option-${session.current.answer}')),
    );
    await tester.tap(find.byKey(Key('drill-option-${session.current.answer}')));
    await tester.pump();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await _grace(tester);
    expect(root.listSync(), isEmpty);
  });

  testWidgets('"new set" adds a second record; a redraw never duplicates', (
    tester,
  ) async {
    await open(
      tester,
      drill: _drillOf('ear', _earLesson),
      lessonId: _earLesson,
      course: 'ear',
    );
    await playSet(tester, wrongFirst: 3);
    await _until(tester, () => recordFile().existsSync());

    // Redraws of the result screen (text scale, view size) record nothing.
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(800, 2200);
    await tester.pumpAndSettle();
    await _grace(tester);
    final first = readRecord()[_earLesson]!.single;
    expect(first['matched'], 7);
    expect(first['firstTries'], 10);
    expect(first['passed'], isFalse);

    // "New set" starts the next record; the second finished set adds exactly one.
    await tester.tap(find.byKey(const Key('drill-new-set')));
    await tester.pumpAndSettle();
    await playSet(tester);
    await _until(tester, () {
      final text = recordFile().readAsStringSync();
      return RegExp('"firstTries"').allMatches(text).length >= 2;
    });
    final results = readRecord()[_earLesson]!;
    expect(results.map((r) => r['matched']), unorderedEquals([7, 10]));
    await _grace(tester);
    expect(
      readRecord()[_earLesson],
      hasLength(2),
      reason: 'exactly one per set',
    );
  });
}
