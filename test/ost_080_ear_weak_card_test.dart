// OST-080 (interface slice, card): the ear course list shows "Exercises you
// found tricky" ONLY when the local record has a weak point; with too little
// data there is no card, no empty-state text and no placeholder. The card
// adds no promise and no consent; its numbers come from the record.
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/course/ear_review_schedule.dart';
import 'package:ostinato/app/course/ear_weak_points.dart';
import 'package:ostinato/app/course/ear_weak_points_copy.dart';
import 'package:ostinato/app/course/ear_weak_points_store.dart';
import 'package:ostinato/app/practice/loop/ear_weak_points_card.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_lesson_reader_screen.dart';
import 'package:ostinato/app/practice/loop/v1_practice_list_screen.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';
import 'package:ostinato/app/screens/settings_screen.dart';

import 'support/practice_host.dart';
import 'support/pump_until.dart';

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
    at: at ?? DateTime.utc(2026, 11, 3),
  );
}

/// The card tests are about rows and actions, not scheduling: a scheduler that
/// has no answer keeps the stored order and shows no "due" note, and keeps the
/// process-global Rust bridge out of the widget zone.
final class _NoAnswerScheduler implements EarReviewScheduler {
  @override
  int get fallbackCount => 0;
  @override
  Future<double?> retrievabilityNow(EarReviewInput input) async => null;
}

final class _FixedScheduler implements EarReviewScheduler {
  _FixedScheduler(this.value);
  final double value;
  @override
  int get fallbackCount => 0;
  @override
  Future<double?> retrievabilityNow(EarReviewInput input) async => value;
}

/// A scheduler that never completes (stuck native bridge).
final class _NeverScheduler implements EarReviewScheduler {
  bool asked = false;
  @override
  int get fallbackCount => 0;
  @override
  Future<double?> retrievabilityNow(EarReviewInput input) {
    asked = true;
    return Completer<double?>().future;
  }
}

const Key _cardKey = Key('ear-weak-card');
const String _title = 'Exercises you found tricky';
const String _note = 'Based only on your recent practice on this device.';
const String _lessonA = 'ear-s1-m04-01'; // "Lines and spaces"
const String _lessonB = 'ear-s1-m04-02'; // "Treble-clef notes"
const String _lessonC = 'ear-s1-m04-03'; // "Bass-clef notes"
const String _lessonD = 'ear-s1-m04-04';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late V1CourseCatalog ear;
  late Directory root;

  setUpAll(() async {
    ear = await V1CourseCatalog.load(course: 'ear');
  });

  setUp(() async {
    root = await Directory.systemTemp.createTemp('ost_080_card_');
  });

  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  EarWeakPointsStore store() =>
      EarWeakPointsStore(directoryProvider: () async => root);

  void tall(WidgetTester tester) {
    tester.view.physicalSize = const Size(900, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  /// Two recent first-try results below 80 % and not passed = a weak point.
  Future<void> seedWeak(
    WidgetTester tester,
    String lessonId, {
    int matchedA = 5,
    int matchedB = 6,
  }) async {
    final s = store();
    await tester.runAsync(() async {
      await s.record(
        course: 'ear',
        lessonId: lessonId,
        firstTries: 10,
        matched: matchedA,
        passed: false,
        at: DateTime.now().toUtc().subtract(const Duration(hours: 2)),
      );
      await s.record(
        course: 'ear',
        lessonId: lessonId,
        firstTries: 10,
        matched: matchedB,
        passed: false,
        at: DateTime.now().toUtc().subtract(const Duration(hours: 1)),
      );
    });
  }

  Future<void> pumpList(
    WidgetTester tester, {
    V1CourseCatalog? catalog,
    String course = 'ear',
    Key? key,
    void Function()? onStoreRequested,
    EarReviewScheduler? scheduler,
  }) async {
    tall(tester);
    await tester.pumpWidget(
      practiceHost(
        V1PracticeListScreen(
          key: key,
          course: course,
          catalog: Future.value(catalog ?? ear),
          progressFactory: (_) => _NoProgress(),
          checksFactory: (_) => _NoChecks(),
          setupStore: MemorySetupProfileStore(),
          paidFeaturesAvailable: false,
          earReviewScheduler: scheduler ?? _NoAnswerScheduler(),
          weakPointsStoreFactory: (_) {
            onStoreRequested?.call();
            return store();
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Real file I/O completes on the real loop: pump until [done] (bounded).
  Future<void> until(WidgetTester tester, bool Function() done) async {
    for (var i = 0; i < 2000 && !done(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 2)),
      );
      await tester.pump();
    }
  }

  Future<void> grace(WidgetTester tester) async {
    for (var i = 0; i < 25; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 4)),
      );
      await tester.pump();
    }
  }

  void expectNoCardAtAll() {
    expect(find.byKey(_cardKey), findsNothing);
    expect(find.text(_title), findsNothing);
    expect(find.text(_note), findsNothing);
    expect(find.text(EarWeakPointsCopy.action.$1), findsNothing);
  }

  testWidgets('no record at all: no card, no empty-state text', (tester) async {
    await pumpList(tester);
    await grace(tester);
    expectNoCardAtAll();
    expect(root.listSync(), isEmpty, reason: 'reading must not create files');
  });

  testWidgets('too little data (one result, or a pass): no card', (
    tester,
  ) async {
    final s = store();
    await tester.runAsync(() async {
      await s.record(
        course: 'ear',
        lessonId: _lessonA,
        firstTries: 10,
        matched: 2,
        passed: false,
      );
      // Two results but the last one passed: not a weak point.
      await s.record(
        course: 'ear',
        lessonId: _lessonB,
        firstTries: 10,
        matched: 3,
        passed: false,
        at: DateTime.now().toUtc().subtract(const Duration(hours: 2)),
      );
      await s.record(
        course: 'ear',
        lessonId: _lessonB,
        firstTries: 10,
        matched: 9,
        passed: true,
      );
    });
    await pumpList(tester);
    await grace(tester);
    expectNoCardAtAll();
  });

  testWidgets('a lesson the catalog does not know never shows', (tester) async {
    await seedWeak(tester, 'ear-s9-m99-99');
    await pumpList(tester);
    await grace(tester);
    expectNoCardAtAll();
  });

  testWidgets('guitar course list: the ear record is never read or shown', (
    tester,
  ) async {
    await seedWeak(tester, _lessonA);
    final gtr = await tester.runAsync(() => V1CourseCatalog.load());
    var storeRequests = 0;
    await pumpList(
      tester,
      catalog: gtr,
      course: 'gtr',
      onStoreRequested: () => storeRequests++,
    );
    await grace(tester);
    expectNoCardAtAll();
    expect(storeRequests, 0, reason: 'the ear record must not even be opened');
  });

  testWidgets('one weak lesson: card, one row from the record, action, note', (
    tester,
  ) async {
    await seedWeak(tester, _lessonA);
    await pumpList(tester);
    await until(tester, () => find.byKey(_cardKey).evaluate().isNotEmpty);

    expect(find.byKey(_cardKey), findsOneWidget);
    expect(find.text(_title), findsOneWidget);
    expect(
      find.text(
        'Lines and spaces: 11 of 20 right on the first try in your recent '
        'practice',
      ),
      findsOneWidget,
    );
    expect(find.text(EarWeakPointsCopy.action.$1), findsOneWidget);
    expect(find.text(_note), findsOneWidget);
    expect(
      find.bySemanticsLabel('Practise again: Lines and spaces'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('screen: recall below target shows the due line on the row', (
    tester,
  ) async {
    await seedWeak(tester, _lessonA);
    await pumpList(tester, scheduler: _FixedScheduler(0.5));
    await until(tester, () => find.byKey(_cardKey).evaluate().isNotEmpty);
    expect(find.byKey(const Key('ear-weak-due-$_lessonA')), findsOneWidget);
    expect(find.text('Time for another round'), findsOneWidget);
  });

  testWidgets('screen: recall above target shows no due line', (tester) async {
    await seedWeak(tester, _lessonA);
    await pumpList(tester, scheduler: _FixedScheduler(0.95));
    await until(tester, () => find.byKey(_cardKey).evaluate().isNotEmpty);
    expect(find.byKey(const Key('ear-weak-due-$_lessonA')), findsNothing);
    expect(find.text('Time for another round'), findsNothing);
  });

  testWidgets('screen: a scheduler that never answers still shows the card', (
    tester,
  ) async {
    await seedWeak(tester, _lessonA);
    await seedWeak(tester, _lessonB);
    final scheduler = _NeverScheduler();
    await pumpList(tester, scheduler: scheduler);
    // The records are read first; the bound of the scheduler starts here.
    await pumpUntilTrue(tester, () => scheduler.asked, 'the scheduler asked');
    // Past any reasonable bound for the scheduler; real I/O still needs the
    // real loop, so interleave both.
    for (var i = 0; i < 40; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump(const Duration(milliseconds: 250));
    }
    // After the bound the record is read once more before the card is drawn.
    // Real time only: the bound itself gets no more than the 10 s above.
    await until(tester, () => find.byKey(_cardKey).evaluate().isNotEmpty);
    expect(find.byKey(_cardKey), findsOneWidget);
    expect(find.byKey(const Key('ear-weak-action-$_lessonA')), findsOneWidget);
    expect(find.byKey(const Key('ear-weak-action-$_lessonB')), findsOneWidget);
    expect(find.byKey(const Key('ear-weak-due-$_lessonA')), findsNothing);
  });

  testWidgets('at most three rows, however many lessons are weak', (
    tester,
  ) async {
    for (final id in [_lessonA, _lessonB, _lessonC, _lessonD]) {
      await seedWeak(tester, id);
    }
    await pumpList(tester);
    await until(tester, () => find.byKey(_cardKey).evaluate().isNotEmpty);
    expect(find.text(EarWeakPointsCopy.action.$1), findsNWidgets(3));
  });

  testWidgets('the action opens that lesson from the course list', (
    tester,
  ) async {
    await seedWeak(tester, _lessonA);
    await pumpList(tester);
    await until(tester, () => find.byKey(_cardKey).evaluate().isNotEmpty);
    final action = find.byKey(const Key('ear-weak-action-$_lessonA'));
    await tester.ensureVisible(action);
    await tester.tap(action);
    await tester.pumpAndSettle();
    expect(find.byType(V1LessonReaderScreen), findsOneWidget);
  });

  testWidgets('"Reset progress" removes the record: the card is gone', (
    tester,
  ) async {
    await seedWeak(tester, _lessonA);
    await pumpList(tester);
    await until(tester, () => find.byKey(_cardKey).evaluate().isNotEmpty);
    expect(find.byKey(_cardKey), findsOneWidget);

    // The store queue lives in the widget zone: start the reset there and pump
    // until it is done (awaiting it inside `runAsync` would wait forever).
    var resetDone = false;
    unawaited(
      ProgressResetSettingCard.resetDevice(
        null,
        directoryProvider: () async => root,
      ).then((_) => resetDone = true),
    );
    await until(tester, () => resetDone);
    expect(resetDone, isTrue, reason: 'the reset never finished');
    await pumpList(tester, key: UniqueKey());
    await grace(tester);
    expectNoCardAtAll();
  });

  testWidgets('back from a lesson re-reads the record in place', (
    tester,
  ) async {
    await seedWeak(tester, _lessonA);
    await pumpList(tester);
    await until(tester, () => find.byKey(_cardKey).evaluate().isNotEmpty);

    // The record goes away while the lesson is open (here: the device reset).
    final action = find.byKey(const Key('ear-weak-action-$_lessonA'));
    await tester.ensureVisible(action);
    await tester.tap(action);
    await tester.pumpAndSettle();
    expect(find.byType(V1LessonReaderScreen), findsOneWidget);
    var resetDone = false;
    unawaited(
      ProgressResetSettingCard.resetDevice(
        null,
        directoryProvider: () async => root,
      ).then((_) => resetDone = true),
    );
    await until(tester, () => resetDone);
    expect(resetDone, isTrue, reason: 'the reset never finished');

    Navigator.of(tester.element(find.byType(V1LessonReaderScreen))).pop();
    await tester.pumpAndSettle();
    await until(tester, () => find.byKey(_cardKey).evaluate().isEmpty);
    await grace(tester);
    expectNoCardAtAll();
    expect(find.byType(V1PracticeListScreen), findsOneWidget);
  });

  group('card widget', () {
    EarWeakPoint point(String id, int matched, int tries) => EarWeakPoint(
      lessonId: id,
      matched: matched,
      firstTries: tries,
      lastAt: DateTime.utc(2026, 12, 3),
    );

    Widget host(
      List<EarWeakPoint> points, {
      TextDirection dir = TextDirection.ltr,
      double scale = 1,
      String Function(String id)? titleOf,
      void Function(String id)? onPractice,
    }) => practiceHost(
      Directionality(
        textDirection: dir,
        child: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: Material(
            child: SingleChildScrollView(
              child: EarWeakPointsCard(
                points: points,
                titleOf: titleOf ?? (id) => 'Title $id',
                onPractice: onPractice ?? (_) {},
              ),
            ),
          ),
        ),
      ),
    );

    testWidgets('no points: nothing is built', (tester) async {
      await tester.pumpWidget(host(const []));
      expect(find.byKey(_cardKey), findsNothing);
      expect(find.text(_title), findsNothing);
    });

    testWidgets('a tap reports the lesson id', (tester) async {
      String? opened;
      await tester.pumpWidget(
        host([point(_lessonA, 4, 10)], onPractice: (id) => opened = id),
      );
      await tester.tap(find.byKey(const Key('ear-weak-action-$_lessonA')));
      expect(opened, _lessonA);
    });

    testWidgets('large text, bold text and right-to-left: no overflow', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        host(
          [point(_lessonA, 4, 10), point(_lessonB, 5, 10)],
          dir: TextDirection.rtl,
          scale: 2,
          titleOf: (_) => 'A very long lesson title that wraps over lines',
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final action = find.byKey(const Key('ear-weak-action-$_lessonA'));
      expect(
        tester.getSize(action).height,
        greaterThanOrEqualTo(48),
        reason: 'tap target',
      );
    });

    testWidgets('the lesson title notation is isolated only right-to-left', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(
          [point(_lessonA, 4, 10)],
          dir: TextDirection.rtl,
          titleOf: (_) => 'C→G',
        ),
      );
      expect(find.textContaining('\u{2066}C→G\u{2069}'), findsOneWidget);
      await tester.pumpWidget(
        host([point(_lessonA, 4, 10)], titleOf: (_) => 'C→G'),
      );
      expect(find.textContaining('\u{2066}'), findsNothing);
      expect(find.textContaining('C→G'), findsOneWidget);
    });
  });
}
