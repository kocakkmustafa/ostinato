// O2-087-T1: a test-part result that cannot be written (a full disk) is told
// to the learner; Retry writes the same result, the part is not done again.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_message_ids.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/screens/settings_copy.dart';
import 'package:ostinato/app/test_flow/test_flow_screen.dart';
import 'package:ostinato/app/test_flow/test_flow_store.dart';

import 'support/localized_widget_ready.dart';
import 'support/practice_host.dart';

const _told = 'This result could not be saved on the device.';
const _full = FileSystemException('write failed', 'x', OSError('ENOSPC', 28));

final class _Flow implements TestFlowProgress {
  Object? failure;
  Object? loadFailure;
  Completer<void>? gate;
  int records = 0;
  final data = <int, TestSectionResult>{};
  @override
  Future<Map<int, TestSectionResult>> load(String lessonId) async {
    if (loadFailure != null) throw loadFailure!;
    return Map.of(data);
  }

  @override
  Future<TestSectionResult> record(
    String lessonId,
    int index, {
    required bool passed,
    DateTime? at,
  }) async {
    records++;
    await gate?.future;
    if (failure != null) throw failure!;
    return data[index] = mergeSectionResult(
      data[index],
      TestSectionResult(index: index, passed: passed, at: DateTime.utc(2026)),
    );
  }
}

final class _Checks implements V1LessonChecks {
  bool fails = false;
  final recorded = <V1CheckEvidence>[];
  @override
  Future<Map<String, V1LessonCheck>> load() async => {};
  @override
  Future<V1LessonCheck> record(
    String lessonId,
    V1CheckEvidence evidence, {
    DateTime? at,
  }) async {
    if (fails) throw _full;
    recorded.add(evidence);
    return V1LessonCheck(
      lessonId: lessonId,
      evidence: evidence,
      at: DateTime.utc(2026),
    );
  }
}

void main() {
  final lesson = V1Lesson.fromJson(
    jsonDecode(File('content/v1/ear/ear-s1-test.json').readAsStringSync())
        as Map<String, dynamic>,
  );
  final required = [
    for (var i = 0; i < lesson.practice.sections.length; i++)
      if (lesson.practice.sections[i].required) i,
  ];
  late _Flow flow;
  late _Checks checks;
  late int partsRun;
  setUp(() {
    flow = _Flow();
    checks = _Checks();
    partsRun = 0;
  });

  Widget screen() => TestFlowScreen(
    lesson: lesson,
    store: flow,
    checks: checks,
    runPart: (_, _) async {
      partsRun++;
      return true;
    },
  );

  Future<void> open(WidgetTester t, {Widget? app, Size? size}) async {
    t.view.physicalSize = size ?? const Size(900, 3000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(app ?? practiceHost(screen()));
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, String key) async {
    final f = find.byKey(Key(key));
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  testWidgets('full disk: told; Retry saves without doing the part again', (
    t,
  ) async {
    flow.failure = _full;
    await open(t);
    await tap(t, 'test-flow-continue');
    expect(t.takeException(), isNull);
    expect(find.text(_told), findsOneWidget);
    expect(find.byKey(const Key('test-flow-continue')), findsNothing);

    // Still full: still told.
    await tap(t, 'test-flow-save-retry');
    expect(find.text(_told), findsOneWidget);
    expect(flow.records, 2);

    flow.failure = null;
    await tap(t, 'test-flow-save-retry');
    expect(find.text(_told), findsNothing);
    expect(find.byKey(const Key('test-flow-continue')), findsOneWidget);
    expect(flow.data[required.first]!.passed, isTrue);
    expect(partsRun, 1);
    expect(checks.recorded, isEmpty, reason: 'one part is not the test');
  });

  testWidgets('the passed test itself cannot be written: told, then saved', (
    t,
  ) async {
    for (final i in required.skip(1)) {
      await flow.record(lesson.id, i, passed: true);
    }
    checks.fails = true;
    await open(t);
    await tap(t, 'test-flow-continue');
    expect(t.takeException(), isNull);
    expect(find.text(_told), findsOneWidget);

    checks.fails = false;
    await tap(t, 'test-flow-save-retry');
    expect(find.text(_told), findsNothing);
    expect(checks.recorded, [V1CheckEvidence.testPass]);
    expect(partsRun, 1);
  });

  testWidgets('last part written, parts not readable: the pass is kept', (
    t,
  ) async {
    for (final i in required.skip(1)) {
      await flow.record(lesson.id, i, passed: true);
    }
    await open(t);
    flow.loadFailure = _full;
    await tap(t, 'test-flow-continue');
    expect(find.byKey(const Key('test-flow-load-error')), findsOneWidget);
    expect(checks.recorded, [V1CheckEvidence.testPass]);

    flow.loadFailure = null;
    await tap(t, 'test-flow-load-retry');
    expect(find.byKey(const Key('test-flow-result')), findsOneWidget);
    expect(partsRun, 1);
  });

  testWidgets('left while the last part is written: the pass is kept', (
    t,
  ) async {
    for (final i in required.skip(1)) {
      await flow.record(lesson.id, i, passed: true);
    }
    await open(t);
    flow.gate = Completer<void>();
    await t.tap(find.byKey(const Key('test-flow-continue')));
    await t.pump();
    await t.pumpWidget(const SizedBox());
    flow.gate!.complete();
    await t.pumpAndSettle();
    expect(checks.recorded, [V1CheckEvidence.testPass]);
    expect(t.takeException(), isNull);
  });

  testWidgets('a real store that cannot write: told, the old file stays', (
    t,
  ) async {
    final dir = Directory.systemTemp.createTempSync('o2087t1_part');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/${TestFlowStore.fileName}')
      ..writeAsStringSync('{"schemaVersion":1,"lessons":{}}');
    // The temp file's name is taken by a folder: the write itself fails.
    Directory('${file.path}.tmp').createSync();
    final store = TestFlowStore(directoryProvider: () async => dir);
    final error = await t.runAsync<Object?>(() async {
      try {
        await store.record(lesson.id, required.first, passed: true);
        return null;
      } on Object catch (e) {
        return e;
      }
    });
    expect(error, isA<FileSystemException>());
    expect(file.readAsStringSync(), '{"schemaVersion":1,"lessons":{}}');
    flow.failure = error;
    await open(t);
    await tap(t, 'test-flow-continue');
    expect(find.text(_told), findsOneWidget);
  });

  testWidgets('the file became a newer version meanwhile: says that instead', (
    t,
  ) async {
    flow.failure = const NewerSchemaFile();
    await open(t);
    await tap(t, 'test-flow-continue');
    expect(find.text(SettingsCopy.progressNewerVersion.$1), findsOneWidget);
    expect(find.text(_told), findsNothing);
    expect(find.byKey(const Key('test-flow-save-retry')), findsNothing);
  });

  testWidgets('while a part is written no other part can start', (t) async {
    flow.failure = _full;
    await open(t);
    flow.gate = Completer<void>();
    await t.tap(find.byKey(const Key('test-flow-continue')));
    await t.pump();
    await t.pump();
    expect(find.byKey(const Key('test-flow-continue')), findsNothing);
    expect(find.byKey(const Key('test-flow-part-1')), findsNothing);
    flow.gate!.complete();
    await t.pumpAndSettle();
    expect(find.text(_told), findsOneWidget);
  });

  testWidgets('parts not readable and one still to do: no passed test', (
    t,
  ) async {
    await open(t);
    flow.loadFailure = _full;
    await tap(t, 'test-flow-continue');
    expect(find.byKey(const Key('test-flow-load-error')), findsOneWidget);
    expect(checks.recorded, isEmpty);
  });

  testWidgets('after a saved part the list is where it was', (t) async {
    await open(t, size: const Size(360, 400));
    final next = find.byKey(const Key('test-flow-continue'));
    await t.scrollUntilVisible(next, 100);
    await t.pumpAndSettle();
    double offset() =>
        t.state<ScrollableState>(find.byType(Scrollable).first).position.pixels;
    final before = offset();
    expect(before, greaterThan(0));
    await t.tap(next);
    await t.pumpAndSettle();
    expect(flow.records, 1);
    expect(offset(), before);
  });

  testWidgets('leaving while the write fails: no error', (t) async {
    flow.failure = _full;
    await open(t);
    flow.gate = Completer<void>();
    await t.tap(find.byKey(const Key('test-flow-continue')));
    await t.pump();
    expect(flow.records, 1);
    await t.pumpWidget(const SizedBox());
    flow.gate!.complete();
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });

  testWidgets('screen reader: the sentence is one live region', (t) async {
    final semantics = t.ensureSemantics();
    flow.failure = _full;
    await open(t);
    await tap(t, 'test-flow-continue');
    final node = t.getSemantics(find.text(_told));
    expect(node.label, _told);
    expect(node.flagsCollection.isLiveRegion, isTrue);
    semantics.dispose();
  });

  group('every language, large text on a small phone', () {
    setUpAll(prepareRootTranslations);
    for (final tag in supportedLanguageTags) {
      testWidgets('$tag at 3x: whole text, Retry reachable', (t) async {
        flow.failure = _full;
        await open(
          t,
          size: const Size(360, 640),
          app: MaterialApp(
            locale: localeForLanguageTag(tag),
            supportedLocales: appSupportedLocales,
            localizationsDelegates: appLocalizationsDelegates,
            builder: (c, child) => MediaQuery(
              data: MediaQuery.of(
                c,
              ).copyWith(textScaler: const TextScaler.linear(3)),
              child: child!,
            ),
            home: screen(),
          ),
        );
        final next = find.byKey(const Key('test-flow-continue'));
        await t.scrollUntilVisible(next, 200);
        await tap(t, 'test-flow-continue');
        final context = t.element(find.byType(TestFlowScreen));
        final text = localized(
          context,
          _told,
          'Bu sonuç cihaza kaydedilemedi.',
        );
        if (tag != 'en') expect(text, isNot(_told), reason: tag);
        expect(find.text(text), findsOneWidget);
        flow.failure = null;
        await tap(t, 'test-flow-save-retry');
        expect(flow.records, 2);
        expect(t.takeException(), isNull);
      });
    }
  });

  test('the sentence is an existing text (no new message id)', () {
    expect(
      appMessageIds[(_told, 'Bu sonuç cihaza kaydedilemedi.')],
      '9d90cd87ab628359',
    );
  });
}
