// O2-085-T2: "My path" shows one real best attempt, or three separate highs
// with a label each; never the three highs as one result. The rule: section 6
// of docs/sync/O2-086-D-record-fields.md.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/account_connection.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/design/ostinato_theme.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/practice_record_parts.dart';
import 'package:ostinato/app/practice/loop/shown_best.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';
import 'package:ostinato/app/progress_export.dart';
import 'package:ostinato/app/stage/listening_off_store.dart';
import 'package:ostinato/app/stage/path_layer.dart';
import 'package:ostinato/app/stage/path_summary.dart';
import 'package:ostinato/app/stage/stage_home_screen.dart';
import 'package:ostinato/app/stage/stage_suggestion.dart';
import 'package:permission_handler/permission_handler.dart';

import 'support/localized_widget_ready.dart';
import 'support/pump_until.dart';
import 'support/ux_05f_rig.dart';

const _id = 'gtr-s1-m01-01';
const _account = '00000000-0000-4000-8000-000000000001';
final _day = DateTime.utc(2026, 12, 22);

/// 20 notes unless told otherwise.
BestAttempt _try({
  int criteria = 1,
  bool passed = true,
  int bpm = 90,
  int correct = 17,
  int different = 3,
  int unheard = 0,
}) => BestAttempt(
  criteria: criteria,
  passed: passed,
  bpm: bpm,
  correct: correct,
  different: different,
  unheard: unheard,
  at: _day,
);

V1PracticeRecord _rec({
  String id = _id,
  double? heard,
  double? acc,
  int? bpm,
  List<BestAttempt> bests = const [],
}) => V1PracticeRecord(
  lessonId: id,
  runs: 3,
  bestHeard: heard,
  bestAccuracy: acc,
  bestBpm: bpm,
  bests: bests,
  lastRunAt: _day,
);

/// Three highs that no single run reached: 60 bpm with 100 %, 120 with 85 %.
V1PracticeRecord _oldHighs({List<BestAttempt> bests = const []}) =>
    _rec(heard: 1, acc: 1, bpm: 120, bests: bests);

void _isHighs(V1PracticeRecord r) {
  final b = ShownBest.of(r);
  expect(b, isA<ShownHighs>());
  b as ShownHighs;
  expect(
    (b.heard, b.accuracy, b.bpm),
    (r.bestHeard, r.bestAccuracy, r.bestBpm),
  );
}

ShownAttempt _isAttempt(V1PracticeRecord r, BestAttempt a) {
  final b = ShownBest.of(r);
  expect(b, isA<ShownAttempt>());
  expect((b as ShownAttempt).attempt, same(a));
  return b;
}

void main() {
  late V1CourseCatalog catalog;
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await prepareRootTranslations();
    catalog = catalog05f();
  });

  group('the rule', () {
    test('no run and no attempt: empty highs, no number', () {
      final b = ShownBest.of(const V1PracticeRecord(lessonId: _id));
      expect((b as ShownHighs).isEmpty, isTrue);
    });

    test('only old highs: the highs', () => _isHighs(_oldHighs()));

    test('passed but slower than the old tempo: the highs stay', () {
      _isHighs(_oldHighs(bests: [_try(bpm: 119)]));
    });

    test('faster but not passed: the highs stay', () {
      _isHighs(_oldHighs(bests: [_try(passed: false, bpm: 140, correct: 8)]));
    });

    test('passed at the old tempo or faster: the attempt', () {
      for (final bpm in [120, 121]) {
        final a = _try(bpm: bpm);
        final shown = _isAttempt(_oldHighs(bests: [a]), a);
        expect((shown.bpm, shown.accuracy, shown.heard), (bpm, .85, 1.0));
        expect(shown.belowHighs, isTrue, reason: '100 % was shown before');
      }
    });

    test('no old tempo: any whole run, also one that was not passed', () {
      final a = _try(passed: false, correct: 8, different: 8, unheard: 4);
      final shown = _isAttempt(_rec(heard: .8, acc: .5, bests: [a]), a);
      expect((shown.passed, shown.accuracy, shown.heard), (false, .5, .8));
      expect(shown.belowHighs, isFalse);
    });

    test('nothing decided: no accuracy; lower than an old accuracy', () {
      final a = _try(passed: false, correct: 0, different: 0, unheard: 9);
      final shown = _isAttempt(_rec(heard: .9, acc: .5, bests: [a]), a);
      expect((shown.accuracy, shown.heard), (null, 0.0));
      expect(shown.belowHighs, isTrue);
      // O2-070: an accuracy no well heard run stands behind is no high.
      final unheard = _isAttempt(_rec(heard: 0, acc: .5, bests: [a]), a);
      expect(unheard.belowHighs, isFalse);
    });

    test('the newest version decides; an older one never steps in', () {
      final old = _try(bpm: 120);
      final slow = _try(criteria: 2, bpm: 80);
      _isHighs(_oldHighs(bests: [old, slow]));
      final failed = _try(criteria: 2, passed: false, correct: 2);
      _isAttempt(_rec(acc: .9, bests: [old, failed]), failed);
      final fast = _try(criteria: 2, bpm: 125);
      _isAttempt(_oldHighs(bests: [old, fast]), fast);
      // Only an attempt of an older version: it is the newest there is.
      _isAttempt(_oldHighs(bests: [old]), old);
    });

    test('lower is judged on the whole percent the screen shows', () {
      final a = _try(correct: 17, different: 3);
      expect(
        _isAttempt(_rec(acc: .8549, heard: 1, bests: [a]), a).belowHighs,
        isFalse,
      );
      expect(
        _isAttempt(_rec(acc: .856, heard: 1, bests: [a]), a).belowHighs,
        isTrue,
      );
    });

    test('a faster pass replaces the highs of an older app\'s file', () {
      final old = V1PracticeRecord.fromFormat1({
        'lessonId': _id,
        'runs': 4,
        'bestAccuracy': 1.0,
        'bestHeard': 1.0,
        'bestBpm': 60,
        'evidence': 'measured_practice',
      });
      _isHighs(old);
      final copy = V1PracticeRecord.fromJson(
        jsonDecode(
              jsonEncode({
                ...old.toJson(),
                'bestBpm': 90,
                'bests': [_try().toJson()],
              }),
            )
            as Map<String, dynamic>,
      );
      expect((ShownBest.of(copy) as ShownAttempt).accuracy, .85);
      expect(copy.bestAccuracy, 1, reason: 'the stored highs do not change');
    });
  });

  group('the other readers', () {
    test('the suggestion judges the numbers that are shown', () {
      // A looped run had 100 %, the best whole run 40 %.
      final a = _try(passed: false, correct: 8, different: 12);
      expect(
        missFromRecord(_rec(heard: 1, acc: 1, bests: [a])),
        StageMissKind.different,
      );
      final quiet = _try(passed: false, correct: 8, different: 0, unheard: 12);
      expect(
        missFromRecord(_rec(heard: 1, acc: 1, bests: [quiet])),
        StageMissKind.unheard,
      );
      expect(
        missFromRecord(_rec(heard: .5, acc: 1)),
        StageMissKind.unheard,
        reason: 'only highs: as before',
      );
    });

    test('the copy holds both, says which is which, and reads back', () {
      final r = _oldHighs(bests: [_try(), _try(criteria: 2)]);
      final text = ProgressExport(
        createdAt: _day,
        practice: {
          _id: r,
          'gtr-s1-m01-02': _rec(id: 'gtr-s1-m01-02', acc: .5),
        },
      ).encode();
      final rows = (jsonDecode(text) as Map)['practice'] as List;
      expect((rows.first as Map)['bests'], [
        for (final b in r.bests) b.toJson(),
      ]);
      expect((rows.first as Map)['bestAccuracy'], 1);
      expect((rows.last as Map).containsKey('bests'), isFalse);
      final back = ProgressExport.decode(text);
      expect(back.encode(), text, reason: 'the copy card checks this');
      expect(back.practice[_id]!.bests, hasLength(2));
      _isHighs(back.practice[_id]!);
    });
  });

  group('My path', () {
    Future<void> show(
      WidgetTester t,
      List<V1PracticeRecord> records, {
      String tag = 'en',
      double scale = 1,
    }) async {
      t.view.physicalSize = const Size(360, 3000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final data = PathLayerData(
        catalog,
        pathSummary(catalog, {
          for (final r in records) r.lessonId: r,
        }, const {}),
        null,
      );
      await t.pumpWidget(
        MaterialApp(
          theme: ostinatoTheme(),
          locale: localeForLanguageTag(tag),
          supportedLocales: appSupportedLocales,
          localizationsDelegates: appLocalizationsDelegates,
          builder: (c, child) => MediaQuery(
            data: MediaQuery.of(
              c,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Scaffold(body: PathLayer(load: () async => data)),
        ),
      );
      await waitForLocalizedFixture(
        t,
        languageTag: tag,
        anchor: find.byType(PathLayer),
        reason: tag,
      );
      await t.pumpAndSettle();
      await t.ensureVisible(_row(records.first.lessonId));
      await t.pump();
    }

    testWidgets('an attempt: one named run under the shared heads', (t) async {
      await show(t, [
        _oldHighs(bests: [_try(bpm: 120, unheard: 5)]),
      ]);
      expect(_texts(_row(_id)).skip(1), [
        'PLAYED ×3 · Fastest passed run ♩=120',
        '80%',
        '85%',
      ]);
      expect(_head, findsOneWidget);
      expect(_note('highs'), findsNothing);
      expect(
        (t.widget<Text>(_note('run'))).data,
        startsWith('Where a row names a run, heard and accuracy are both'),
      );
      expect(
        t.getSemantics(_row(_id)).label,
        allOf(contains('Heard: 80%'), contains('Accuracy: 85%')),
      );
    });

    testWidgets('no old tempo, not passed: says so', (t) async {
      await show(t, [
        _rec(
          heard: 1,
          acc: .4,
          bests: [_try(passed: false, correct: 8, different: 12)],
        ),
      ]);
      expect(_texts(_row(_id)).skip(1), [
        'PLAYED ×3 · Best full run so far ♩=90, not passed',
        '100%',
        '40%',
      ]);
      expect(_note('run'), findsNothing, reason: 'no number went down');
    });

    testWidgets('THE GUARD: highs are never one result', (t) async {
      // Every record whose attempt must not be shown, at each text size.
      final cases = {
        'only highs': _oldHighs(),
        'slower': _oldHighs(bests: [_try(bpm: 60, correct: 20, different: 0)]),
        'not passed': _oldHighs(bests: [_try(passed: false, bpm: 140)]),
        'older version': _oldHighs(
          bests: [_try(bpm: 120), _try(criteria: 2, bpm: 80)],
        ),
      };
      for (final MapEntry(key: name, value: r) in cases.entries) {
        for (final scale in [1.0, 3.0]) {
          await show(t, [r], scale: scale);
          final why = '$name x$scale';
          // Each number has its own label, and each label says "highest" or
          // "best tempo"; nothing calls the three one run.
          expect(_texts(_row(_id)).skip(1), [
            'PLAYED ×3 · Best tempo ♩=120',
            'Heard (highest)',
            '100%',
            'Accuracy (highest)',
            '100%',
          ], reason: why);
          // A screen reader hears each label before its value.
          expect(
            t.getSemantics(_row(_id)).label,
            allOf(
              matches(RegExp(r'Heard \(highest\)\s+100%')),
              matches(RegExp(r'Accuracy \(highest\)\s+100%')),
            ),
            reason: why,
          );
          // No shared column heads over them.
          expect(_head, findsNothing, reason: why);
          expect(
            t.widget<Text>(_note('highs')).data,
            contains('can come from different runs'),
            reason: why,
          );
          expect(_note('run'), findsNothing, reason: why);
          await t.pumpWidget(const SizedBox());
        }
      }
    });

    testWidgets('both kinds on one page keep their own labels', (t) async {
      final other = catalog.lessons[1].id;
      await show(t, [
        _oldHighs(),
        _rec(id: other, heard: 1, acc: .85, bpm: 90, bests: [_try()]),
      ]);
      expect(_texts(_row(_id)), contains('Accuracy (highest)'));
      expect(
        _texts(_row(other)),
        contains('PLAYED ×3 · Fastest passed run ♩=90'),
      );
      expect(_head, findsOneWidget);
      expect(_note('highs'), findsOneWidget);
      expect(_note('run'), findsNothing);
    });

    testWidgets('highs without a tempo: the note asks for no tempo', (t) async {
      await show(t, [_rec(heard: .9, acc: .8)]);
      expect(_texts(_row(_id))[1], 'PLAYED ×3');
      expect(_note('highs'), findsNothing);
      expect(
        t.widget<Text>(_note('highs-no-tempo')).data,
        allOf(contains('Play one full run'), isNot(contains('tempo'))),
      );
    });

    testWidgets('Arabic: label and value start at the right', (t) async {
      for (final scale in [1.0, 2.0]) {
        await show(t, [_oldHighs()], tag: 'ar', scale: scale);
        final heard = find.byKey(
          const Key('stage-history-heard-$_id'),
          skipOffstage: false,
        );
        expect(
          t.getRect(heard).right,
          closeTo(t.getRect(_row(_id)).right, .5),
          reason: 'x$scale',
        );
        await t.pumpWidget(const SizedBox());
      }
    });

    testWidgets('O2-070: a heard share under the bar never reads as the bar', (
      t,
    ) async {
      await show(t, [_rec(heard: 39 / 49, acc: .5)]);
      expect(_texts(_row(_id)), allOf(contains('79%'), contains('–')));
    });

    testWidgets('a run without any note: a dash, no highs note', (t) async {
      await show(t, [_rec()]);
      expect(_texts(_row(_id)).where((s) => s == '–'), hasLength(2));
      expect(_note('highs'), findsNothing);
      expect(_note('highs-no-tempo'), findsNothing);
    });

    for (final tag in ostinatoSupportedLocales.map(canonicalLanguageTag)) {
      testWidgets('$tag: both kinds fit at x1, x1.3, x2 and x3', (t) async {
        final ids = [for (final l in catalog.lessons.take(3)) l.id];
        for (final scale in [1.0, 1.3, 2.0, 3.0]) {
          await show(
            t,
            [
              _oldHighs(),
              _rec(id: ids[1], heard: 1, acc: 1, bests: [_try(bpm: 120)]),
              _rec(id: ids[2], bests: [_try(passed: false, bpm: 120)]),
            ],
            tag: tag,
            scale: scale,
          );
          final why = '$tag x$scale';
          expect(t.takeException(), isNull, reason: why);
          for (final f in [_note('run'), _note('highs'), ...ids.map(_row)]) {
            expect(f, findsOneWidget, reason: why);
            final box = t.getRect(f);
            expect(box.left, greaterThanOrEqualTo(0), reason: why);
            expect(box.right, lessThanOrEqualTo(360), reason: why);
            expect(
              Directionality.of(t.element(f)),
              tag == 'ar' ? TextDirection.rtl : TextDirection.ltr,
            );
            for (final p in t.renderObjectList<RenderParagraph>(
              find.descendant(of: f, matching: find.byType(RichText)),
            )) {
              expect(p.text.toPlainText(), isNot(contains('{v')), reason: why);
            }
          }
          for (final id in ids) {
            // Arabic wraps each value in direction marks.
            final details = _texts(
              _row(id),
            )[1].replaceAll(RegExp('[\u2066-\u2069]'), '');
            expect(details, contains('♩=120'), reason: why);
          }
          await t.pumpWidget(const SizedBox());
        }
      });
    }
  });

  testWidgets('guest and account: each sees what its own file gives', (
    t,
  ) async {
    final dir = Directory.systemTemp.createTempSync('o2085t2');
    addTearDown(() => dir.deleteSync(recursive: true));
    Future<Directory> root() async => dir;
    String seed(String? id, V1PracticeRecord r) {
      final f = File(
        '${dir.path}/${id == null ? '' : 'accounts/$id/'}'
        'v1_practice_progress.v1.json',
      )..createSync(recursive: true);
      f.writeAsStringSync(
        jsonEncode({
          'schemaVersion': 2,
          'records': [r.toJson()],
        }),
      );
      return f.path;
    }

    final guest = seed(null, _oldHighs());
    final before = File(guest).readAsStringSync();
    seed(_account, _oldHighs(bests: [_try(bpm: 120)]));

    final rig = Rig05f();
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final stage = StageHomeScreen(
      catalog: catalog,
      progressFactory: (id) =>
          V1PracticeProgressStore(accountUserId: id, directoryProvider: root),
      checksFactory: (id) =>
          V1LessonCheckStore(accountUserId: id, directoryProvider: root),
      controllerFactory: rig.factory,
      seed: 1,
      setupStore: MemorySetupProfileStore(),
      listeningOffStore: MemoryListeningOffStore(),
      micStatus: () async => PermissionStatus.granted,
      weeklyGoalLoader: () async => null,
    );
    for (final (id, label, note) in [
      (null, 'Accuracy (highest)', 'highs'),
      (_account, 'PLAYED ×3 · Fastest passed run ♩=120', 'run'),
    ]) {
      await t.pumpWidget(
        MaterialApp(
          key: ValueKey(id),
          theme: ostinatoTheme(),
          locale: localeForLanguageTag('en'),
          supportedLocales: appSupportedLocales,
          localizationsDelegates: appLocalizationsDelegates,
          home: AccountScope(currentUserId: id, connection: null, child: stage),
        ),
      );
      await pumpUntilTrue(
        t,
        () => find.byKey(const Key('practice-start')).evaluate().isNotEmpty,
        'the stage of $id',
      );
      await t.tap(find.byKey(const Key('stage-handle-path')));
      await pumpUntilTrue(
        t,
        () => _row(_id).evaluate().isNotEmpty,
        'the history of $id',
      );
      expect(_texts(_row(_id)), contains(label), reason: '$id');
      expect(_note(note), findsOneWidget, reason: '$id');
      await t.pumpWidget(const SizedBox());
    }
    expect(File(guest).readAsStringSync(), before, reason: 'nothing rewritten');
    await dispose05f(t, rig);
  });
}

final _head = find.byKey(const Key('stage-history-head'), skipOffstage: false);
Finder _row(String id) =>
    find.byKey(Key('stage-history-row-$id'), skipOffstage: false);
Finder _note(String name) =>
    find.byKey(Key('stage-history-note-$name'), skipOffstage: false);
List<String> _texts(Finder of) => [
  for (final e
      in find
          .descendant(
            of: of,
            matching: find.byType(Text, skipOffstage: false),
            skipOffstage: false,
          )
          .evaluate())
    (e.widget as Text).data!,
];
