// OST-097 (DEN-AE-21) — large text (2.0 and 3.0) on a 360x640 phone: the
// "My path" history columns and the practice microphone strip must not split
// a word in the middle. No golden image (decision: a measured test instead):
// every word is measured with a TextPainter in the paragraph's own style and
// scale. A split is AVOIDABLE when the word is wider than its box while the
// block could have offered a wider one; that is what fails. (The test font is
// Ahem, one em per glyph, wider than the shipped font: a word wider than the
// whole block cannot be saved by any layout and is not counted.)
//
// OST-158: the stage body no longer overflows at 3.0 (it scrolls, see
// stage_body_fit.dart), so no layout report is set aside here any more: every
// report fails the test.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/design/widgets.dart';
import 'package:ostinato/app/design/ostinato_theme.dart';
import 'package:ostinato/app/practice/loop/practice_loop_screen.dart';
import 'package:ostinato/app/practice/loop/practice_marks.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/practice_record_parts.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';
import 'package:ostinato/app/stage/listening_off_store.dart';
import 'package:ostinato/app/stage/stage_home_screen.dart';
import 'package:permission_handler/permission_handler.dart';

import 'support/localized_widget_ready.dart';
import 'support/slow_disk.dart';
import 'support/ux_05f_rig.dart';

final class _Seeded implements V1PracticeProgress {
  _Seeded(this.records);
  final Map<String, V1PracticeRecord> records;
  @override
  Future<Map<String, V1PracticeRecord>> load() async {
    await slowDisk();
    return Map.of(records);
  }

  @override
  Future<V1PracticeRecord> recordRun(
    String id,
    PracticeRunSummary s, {
    DateTime? at,
  }) async => records[id] = (records[id] ?? V1PracticeRecord(lessonId: id))
      .withRun(s, DateTime.utc(2026, 11, 1));
}

V1PracticeRecord _rec(
  String id, {
  int runs = 1,
  double? heard,
  double? acc,
  int? bpm,
  List<BestAttempt> bests = const [],
}) => V1PracticeRecord(
  lessonId: id,
  runs: runs,
  bestHeard: heard,
  bestAccuracy: acc,
  bestBpm: bpm,
  bests: bests,
  lastRunAt: DateTime.utc(2026, 11, 1),
);

BestAttempt _attempt({required bool passed}) => BestAttempt(
  criteria: 1,
  passed: passed,
  bpm: 70,
  correct: 8,
  different: 8,
  unheard: 4,
  at: DateTime.utc(2026, 11, 1),
);

const _phone = Size(360, 640);

Future<void> _boot(
  WidgetTester t,
  Rig05f rig,
  V1CourseCatalog catalog, {
  required String tag,
  required double scale,
  Size size = _phone,
  V1PracticeProgress? progress,
}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(
    MaterialApp(
      theme: ostinatoTheme(),
      locale: localeForLanguageTag(tag),
      supportedLocales: appSupportedLocales,
      localizationsDelegates: appLocalizationsDelegates,
      builder: (c, child) => MediaQuery(
        data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: StageHomeScreen(
        catalog: catalog,
        progressFactory: (_) => progress ?? Mem05f(),
        checksFactory: (_) => Checks05f(),
        controllerFactory: rig.factory,
        seed: 1,
        setupStore: MemorySetupProfileStore(),
        listeningOffStore: MemoryListeningOffStore(),
        micStatus: () async => PermissionStatus.granted,
        weeklyGoalLoader: () async => null,
        appSettingsOpener: () async => true,
        setupOpener: (_) async {},
        settingsOpener: (_) async {},
        accountOpener: (_) async {},
        tunerOpener: (_) async {},
        earScreenBuilder: (_) => const Scaffold(body: Text('ear-screen')),
      ),
    ),
  );
  await waitForLocalizedFixture(
    t,
    languageTag: tag,
    anchor: find.byType(StageHomeScreen),
    reason: tag,
  );
  for (var i = 0; i < 6; i++) {
    await t.pump();
  }
}

/// The practice screen on its own (what the store build ships); the strip is
/// the same widget on the stage.
Future<void> _bootPractice(
  WidgetTester t,
  Rig05f rig, {
  required String tag,
  required double scale,
}) async {
  t.view.physicalSize = _phone;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(
    MaterialApp(
      theme: ostinatoTheme(),
      locale: localeForLanguageTag(tag),
      supportedLocales: appSupportedLocales,
      localizationsDelegates: appLocalizationsDelegates,
      builder: (c, child) => MediaQuery(
        data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: PracticeLoopScreen(
        lesson: V1Lesson.fromJson(
          jsonDecode(
            File('content/v1/gtr/gtr-s1-m02-02.json').readAsStringSync(),
          ),
        ),
        progress: Mem05f(),
        controllerFactory: rig.factory,
        seed: 1,
      ),
    ),
  );
  await waitForLocalizedFixture(
    t,
    languageTag: tag,
    anchor: find.byType(PracticeLoopScreen),
    reason: tag,
  );
  for (var i = 0; i < 6; i++) {
    await t.pump();
  }
}

Future<void> _settleReads(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.runAsync(() => Future<void>.delayed(Duration.zero));
    await t.pump(const Duration(milliseconds: 100));
  }
  await settleLayerLoads(t);
}

RenderParagraph _paragraph(WidgetTester t, Finder text) =>
    t.renderObject<RenderParagraph>(
      find.descendant(of: text, matching: find.byType(RichText)).first,
    );

/// Words of [p] that are wider than the box [p] got although [avail] (the
/// widest box the block could give it) was wider: those are split in the
/// middle by the line breaker for no reason.
List<String> _splitWords(RenderParagraph p, double avail) {
  final box = p.size.width;
  final out = <String>[];
  for (final w in p.text.toPlainText().split(RegExp(r'\s+'))) {
    if (w.isEmpty) continue;
    final tp = TextPainter(
      text: TextSpan(text: w, style: p.text.style),
      textDirection: p.textDirection,
      textScaler: p.textScaler,
      locale: p.locale,
    )..layout();
    if (tp.width > box + 0.01 && box < avail - 0.01) out.add(w);
    tp.dispose();
  }
  return out;
}

/// Layout reports raised while [body] runs (none is set aside). Restores the
/// previous handler.
Future<List<String>> _reports(Future<void> Function() body) async {
  final seen = <FlutterErrorDetails>[];
  final old = FlutterError.onError;
  FlutterError.onError = seen.add;
  try {
    await body();
  } finally {
    FlutterError.onError = old;
  }
  return [for (final d in seen) d.exceptionAsString()];
}

/// Same measure, on a text that is NOT in the tree (the guard of the guard).
List<String> splitWordsOf(String text, double box, double scale, double avail) {
  final out = <String>[];
  for (final w in text.split(' ')) {
    final tp = TextPainter(
      text: TextSpan(text: w, style: const TextStyle(fontSize: 10.5)),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.linear(scale),
    )..layout();
    if (tp.width > box + 0.01 && box < avail - 0.01) out.add(w);
    tp.dispose();
  }
  return out;
}

void main() {
  late V1CourseCatalog catalog;
  setUpAll(() async {
    catalog = catalog05f();
    await prepareRootTranslations();
  });
  setUp(resetAudioCaptureCoordinatorForTest);

  Future<void> down(WidgetTester t, Rig05f rig) async {
    await t.pumpWidget(const SizedBox());
    await t.runAsync(rig.audio.dispose);
  }

  test('the measure itself: a word wider than its box is reported', () {
    expect(splitWordsOf('Accuracy', 20, 3, 300), ['Accuracy']);
    expect(
      splitWordsOf('Accuracy', 20, 3, 20),
      isEmpty,
      reason: 'no wider box',
    );
    expect(splitWordsOf('ab', 200, 1, 300), isEmpty);
  });

  for (final scale in const [2.0, 3.0]) {
    for (final tag in const ['en', 'de', 'ar']) {
      testWidgets('history columns at x$scale ($tag): no avoidable word split, '
          'no layout report', (t) async {
        final rig = Rig05f();
        final a = catalog.lessons[0].id, b = catalog.lessons[1].id;
        final c = catalog.lessons[2].id;
        final reports = await _reports(() async {
          await _boot(
            t,
            rig,
            catalog,
            tag: tag,
            scale: scale,
            progress: _Seeded({
              // O2-085-T2: one row of each kind, so all three notes show.
              a: _rec(
                a,
                runs: 3,
                heard: 1,
                acc: 1,
                bpm: 70,
                bests: [_attempt(passed: true)],
              ),
              b: _rec(b, runs: 12, heard: .4, acc: .9, bpm: 120),
              c: _rec(c, runs: 2, heard: .5, acc: .6),
            }),
          );
          // OST-158: the stage body scrolls at large text; scroll to the handle.
          await t.ensureVisible(find.byKey(const Key('stage-handle-path')));
          await t.pump();
          await t.tap(find.byKey(const Key('stage-handle-path')));
          await _settleReads(t);
          final scope = find.byKey(const Key('stage-path-scroll'));
          expect(scope, findsOneWidget);
          // The block the history can use: the layer's scroll area minus its
          // 16 dp side padding.
          final avail = t.getSize(scope).width - 32;
          // The history block: the head (if the layout has one) and every row.
          final blocks = <Finder>[
            find.byKey(const Key('stage-history-head'), skipOffstage: false),
            for (final id in [a, b, c])
              find.byKey(Key('stage-history-row-$id'), skipOffstage: false),
          ];
          var texts = 0;
          for (final block in blocks) {
            if (block.evaluate().isEmpty) continue;
            final cells = find.descendant(
              of: block,
              matching: find.byType(Text),
              skipOffstage: false,
            );
            for (var i = 0; i < cells.evaluate().length; i++) {
              texts++;
              final p = _paragraph(t, cells.at(i));
              expect(
                _splitWords(p, avail),
                isEmpty,
                reason:
                    '"${p.text.toPlainText()}" box ${p.size.width} '
                    'of $avail',
              );
            }
          }
          expect(texts, greaterThan(4), reason: 'cells were measured');
          for (final note in const ['run', 'highs', 'highs-no-tempo']) {
            final text = find.byKey(
              Key('stage-history-note-$note'),
              skipOffstage: false,
            );
            expect(text, findsOneWidget);
            expect(t.getSize(text).width, lessThanOrEqualTo(avail));
          }
          for (final id in [a, b, c]) {
            expect(
              find.byKey(Key('stage-history-heard-$id'), skipOffstage: false),
              findsOneWidget,
            );
            expect(
              find.byKey(
                Key('stage-history-accuracy-$id'),
                skipOffstage: false,
              ),
              findsOneWidget,
            );
          }
        });
        expect(reports, isEmpty);
        await down(t, rig);
      });

      testWidgets('microphone strip at x$scale ($tag): label not split, the '
          'three counters visible (also with two digits)', (t) async {
        final rig = Rig05f();
        final reports = await _reports(() async {
          await _bootPractice(t, rig, tag: tag, scale: scale);
          void check(String phase) {
            final label = find.byKey(
              const Key('practice-mic-label'),
              skipOffstage: false,
            );
            expect(label, findsOneWidget, reason: phase);
            final strip = find.ancestor(
              of: label,
              matching: find.byType(GlassCard),
            );
            // The card's inner width: its padding and its 1 dp border.
            final avail =
                t.getSize(strip.first).width -
                t.widget<GlassCard>(strip.first).padding.horizontal -
                2;
            final p = _paragraph(t, label);
            expect(
              _splitWords(p, avail),
              isEmpty,
              reason:
                  '$phase "${p.text.toPlainText()}" box ${p.size.width} '
                  'of $avail',
            );
            for (final m in ['correct', 'differentNote', 'couldNotHear']) {
              final f = find.byKey(
                Key('practice-count-$m'),
                skipOffstage: false,
              );
              expect(f, findsOneWidget, reason: '$phase $m');
              final r = t.getRect(f);
              expect(r.left, greaterThanOrEqualTo(0), reason: '$phase $m');
              expect(
                r.right,
                lessThanOrEqualTo(_phone.width),
                reason: '$phase $m',
              );
              expect(r.width, greaterThan(0), reason: '$phase $m');
            }
          }

          check('not playing');
          final start = find.byKey(const Key('practice-start'));
          await t.ensureVisible(start);
          await t.pump();
          await t.tap(start, warnIfMissed: false);
          await t.pump();
          await t.pump();
          await t.pump(const Duration(milliseconds: 50));
          final c = rig.controller!;
          expect(c.running, isTrue);
          check('playing, 0');
          for (final (m, n) in [
            (PracticeMark.correct, 12),
            (PracticeMark.differentNote, 11),
            (PracticeMark.couldNotHear, 10),
          ]) {
            for (var i = 0; i < n; i++) {
              c.outcomes.add(
                NoteOutcome(eventIndex: 0, bar: 0, pass: 1, mark: m),
              );
            }
          }
          // ignore: invalid_use_of_protected_member
          c.notifyListeners();
          await t.pump();
          await t.pump(const Duration(milliseconds: 50));
          expect(
            t
                .widget<Text>(find.byKey(const Key('practice-count-correct')))
                .data,
            endsWith('12'),
          );
          check('playing, two digits');
        });
        expect(reports, isEmpty);
        await down(t, rig);
      });
    }
  }

  for (final scale in const [1.0, 1.3]) {
    testWidgets('x$scale keeps today\'s columns: the head row, the 76 and 84 '
        'dp columns', (t) async {
      final rig = Rig05f();
      final a = catalog.lessons[0].id;
      await _boot(
        t,
        rig,
        catalog,
        tag: 'en',
        scale: scale,
        // O2-085-T2: the columns are for one real run; highs are labelled.
        progress: _Seeded({
          a: _rec(
            a,
            runs: 3,
            heard: .8,
            acc: .5,
            bests: [_attempt(passed: false)],
          ),
        }),
      );
      await t.tap(find.byKey(const Key('stage-handle-path')));
      await _settleReads(t);
      expect(
        find.byKey(const Key('stage-history-head'), skipOffstage: false),
        findsOneWidget,
      );
      expect(
        t
            .getSize(
              find
                  .ancestor(
                    of: find.byKey(
                      Key('stage-history-heard-$a'),
                      skipOffstage: false,
                    ),
                    matching: find.byType(SizedBox),
                  )
                  .first,
            )
            .width,
        76,
      );
      expect(
        t
            .getSize(
              find
                  .ancestor(
                    of: find.byKey(
                      Key('stage-history-accuracy-$a'),
                      skipOffstage: false,
                    ),
                    matching: find.byType(SizedBox),
                  )
                  .first,
            )
            .width,
        84,
      );
      expect(t.takeException(), isNull);
      await down(t, rig);
    });
  }
}
