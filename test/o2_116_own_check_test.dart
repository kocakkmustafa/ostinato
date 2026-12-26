// O2-116 P3: the five guitar level tests run part by part. Every part is the
// learner's own check: the test can be left and taken up again with only the
// missing parts, it never counts as passed, and what people saved before the
// parts existed stays as it was.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart'
    show ExternalLibrary;
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/account_connection.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_translation_catalog.dart'
    show localeForLanguageTag;
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/design/ostinato_theme.dart';
import 'package:ostinato/app/drill/drill_copy.dart';
import 'package:ostinato/app/drill/drill_screen.dart';
import 'package:ostinato/app/drill/rust_drills.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_course_copy.dart';
import 'package:ostinato/app/practice/loop/v1_lesson_reader_screen.dart';
import 'package:ostinato/app/retention/weekly_goal.dart';
import 'package:ostinato/app/retention/weekly_goal_store.dart';
import 'package:ostinato/app/test_flow/test_flow_copy.dart';
import 'package:ostinato/app/test_flow/test_flow_screen.dart';
import 'package:ostinato/app/test_flow/test_flow_store.dart';
import 'package:ostinato/src/rust/frb_generated.dart';

import 'support/largest_text.dart';
import 'support/localized_widget_ready.dart';
import 'support/overflow_rig.dart';
import 'support/practice_host.dart';
import 'support/pump_until.dart';
import 'support/rust_host_library.dart';

const _user = '11111111-1111-4111-8111-111111111111';
const _channel = MethodChannel('plugins.flutter.io/path_provider');
const _s1 = 'gtr-s1-test';
const _five = [
  _s1,
  'gtr-s2-test',
  'gtr-s3-test',
  'gtr-s4-test-a',
  'gtr-s4-test-b',
];
final _day = DateTime.utc(2026, 12, 20, 9);

Map<String, dynamic> _raw(String id) =>
    jsonDecode(
          File('content/v1/${id.split('-').first}/$id.json').readAsStringSync(),
        )
        as Map<String, dynamic>;

V1Lesson _lesson(String id) => V1Lesson.fromJson(_raw(id));

final class _Flow implements TestFlowProgress {
  final Map<int, TestSectionResult> parts = {};
  @override
  Future<Map<int, TestSectionResult>> load(String lessonId) async =>
      Map.of(parts);
  @override
  Future<TestSectionResult> record(
    String lessonId,
    int index, {
    required bool passed,
    DateTime? at,
  }) async => parts[index] = mergeSectionResult(
    parts[index],
    TestSectionResult(index: index, passed: passed, at: at ?? _day),
  );
}

final class _Checks implements V1LessonChecks {
  final Map<String, V1LessonCheck> checks = {};
  @override
  Future<Map<String, V1LessonCheck>> load() async => Map.of(checks);
  @override
  Future<V1LessonCheck> record(
    String lessonId,
    V1CheckEvidence evidence, {
    DateTime? at,
  }) async => checks[lessonId] = mergeLessonCheck(
    checks[lessonId],
    V1LessonCheck(lessonId: lessonId, evidence: evidence, at: at ?? _day),
  );
}

String _text(WidgetTester t, String key) =>
    t.widget<Text>(find.byKey(Key(key))).data!;

String _progress(int done) => TestFlowCopy.ownProgress.$1
    .replaceAll('{v0}', '$done')
    .replaceAll('{v1}', '5');

void _tall(WidgetTester t, {double width = 800, double height = 4000}) {
  t.view.physicalSize = Size(width, height);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

Future<void> _tap(WidgetTester t, String key) async {
  final target = find.byKey(Key(key));
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target);
  await t.pumpAndSettle();
}

/// Ticks every item of the open part and says it is done.
Future<void> _tickPart(WidgetTester t, V1TestSection part) async {
  for (var i = 0; i < part.items.length; i++) {
    await _tap(t, 'test-flow-self-$i');
  }
  await _tap(t, 'test-flow-self-done');
}

/// Closes a part whose result goes to the disk: the busy sign turns until the
/// write is done, so nothing settles.
Future<void> _close(WidgetTester t, String key) async {
  final target = find.byKey(Key(key));
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target);
  await t.pump();
}

/// Real time for a second write that must not come.
Future<void> _wait(WidgetTester t) async {
  for (var i = 0; i < 20; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await t.pump();
  }
}

/// The lessons a missed part sends back to.
const _wayBack = {
  'gtr-s1-test': [
    'gtr-s1-m01-04',
    'gtr-s1-m02-10',
    'gtr-s1-m04-06',
    'gtr-s1-m04-11',
    'gtr-s1-m01-13',
  ],
  'gtr-s2-test': [
    'gtr-s2-m05-13',
    'gtr-s2-m06-13',
    'gtr-s2-m08-10',
    'gtr-s2-m09-13',
    'gtr-s2-m09-08',
  ],
  'gtr-s3-test': [
    'gtr-s3-m10-12',
    'gtr-s3-m11-12',
    'gtr-s3-m12-12',
    'gtr-s3-m13-11',
    'gtr-s3-m14-12',
  ],
  'gtr-s4-test-a': [
    'gtr-s4-m16-11',
    'gtr-s4-m17-10',
    'gtr-s4-m18-10',
    'gtr-s4-m19a-05 gtr-s4-m19a-06',
    'gtr-s4-m19a-13 gtr-s4-m19a-17',
  ],
  'gtr-s4-test-b': [
    'gtr-s4-m16-11',
    'gtr-s4-m17-10',
    'gtr-s4-m18-10',
    'gtr-s4-m19b-05 gtr-s4-m19b-06 gtr-s4-m19b-07',
    'gtr-s4-m19b-18',
  ],
};

void main() {
  final catalog = V1CourseCatalog([
    for (final f in Directory('content/v1/gtr').listSync())
      if (f is File && f.path.endsWith('.json'))
        V1Lesson.fromJson(jsonDecode(f.readAsStringSync())),
  ]);

  setUpAll(() async {
    await RustLib.init(
      externalLibrary: ExternalLibrary.open(
        rustHostLibraryPath('ostinato_native'),
      ),
    );
    await loadRealFonts();
    await prepareRootTranslations();
  });
  tearDownAll(RustLib.dispose);
  setUp(() async {
    RustDrills.shared = RustDrills();
    await RustDrills.shared.load();
  });
  tearDown(() => RustDrills.shared = RustDrills());

  group('files', () {
    test('five parts each, and each names the lessons that teach it', () {
      for (final id in _five) {
        final practice = _lesson(id).practice;
        expect(practice.sections, hasLength(5), reason: id);
        for (final s in practice.sections) {
          expect(s.kind, V1SectionKind.selfCheck, reason: id);
          expect(s.required, isFalse, reason: id);
        }
        expect(
          [for (final s in practice.sections) s.goBack.join(' ')],
          _wayBack[id],
          reason: id,
        );
        expect(catalog.lesson(id)!.isOwnCheckTest, isTrue);
        expect(catalog.lesson(id)!.passable, isFalse);
        expect(catalog.lesson(id)!.requiredParts, (
          measured: 0,
          answered: 0,
        ), reason: id);
      }
    });

    test('a test without a required part: only when the learner checks every '
        'part; its questions are allowed', () {
      List<dynamic> sections(Map<String, dynamic> body) =>
          (body['practice'] as Map<String, dynamic>)['sections'] as List;
      expect(_lesson(_s1).practice.sections[4].drill, isNotNull);

      // A judged part among them that nothing requires.
      final judged = _raw(_s1);
      (sections(judged)[4] as Map<String, dynamic>)
        ..['kind'] = 'drill'
        ..remove('items');
      expect(() => V1Lesson.fromJson(judged), throwsFormatException);
      (sections(judged)[4] as Map<String, dynamic>)['required'] = true;
      expect(V1Lesson.fromJson(judged).practice.sections, hasLength(5));

      // An own check can still not be required, nor be empty.
      final required = _raw(_s1);
      (sections(required)[0] as Map<String, dynamic>)['required'] = true;
      expect(() => V1Lesson.fromJson(required), throwsFormatException);
      final empty = _raw(_s1);
      (sections(empty)[4] as Map<String, dynamic>)['items'] = <Object>[];
      expect(() => V1Lesson.fromJson(empty), throwsFormatException);
    });
  });

  for (final id in _five) {
    testWidgets('$id: left after two parts, taken up with the other three; '
        'done, it is the own word of the learner', (t) async {
      _tall(t);
      final flow = _Flow();
      final checks = _Checks();
      final parts = _lesson(id).practice.sections;
      Future<void> openPage() async {
        await t.pumpWidget(const SizedBox());
        await t.pumpWidget(
          practiceHost(
            V1LessonReaderScreen(
              lesson: catalog.lesson(id)!,
              checks: checks,
              testFlow: flow,
              existing: checks.checks[id],
              courseState: V1CourseState(catalog, const {}, const {}),
            ),
          ),
        );
        await t.pumpAndSettle();
        await _tap(t, 'v1-reader-test-flow');
      }

      await openPage();
      expect(find.text(TestFlowCopy.own.$1), findsOneWidget);
      expect(_text(t, 'test-flow-result'), _progress(0));
      // Any part may come first.
      await _tap(t, 'test-flow-part-3');
      expect(
        t
            .widget<FilledButton>(find.byKey(const Key('test-flow-self-done')))
            .onPressed,
        isNull,
        reason: 'nothing is done before every line is ticked',
      );
      await _tickPart(t, parts[3]);
      await _tap(t, 'test-flow-continue');
      expect(find.text(parts[0].items.first.en), findsOneWidget);
      await _tickPart(t, parts[0]);
      expect(flow.parts.keys, unorderedEquals([0, 3]));
      expect(checks.checks, isEmpty);

      // Later: only the other three are asked.
      await openPage();
      expect(_text(t, 'test-flow-result'), _progress(2));
      for (final i in [0, 3]) {
        expect(_text(t, 'test-flow-status-$i'), TestFlowCopy.partSelfDone.$1);
        await _tap(t, 'test-flow-part-$i');
        expect(find.byKey(const Key('test-flow-self-done')), findsNothing);
      }
      for (final i in [1, 2, 4]) {
        expect(checks.checks, isEmpty);
        await _tap(t, 'test-flow-continue');
        expect(find.text(parts[i].items.first.en), findsOneWidget);
        await _tickPart(t, parts[i]);
      }
      expect(find.byKey(const Key('test-flow-continue')), findsNothing);
      expect(_text(t, 'test-flow-result'), V1CourseCopy.readerDoneSelf.$1);
      expect(find.text(TestFlowCopy.resultAnswered.$1), findsNothing);
      expect(checks.checks[id]!.evidence, V1CheckEvidence.selfReport);

      // On the page: done by the own word, not a passed test.
      await t.tap(find.byType(BackButton));
      await t.pumpAndSettle();
      final l = catalog.lesson(id)!;
      final state = V1CourseState(catalog, const {}, checks.checks);
      expect(state.status(l), V1LessonStatus.heldSelfReported);
      expect(state.gateClear(l), V1GateClear.selfReported);
      final gates = {for (final u in catalog.units) ...u.requiredGateIds};
      expect(
        _text(t, 'v1-reader-status'),
        // The end of the free level also says what comes next.
        startsWith(
          gates.contains(id)
              ? V1CourseCopy.readerHeldDone.$1
              : V1CourseCopy.readerDoneSelf.$1,
        ),
      );
    });
  }

  test('what was saved before the parts existed keeps its worth', () {
    for (final id in _five) {
      final l = catalog.lesson(id)!;
      final old = V1LessonCheck(
        lessonId: id,
        evidence: V1CheckEvidence.selfReport,
        at: _day,
      );
      final before = V1CourseState(catalog, const {}, {id: old});
      expect(before.status(l), V1LessonStatus.heldSelfReported, reason: id);
      expect(before.gateClear(l), V1GateClear.selfReported, reason: id);
      final next = [
        for (final u in catalog.units)
          if (u.requiredGateIds.contains(id)) u.id,
      ];
      for (final u in next) {
        expect(before.units[u], V1UnitOpen.openNotMeasured, reason: '$id $u');
      }
      // Parts done now are the same word again: the first record stays.
      expect(
        mergeLessonCheck(
          old,
          V1LessonCheck(
            lessonId: id,
            evidence: V1CheckEvidence.selfReport,
            at: _day.add(const Duration(days: 3)),
          ),
        ),
        same(old),
      );
    }
  });

  group('on the disk', () {
    late Directory dir;
    final messenger =
        TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
    setUp(() {
      dir = Directory.systemTemp.createTempSync('o2116p3');
      messenger.setMockMethodCallHandler(_channel, (_) async => dir.path);
    });
    tearDown(() {
      messenger.setMockMethodCallHandler(_channel, null);
      dir.deleteSync(recursive: true);
    });

    File file(String name) => File('${dir.path}/accounts/$_user/$name');

    // Straight from the disk: a store would wait in the screen's queue.
    Map<String, dynamic>? json(String name) => file(name).existsSync()
        ? jsonDecode(file(name).readAsStringSync()) as Map<String, dynamic>
        : null;
    List<Map<String, dynamic>> parts() => [
      ...?((json(TestFlowStore.fileName)?['lessons'] as Map?)?[_s1] as List?)
          ?.cast<Map<String, dynamic>>(),
    ];
    List<Map<String, dynamic>> checks() => [
      ...?(json(V1LessonCheckStore.fileName)?['records'] as List?)
          ?.cast<Map<String, dynamic>>(),
    ];
    List<PracticeEntry> practised() {
      final goal = json(WeeklyGoalStore.fileName);
      return goal == null ? [] : [...WeeklyGoalData.fromJson(goal).entries];
    }

    void write(String name, Map<String, Object?> body) => file(name)
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(jsonEncode(body));

    void writeParts(Iterable<int> done) => write(TestFlowStore.fileName, {
      'schemaVersion': 1,
      'lessons': {
        _s1: [
          for (final i in done)
            TestSectionResult(
              index: i,
              passed: true,
              at: _day.add(Duration(minutes: i)),
            ).toJson(),
        ],
      },
    });

    void writeCheck(V1CheckEvidence evidence) =>
        write(V1LessonCheckStore.fileName, {
          'schemaVersion': 1,
          'records': [
            V1LessonCheck(lessonId: _s1, evidence: evidence, at: _day).toJson(),
          ],
        });

    Future<void> open(WidgetTester t, {V1LessonChecks? checks}) async {
      _tall(t);
      await t.pumpWidget(const SizedBox());
      await t.pumpWidget(
        AccountScope(
          connection: null,
          currentUserId: _user,
          child: practiceHost(
            TestFlowScreen(
              lesson: _lesson(_s1),
              store: TestFlowStore(accountUserId: _user),
              checks: checks ?? V1LessonCheckStore(accountUserId: _user),
            ),
          ),
        ),
      );
      await pumpUntilTrue(
        t,
        () => find.byKey(const Key('test-flow-result')).evaluate().isNotEmpty,
        'the parts',
      );
    }

    testWidgets('all parts are stored but the last word is not: opening the '
        'test writes it with the time of its last part', (t) async {
      writeParts([0, 1, 2, 3, 4]);
      await open(t);
      expect(checks(), hasLength(1));
      final saved = V1LessonCheck.fromJson(checks().single);
      expect(saved.evidence, V1CheckEvidence.selfReport);
      expect(saved.at, _day.add(const Duration(minutes: 4)));
      expect(saved.criteria, isNull);
    });

    testWidgets('one part is missing: nothing is written', (t) async {
      writeParts([0, 1, 2, 4]);
      await open(t);
      expect(_text(t, 'test-flow-result'), _progress(4));
      expect(checks(), isEmpty);
    });

    for (final old in [V1CheckEvidence.selfReport, V1CheckEvidence.drillPass]) {
      testWidgets('an older ${old.name} is not changed by the parts', (
        t,
      ) async {
        writeCheck(old);
        final before = file(V1LessonCheckStore.fileName).readAsStringSync();
        await open(t);
        expect(_text(t, 'test-flow-result'), _progress(0));
        writeParts([0, 1, 2, 3, 4]);
        await open(t);
        expect(_text(t, 'test-flow-result'), V1CourseCopy.readerDoneSelf.$1);
        expect(file(V1LessonCheckStore.fileName).readAsStringSync(), before);
      });
    }

    testWidgets('the questions of part 5: one practice for the week, and the '
        'part says they were answered', (t) async {
      await open(t);
      await _tap(t, 'test-flow-part-4');
      await _tap(t, 'test-flow-self-drill');
      final session = t
          .state<DrillScreenState>(find.byType(DrillScreen))
          .session;
      while (!session.finished) {
        await _tap(t, 'drill-option-${session.current.answer}');
        await _tap(t, 'drill-next');
      }
      await _close(t, 'drill-back');
      await pumpUntilTrue(t, () => parts().isNotEmpty, 'the part');
      await pumpUntilTrue(t, () => practised().isNotEmpty, 'the practice');
      await pumpUntilTrue(
        t,
        () => find.byKey(const Key('test-flow-status-4')).evaluate().isNotEmpty,
        'the parts',
      );
      await _wait(t);
      expect(practised(), hasLength(1));
      expect(
        TestSectionResult.fromJson(parts().single).criteria,
        practiceCriteriaVersion,
      );
      expect(_text(t, 'test-flow-status-4'), DrillCopy.statusPassed.$1);
      expect(checks(), isEmpty);
    });

    testWidgets('the same part ticked: one practice, and it says it was the '
        'own check', (t) async {
      await open(t);
      await _tap(t, 'test-flow-part-4');
      await _tap(t, 'test-flow-self-0');
      await _close(t, 'test-flow-self-done');
      await pumpUntilTrue(t, () => parts().isNotEmpty, 'the part');
      await pumpUntilTrue(t, () => practised().isNotEmpty, 'the practice');
      await pumpUntilTrue(
        t,
        () => find.byKey(const Key('test-flow-status-4')).evaluate().isNotEmpty,
        'the parts',
      );
      await _wait(t);
      expect(practised(), hasLength(1));
      expect(TestSectionResult.fromJson(parts().single).criteria, isNull);
      expect(_text(t, 'test-flow-status-4'), TestFlowCopy.partSelfDone.$1);
    });
  });

  testWidgets('14 languages, large text: the parts and each part stay on the '
      'screen and are not cut', (t) async {
    _tall(t, width: 360, height: 640);
    Future<void> show(Widget home, String tag, double scale) async {
      await t.pumpWidget(
        MaterialApp(
          theme: ostinatoTheme(),
          locale: localeForLanguageTag(tag),
          supportedLocales: appSupportedLocales,
          localizationsDelegates: appLocalizationsDelegates,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: Builder(builder: (c) => ostinatoAppBuilder(c, child)),
          ),
          home: home,
        ),
      );
      await t.pumpAndSettle();
    }

    for (final tag in overflowLanguages) {
      for (final (scale, width) in overflowCases) {
        t.view.physicalSize = Size(width, 640);
        for (final id in _five) {
          final at = '$id [$tag]/$scale/$width';
          await show(
            TestFlowScreen(
              key: ValueKey(at),
              lesson: _lesson(id),
              store: _Flow()
                ..parts[1] = TestSectionResult(
                  index: 1,
                  passed: true,
                  at: _day,
                ),
              checks: _Checks(),
            ),
            tag,
            scale,
          );
          expect(t.takeException(), isNull, reason: at);
          expect(clippedParagraphs(t), isEmpty, reason: at);
          for (final part in [0, 4]) {
            await t.scrollUntilVisible(
              find.byKey(Key('test-flow-part-$part')),
              part == 0 ? -200 : 200,
              scrollable: find.byType(Scrollable).first,
            );
            await _tap(t, 'test-flow-part-$part');
            expect(find.byKey(const Key('test-flow-self-0')), findsOneWidget);
            expect(t.takeException(), isNull, reason: '$at part $part');
            expect(clippedParagraphs(t), isEmpty, reason: '$at part $part');
            await t.tap(find.byType(BackButton));
            await t.pumpAndSettle();
          }
        }
      }
    }
  });

  testWidgets('screen reader: every target of the parts and of a part is '
      'named and large enough', (t) async {
    final handle = t.ensureSemantics();
    _tall(t, width: 360, height: 3000);
    await t.pumpWidget(
      practiceHost(
        TestFlowScreen(lesson: _lesson(_s1), store: _Flow(), checks: _Checks()),
      ),
    );
    await t.pumpAndSettle();
    await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(t, meetsGuideline(androidTapTargetGuideline));
    await _tap(t, 'test-flow-part-4');
    await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(t, meetsGuideline(androidTapTargetGuideline));
    handle.dispose();
  });

  testWidgets('largest text: a line is ticked by its words or its box, and is '
      'one control for a screen reader', (t) async {
    final handle = t.ensureSemantics();
    _tall(t, width: 320, height: 3000);
    t.platformDispatcher.textScaleFactorTestValue = iosLargestText;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await t.pumpWidget(
      practiceHost(
        TestFlowScreen(lesson: _lesson(_s1), store: _Flow(), checks: _Checks()),
      ),
    );
    await t.pumpAndSettle();
    await _tap(t, 'test-flow-part-0');
    final line = find.byKey(const Key('test-flow-self-0'));
    final box = find.descendant(of: line, matching: find.byType(Checkbox));
    bool ticked() => t.widget<Checkbox>(box).value!;
    bool done() =>
        t
            .widget<FilledButton>(find.byKey(const Key('test-flow-self-done')))
            .onPressed !=
        null;
    final words = _lesson(_s1).practice.sections[0].items.single.en;
    expect(t.getTopLeft(box).dy, greaterThan(t.getCenter(find.text(words)).dy));
    expect(ticked(), isFalse);
    await t.tap(find.text(words));
    await t.pumpAndSettle();
    expect((ticked(), done()), (true, true));
    await t.tap(box);
    await t.pumpAndSettle();
    expect((ticked(), done()), (false, false));
    expect(
      t.getSemantics(line),
      isSemantics(
        label: words,
        hasCheckedState: true,
        isChecked: false,
        hasTapAction: true,
      ),
    );
    await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(t, meetsGuideline(androidTapTargetGuideline));
    handle.dispose();
  });
}
