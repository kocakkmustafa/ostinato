// O2-142: a learner of release 1.0.2 updates the app. Their catalogue (the
// frozen snapshot) becomes today's `content/v1`: what they passed, opened and
// half finished stays, and nothing is counted twice.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_practice_list_screen.dart';
import 'package:ostinato/app/test_flow/test_flow_copy.dart';
import 'package:ostinato/app/test_flow/test_flow_screen.dart';
import 'package:ostinato/app/test_flow/test_flow_store.dart';

import 'support/level_cases.dart';
import 'support/listening_vectors.dart' show Json;
import 'support/practice_host.dart';
import 'support/pump_until.dart';

const _courses = ['ear', 'gtr'];
const _test = 'ear-s1-test';

Json _raw(String id) =>
    jsonDecode(
          File('content/v1/${id.split('-').first}/$id.json').readAsStringSync(),
        )
        as Json;

V1CourseCatalog _now(String course) => V1CourseCatalog([
  for (final f in Directory('content/v1/$course').listSync())
    if (f is File && f.path.endsWith('.json'))
      V1Lesson.fromJson(jsonDecode(f.readAsStringSync())),
], course: course);

/// What a learner of 1.0.2 has when [done] are finished as well as they can
/// be: no result names the rules it was measured with yet.
V1CourseState _learner(V1CourseCatalog catalog, Iterable<V1CourseLesson> done) {
  final records = <String, Object>{}, checks = <String, Object>{};
  for (final l in done) {
    if (l.availability == V1LessonAvailability.measured) {
      records[l.id] = [2, true, false];
    } else {
      final evidence = l.availability == V1LessonAvailability.tuner
          ? V1CheckEvidence.tunerCheck
          : l.hasTestFlow
          ? V1CheckEvidence.testPass
          : l.drillReady
          ? V1CheckEvidence.drillPass
          : V1CheckEvidence.selfReport;
      checks[l.id] = [evidence.json, 0, null];
    }
  }
  return V1CourseState(catalog, recordsOf(records), checksOf(checks));
}

V1CourseState _moved(V1CourseState before, V1CourseCatalog now) =>
    V1CourseState(now, before.records, before.checks);

List<String> _open(V1CourseState s) => [
  for (final MapEntry(:key, :value) in s.units.entries)
    if (value != V1UnitOpen.locked) key,
];

final class _NoRuns implements V1PracticeProgress {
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
  }) => throw UnimplementedError();
}

void main() {
  final now = {for (final c in _courses) c: _now(c)};

  group('catalogue', () {
    for (final course in _courses) {
      final old = snapshotCatalog(release, course), next = now[course]!;

      test('$course: every lesson of 1.0.2 is still there, in its unit', () {
        for (final l in old.lessons) {
          expect(next.lesson(l.id)?.unitId, l.unitId, reason: l.id);
        }
      });

      test('$course: a test keeps the place of each part', () {
        for (final l in old.lessons.where((l) => l.hasTestFlow)) {
          final before = l.lesson.practice.sections;
          final after = next.lesson(l.id)!.lesson.practice.sections;
          expect(
            [for (final p in after.take(before.length)) (p.kind, p.required)],
            [for (final p in before) (p.kind, p.required)],
            reason: l.id,
          );
        }
      });
    }

    test('a gate that moved since 1.0.2 has its former gate on the list', () {
      final moved = <String, String>{};
      for (final course in _courses) {
        for (final u in snapshotCatalog(release, course).units) {
          final gates = now[course]!.unit(u.id)!.requiredGateIds;
          for (final gone in u.requiredGateIds.toSet().difference({...gates})) {
            moved[u.id] = gone;
          }
        }
      }
      expect(moved, V1CourseCatalog.formerGates);
    });
  });

  group('state', () {
    for (final course in _courses) {
      final old = snapshotCatalog(release, course), next = now[course]!;

      test('$course: with best results, at any point of the course, nothing '
          'done or open is lost', () {
        for (var i = 0; i <= old.lessons.length; i++) {
          final before = _learner(old, old.lessons.take(i));
          final after = _moved(before, next);
          final at = i == 0 ? 'start' : old.lessons[i - 1].id;
          expect(_open(after), containsAll(_open(before)), reason: at);
          for (final l in old.lessons.take(i)) {
            final (was, isNow) = (before.status(l), next.lesson(l.id)!);
            expect(after.status(isNow), was, reason: '$at: ${l.id}');
          }
        }
      });

      test('$course: only the gates passed, the same', () {
        final gates = [for (final u in old.units) u.gate];
        for (var i = 0; i <= gates.length; i++) {
          final before = _learner(old, gates.take(i));
          expect(_open(_moved(before, next)), containsAll(_open(before)));
        }
      });

      test('$course: a lesson counts once in the progress of its unit', () {
        final before = _learner(old, old.lessons);
        final after = _moved(before, next);
        for (final u in old.units) {
          final (done, all) = after.unitProgress(next.unit(u.id)!);
          expect(done, before.unitProgress(u).$1, reason: u.id);
          expect(all, next.unit(u.id)!.lessons.length);
        }
        // Only what is new is left to do.
        expect(
          [
            for (final l in next.lessons)
              if (!after.isDone(l)) l.id,
          ],
          [
            for (final l in next.lessons)
              if (old.lesson(l.id) == null) l.id,
          ],
        );
      });
    }

    test('the two arms open together and stay apart, before and after', () {
      final old = snapshotCatalog(release, 'gtr'), next = now['gtr']!;
      Iterable<V1CourseLesson> arm(String track) =>
          old.lessons.where((l) => old.unitOf(l.id).track == track);
      final trunk = [
        for (final l in old.lessons)
          if (old.unitOf(l.id).track == null) l,
      ];
      for (final (mine, other) in [('a', 'b'), ('b', 'a')]) {
        final before = _learner(old, [...trunk, ...arm(mine)]);
        for (final (c, s) in [(old, before), (next, _moved(before, next))]) {
          int done(String track) => [
            for (final l in c.lessons)
              if (c.unitOf(l.id).track == track && s.isDone(l)) l,
          ].length;
          expect(done(mine), arm(mine).length);
          expect(done(other), 0);
          expect(s.isOpen('gtr-s4-test-$mine'), isTrue);
          expect(s.isOpen('gtr-s4-m19$other-01'), isTrue);
          expect(s.isOpen('gtr-s4-test-$other'), isFalse);
        }
      }
    });

    test('ear level 1 test: open for who opened it in 1.0.2, not for a drill '
        'passed today', () {
      V1UnitOpen open(
        String gate,
        int? criteria, [
        String evidence = 'drill_pass',
      ]) => V1CourseState(
        now['ear']!,
        const {},
        checksOf({
          gate: [evidence, 0, criteria],
        }),
      ).units[_test]!;
      expect(open('ear-s1-m04-05', null), V1UnitOpen.openEarlierProgress);
      expect(open('ear-s1-m04-05', 1), V1UnitOpen.locked);
      expect(open('ear-s1-m04-05', null, 'self_report'), V1UnitOpen.locked);
      expect(open('ear-s1-m04-08', 1), V1UnitOpen.openNotMeasured);
    });

    test('a half done test stays open, whatever opened it in 1.0.2 and '
        'whatever is passed since', () {
      final ear = now['ear']!;
      final flows = [
        for (final l in snapshotCatalog(release, 'ear').lessons)
          if (l.hasTestFlow) l.id,
      ];
      expect(flows, ['ear-s1-test', 'ear-s2-m08-06', 'ear-s2-test']);
      for (final id in flows) {
        final unit = ear.unitOf(id);
        // Its present and former gates: nothing, ticked, or the drill passed
        // today over a tick.
        final gates = [
          ...unit.requiredGateIds,
          ?V1CourseCatalog.formerGates[unit.id],
        ];
        for (final gate in <List<Object?>?>[
          null,
          ['self_report', 0, null],
          ['drill_pass', 0, 1],
        ]) {
          final checks = checksOf({
            if (gate != null)
              for (final g in gates) g: gate,
          });
          final s = V1CourseState(ear, const {}, checks, startedTests: {id});
          expect(s.isOpen(id), isTrue, reason: '$id $gate');
          expect(s.isDone(ear.lesson(id)!), isFalse);
        }
        expect(V1CourseState(ear, const {}, const {}).isOpen(id), isFalse);
      }
    });

    // Founder's decision, O2-092-R1: ticking a checkpoint that this app can
    // check opens nothing. 1.0.2 opened four units that way. The fifth, the
    // test of level 1, was opened by a tick on what is no longer its gate. A
    // test already begun stays open (above).
    test(
      'units that 1.0.2 opened by a tick on a checkpoint: an exact list',
      () {
        final closed = <String>[];
        for (final course in _courses) {
          for (final u in snapshotCatalog(release, course).units) {
            final gates = u.requiredGateIds;
            final old = snapshotCatalog(release, course);
            if (!gates.every((id) => old.lesson(id)!.selfReportable)) continue;
            final ticked = checksOf({
              for (final id in gates) id: ['self_report', 0, null],
            });
            final after = V1CourseState(now[course]!, const {}, ticked);
            if (!_open(after).contains(u.id)) closed.add(u.id);
            // The tick itself stays on record.
            // O2-096: it finishes only what no test or drill can pass.
            for (final id in gates) {
              final gate = now[course]!.lesson(id)!;
              expect(after.checks[id], isNotNull);
              expect(after.isDone(gate), !gate.passable);
            }
          }
        }
        expect(closed, [
          'ear-s1-m03',
          'ear-s1-test',
          'ear-s2-m05',
          'ear-s2-m07',
          'ear-s2-test',
        ]);
      },
    );
  });

  group('files of 1.0.2, a test half done', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('o2142'));
    tearDown(() => dir.deleteSync(recursive: true));

    Future<Directory> root() async => dir;
    File file(String name) => File('${dir.path}/$name');
    TestFlowStore flow() => TestFlowStore(directoryProvider: root);
    V1LessonCheckStore checks() => V1LessonCheckStore(directoryProvider: root);
    V1PracticeProgressStore runs() =>
        V1PracticeProgressStore(directoryProvider: root);

    String at(int minute) =>
        DateTime.utc(2026, 12, 1, 9, minute).toIso8601String();
    final sections = V1Lesson.fromJson(_raw(_test)).practice.sections;
    final required = [
      for (var i = 0; i < sections.length; i++)
        if (sections[i].required) i,
    ];
    final half = required.take(required.length ~/ 2).toList();
    final missing = required.skip(half.length).toList();

    /// Byte for byte the shapes that 1.0.2 wrote.
    void write({required List<int> passedParts, int? failedPart}) {
      file(TestFlowStore.fileName).writeAsStringSync(
        jsonEncode({
          'schemaVersion': 1,
          'lessons': {
            _test: [
              for (final i in passedParts)
                {'index': i, 'passed': true, 'at': at(i)},
              if (failedPart != null)
                {'index': failedPart, 'passed': false, 'at': at(failedPart)},
            ],
          },
        }),
      );
      file(V1LessonCheckStore.fileName).writeAsStringSync(
        '${jsonEncode({
          'schemaVersion': 1,
          'records': [
            {'lessonId': 'ear-s1-m04-05', 'evidence': 'drill_pass', 'at': at(0)},
          ],
        })}\n',
      );
      practiceProgressFile(dir).writeAsStringSync(
        '${jsonEncode({
          'schemaVersion': 1,
          'records': [
            {'lessonId': 'ear-s1-m02-01', 'runs': 4, 'bestAccuracy': 0.9, 'bestHeard': 1.0, 'bestBpm': 60, 'lastRunAt': at(0), 'passedAt': at(0), 'passedBpm': 60, 'completedAt': null, 'completedBpm': null, 'evidence': 'measured_practice'},
          ],
        })}\n',
      );
    }

    // Straight from the disk: a store would wait in the screen's queue.
    Map<String, V1LessonCheck> stored() => decodeLessonChecks(
      file(V1LessonCheckStore.fileName).readAsStringSync(),
    );

    /// Opens the test as a new screen; [ran] gets the parts that were asked.
    Future<void> open(WidgetTester t, V1Lesson lesson, List<int> ran) async {
      t.view.physicalSize = const Size(900, 3000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(const SizedBox());
      await t.pumpWidget(
        practiceHost(
          TestFlowScreen(
            lesson: lesson,
            store: flow(),
            checks: checks(),
            runPart: (_, part) async {
              ran.add(lesson.practice.sections.indexOf(part));
              return true;
            },
          ),
        ),
      );
      await pumpUntilTrue(
        t,
        () => find.byKey(const Key('test-flow-result')).evaluate().isNotEmpty,
        'the parts',
      );
    }

    final next = find.byKey(const Key('test-flow-continue'));

    Future<void> finish(WidgetTester t, V1Lesson lesson, List<int> ran) async {
      while (next.evaluate().isNotEmpty) {
        final count = ran.length;
        await t.tap(next);
        await t.pump(); // The busy view, or the old one would count.
        await pumpUntilTrue(
          t,
          () =>
              ran.length > count &&
              find.byKey(const Key('test-flow-result')).evaluate().isNotEmpty,
          'part ${count + 1} is saved',
        );
      }
    }

    testWidgets('the test is open, only the missing parts are asked, and it is '
        'passed once', (t) async {
      write(passedParts: half, failedPart: missing.first);
      expect(
        V1CourseState(now['ear']!, const {}, stored()).isOpen(_test),
        isTrue,
      );

      final lesson = V1Lesson.fromJson(_raw(_test));
      final ran = <int>[];
      await open(t, lesson, ran);
      await finish(t, lesson, ran);
      expect(ran, missing);

      final parts = decodeTestParts(
        file(TestFlowStore.fileName).readAsStringSync(),
      )[_test]!;
      expect(parts.keys, unorderedEquals(required));
      for (final i in half) {
        expect(parts[i]!.at, DateTime.parse(at(i)), reason: 'not a new result');
        expect(parts[i]!.criteria, isNull);
      }
      // Old and new parts together: no rules can be named for the whole.
      final pass = stored()[_test]!;
      expect(pass.evidence, V1CheckEvidence.testPass);
      expect(pass.criteria, isNull);

      // Opened again: nothing to do, nothing is written.
      final files = [
        for (final f in dir.listSync().whereType<File>())
          (f.path, f.readAsStringSync()),
      ];
      await open(t, lesson, ran);
      expect(next, findsNothing);
      expect(ran, missing);
      for (final (path, text) in files) {
        expect(File(path).readAsStringSync(), text);
      }
    });

    testWidgets('the course shows a half done test open though its gate was '
        'only ticked, and closed without a part', (t) async {
      final messenger = t.binding.defaultBinaryMessenger;
      const channel = MethodChannel('plugins.flutter.io/path_provider');
      messenger.setMockMethodCallHandler(channel, (_) async => dir.path);
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      t.view.physicalSize = const Size(900, 12000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      Future<IconData?> shown() async {
        await t.pumpWidget(const SizedBox());
        await t.pumpWidget(
          practiceHost(
            V1PracticeListScreen(
              course: 'ear',
              catalog: Future.value(now['ear']!),
              paidFeaturesAvailable: false,
            ),
          ),
        );
        final unit = find.byKey(
          const PageStorageKey<String>('v1-course-unit-ear-s2-test'),
        );
        await pumpUntilTrue(t, () => unit.evaluate().isNotEmpty, 'the course');
        final icon = find.descendant(of: unit, matching: find.byType(Icon));
        return t.widget<Icon>(icon.first).icon;
      }

      file(V1LessonCheckStore.fileName).writeAsStringSync(
        jsonEncode({
          'schemaVersion': 1,
          'records': [
            {
              'lessonId': 'ear-s2-m08-06',
              'evidence': 'self_report',
              'at': at(0),
            },
          ],
        }),
      );
      expect(await shown(), Icons.lock_outline);
      file(TestFlowStore.fileName).writeAsStringSync(
        jsonEncode({
          'schemaVersion': 1,
          'lessons': {
            'ear-s2-test': [
              {'index': 1, 'passed': true, 'at': at(1)},
            ],
          },
        }),
      );
      expect(await shown(), Icons.menu_book_outlined);

      // Damaged: the ear card only looks; the course sets it aside and says so.
      final parts = file(TestFlowStore.fileName)..writeAsStringSync('{');
      Set<String>? peeked;
      unawaited(flow().startedTests(peek: true).then<void>((s) => peeked = s));
      await pumpUntilTrue(t, () => peeked != null, 'the look');
      expect(peeked, isEmpty);
      expect(parts.readAsStringSync(), '{');
      expect(await shown(), Icons.lock_outline);
      expect(parts.existsSync(), isFalse);
      await pumpUntilTrue(
        t,
        () => find.byType(SnackBar).evaluate().isNotEmpty,
        'the notice',
      );
      // About the parts only: nobody is sent to reset whole progress.
      expect(find.text(TestFlowCopy.partsQuarantined.$1), findsOneWidget);
    });

    testWidgets('the course does not wait for the parts: it is shown, and the '
        'half done test opens when they are read', (t) async {
      final messenger = t.binding.defaultBinaryMessenger;
      const channel = MethodChannel('plugins.flutter.io/path_provider');
      final folder = Completer<String>();
      messenger.setMockMethodCallHandler(channel, (_) => folder.future);
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      t.view.physicalSize = const Size(900, 12000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      file(TestFlowStore.fileName).writeAsStringSync(
        jsonEncode({
          'schemaVersion': 1,
          'lessons': {
            'ear-s2-test': [
              {'index': 1, 'passed': true, 'at': at(1)},
            ],
          },
        }),
      );
      await t.pumpWidget(
        practiceHost(
          V1PracticeListScreen(
            course: 'ear',
            catalog: Future.value(now['ear']!),
            progressFactory: (_) => _NoRuns(),
            checksFactory: (_) => _NoChecks(),
            paidFeaturesAvailable: false,
          ),
        ),
      );
      await t.pumpAndSettle();
      IconData? shown() => t
          .widget<Icon>(
            find
                .descendant(
                  of: find.byKey(
                    const PageStorageKey<String>('v1-course-unit-ear-s2-test'),
                  ),
                  matching: find.byType(Icon),
                )
                .first,
          )
          .icon;
      expect(shown(), Icons.lock_outline);
      folder.complete(dir.path);
      await pumpUntilTrue(
        t,
        () => shown() == Icons.menu_book_outlined,
        'the parts are read',
      );
    });

    testWidgets('a part added at the end: only that one is asked', (t) async {
      write(passedParts: required);
      final json = _raw(_test);
      final list = (json['practice'] as Json)['sections'] as List;
      list.add(jsonDecode(jsonEncode(list[required.first])));
      // Told apart by its title.
      (list.last as Json)['title'] = {'en': 'New part', 'tr': 'Yeni bölüm'};
      final ran = <int>[];
      final lesson = V1Lesson.fromJson(json);
      await open(t, lesson, ran);
      expect(
        stored().containsKey(_test),
        isFalse,
        reason: 'not passed before the new part',
      );
      await finish(t, lesson, ran);
      expect(ran, [sections.length]);
      expect(stored()[_test]!.evidence, V1CheckEvidence.testPass);
    });

    testWidgets('the missing part was taken out: passed, dated and judged as '
        'the old parts were', (t) async {
      final last = required.last;
      expect(last, greaterThan(half.last));
      write(passedParts: [...required]..remove(last));
      final json = _raw(_test);
      final list = (json['practice'] as Json)['sections'] as List;
      list.removeRange(last, list.length);
      final ran = <int>[];
      await open(t, V1Lesson.fromJson(json), ran);
      expect(ran, isEmpty);
      final pass = stored()[_test]!;
      expect(pass.at, DateTime.parse(at(required[required.length - 2])));
      expect(pass.criteria, isNull);
    });

    testWidgets('a test that was already passed stays passed', (t) async {
      final day = DateTime.utc(2026, 12, 2);
      write(passedParts: required);
      file(V1LessonCheckStore.fileName).writeAsStringSync(
        jsonEncode({
          'schemaVersion': 1,
          'records': [
            {
              'lessonId': _test,
              'evidence': 'test_pass',
              'at': day.toIso8601String(),
            },
          ],
        }),
      );
      final json = _raw(_test);
      final list = (json['practice'] as Json)['sections'] as List;
      list.add(jsonDecode(jsonEncode(list[required.first])));
      final ran = <int>[];
      final lesson = V1Lesson.fromJson(json);
      await open(t, lesson, ran);
      await finish(t, lesson, ran);
      expect(stored()[_test]!.at, day);
    });

    test('practice runs: read any number of times, counted once', () async {
      write(passedParts: half);
      for (var i = 0; i < 3; i++) {
        expect((await runs().load())['ear-s1-m02-01']!.runs, 4);
      }
      // Another lesson is saved: the file is written in today's format.
      await checks().record('ear-s1-m01-01', V1CheckEvidence.selfReport);
      await checks().record('ear-s1-m01-01', V1CheckEvidence.selfReport);
      final all = await checks().load();
      expect(all.keys, unorderedEquals(['ear-s1-m04-05', 'ear-s1-m01-01']));
      expect(all['ear-s1-m04-05']!.at, DateTime.parse(at(0)));
      expect(all['ear-s1-m04-05']!.criteria, isNull);
      final record = (await runs().load())['ear-s1-m02-01']!;
      expect((record.runs, record.passed, record.completed), (4, true, false));
      // The first new run turns the file into today's format: 4 and 1.
      await runs().recordRun(
        'ear-s1-m02-01',
        PracticeRunSummary.of(
          score: PracticeScore.parse('4/4: q q q q'),
          outcomes: const [],
          bpm: 60,
          openBpm: 60,
          targetBpm: 60,
          timingCalibrated: false,
          completed: false,
          loopUsed: false,
          waitUsed: false,
        ),
      );
      final again = (await runs().load())['ear-s1-m02-01']!;
      expect((again.runs, again.passedAt), (5, DateTime.parse(at(0))));
    });
  });
}
