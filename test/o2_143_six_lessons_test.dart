// O2-143: the six remaining drill lessons with the real Rust library: the
// questions of the lesson files, right, different and no answer on the screen,
// large text, screen reader, right to left, and the way back when the bridge
// does not load.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart'
    show ExternalLibrary;
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_translation_catalog.dart'
    show localeForLanguageTag;
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/design/ostinato_theme.dart';
import 'package:ostinato/app/drill/drill_copy.dart';
import 'package:ostinato/app/drill/drill_figures.dart';
import 'package:ostinato/app/drill/drill_generator.dart';
import 'package:ostinato/app/drill/drill_order.dart';
import 'package:ostinato/app/drill/drill_screen.dart';
import 'package:ostinato/app/drill/drill_session.dart';
import 'package:ostinato/app/drill/drill_theory.dart';
import 'package:ostinato/app/drill/rust_drills.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_course_copy.dart';
import 'package:ostinato/app/practice/loop/v1_lesson_reader_screen.dart';
import 'package:ostinato/app/practice/loop/way_back.dart';
import 'package:ostinato/app/test_flow/test_flow_copy.dart';
import 'package:ostinato/app/test_flow/test_flow_store.dart';
import 'package:ostinato/src/rust/api.dart';
import 'package:ostinato/src/rust/frb_generated.dart';

import 'support/localized_widget_ready.dart';
import 'support/overflow_rig.dart';
import 'support/practice_host.dart';
import 'support/rust_host_library.dart';

const _chords = 'gtr-s1-m04-12';
const _triads = 'gtr-s3-m14-13';
const _parts = 'gtr-s1-m01-01';
const _care = 'gtr-s1-m01-09';
const _ear = 'gtr-s1-test';
const _chart = 'gtr-s2-m07-08';
const _six = [_chords, _triads, _parts, _care, _ear, _chart];

V1Lesson _lesson(String id) => V1Lesson.fromJson(
  jsonDecode(File('content/v1/gtr/$id.json').readAsStringSync()),
);

/// The drill of the lesson, or of the one part of the test that has one.
V1Drill _drill(String id) {
  final practice = _lesson(id).practice;
  return practice.anyDrill ??
      practice.sections.singleWhere((s) => s.drill != null).drill!;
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
  }) async => checks[lessonId] = V1LessonCheck(
    lessonId: lessonId,
    evidence: evidence,
    at: at ?? DateTime.utc(2026, 12, 23),
  );
}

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
    TestSectionResult(
      index: index,
      passed: passed,
      at: at ?? DateTime.utc(2026, 12, 26),
    ),
  );
}

void _view(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

DrillSession _session(WidgetTester tester) =>
    tester.state<DrillScreenState>(find.byType(DrillScreen)).session;

Future<void> _tap(WidgetTester tester, String key) async {
  final target = find.byKey(Key(key));
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// Answers the current question; [right] false gives another answer.
Future<void> _answer(WidgetTester tester, {required bool right}) async {
  final q = _session(tester).current;
  if (q.order.isEmpty) {
    final i = right ? q.answer : (q.answer + 1) % q.options.length;
    return _tap(tester, 'drill-option-$i');
  }
  final order = right ? q.order : [...q.order.skip(1), q.order.first];
  for (final step in order) {
    await _tap(tester, 'drill-step-${q.options.indexOf(step)}');
  }
  await _tap(tester, 'drill-check');
}

Future<void> _open(WidgetTester tester, String id, {int seed = 5}) async {
  await tester.pumpWidget(
    practiceHost(
      DrillScreen(
        key: ValueKey('$id $seed'),
        drill: _drill(id),
        title: _lesson(id).title.en,
        seed: seed,
        passNote: id == _ear ? DrillPassNote.testPart : DrillPassNote.lesson,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

String _text(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key(key))).data!;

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

  group('questions', () {
    test('all six come from Rust; Dart has no producer for them', () {
      for (final id in _six) {
        final drill = _drill(id);
        expect(isRustDrill(drill), isTrue, reason: id);
        expect(supportsDrill(drill), isFalse, reason: id);
        expect(() => generateDrill(drill, seed: 1), throwsUnsupportedError);
      }
    });

    test('five finish their lesson, the ear part does not', () {
      for (final id in _six) {
        final l = catalog.lesson(id)!;
        expect(canRunDrill(_drill(id)), id != _ear, reason: id);
        expect(isPartDrill(_drill(id)), id == _ear, reason: id);
        expect(l.drillReady, id != _ear, reason: id);
      }
      expect(catalog.lesson(_ear)!.availability, V1LessonAvailability.held);
    });

    test('as many answers as the lesson says, and its own passing number', () {
      for (final id in _six) {
        final drill = _drill(id);
        for (var seed = 0; seed < 30; seed++) {
          final s = DrillSession(
            RustDrills.shared.questions(drill, seed: seed)!,
          );
          expect(s.total, drill.count, reason: id);
          expect(s.needed, _lesson(id).practice.pass.minCorrect, reason: id);
        }
      }
    });

    test('the triad lesson names the answers it can ask for', () {
      final drill = _drill(_triads);
      expect({
        for (var seed = 0; seed < 30; seed++)
          for (final q in RustDrills.shared.questions(drill, seed: seed)!)
            q.expected,
      }, (drill.params['qualities']! as List).toSet());
    });

    test('what is shown and what is expected fit together', () {
      const shapes = {'Em': '022000', 'Am': 'x02210', 'D': 'xx0232'};
      for (final id in _six) {
        for (var seed = 0; seed < 40; seed++) {
          for (final q in RustDrills.shared.questions(
            _drill(id),
            seed: seed,
          )!) {
            expect(q.options.length, greaterThanOrEqualTo(3), reason: id);
            switch (q.kind) {
              case DrillPromptKind.chordDiagram:
                expect(
                  (q.figure! as ChordShapeFigure).frets,
                  shapes[q.expected],
                );
              case DrillPromptKind.triadRoman:
                // The third and fifth above that step of the major scale.
                const steps = ['I', 'ii', 'iii', 'IV', 'V', 'vi', 'vii'];
                final scale = majorScale(
                  SpelledNote.parse(q.values['v0']! as String),
                );
                final at = steps.indexOf(q.values['v1']! as String);
                int up(int n) =>
                    (scale[(at + n) % 7].pitchClass - scale[at].pitchClass) %
                    12;
                expect(q.expected, switch ((up(2), up(4))) {
                  (4, 7) => 'major',
                  (3, 7) => 'minor',
                  (3, 6) => 'diminished',
                  final other => fail('$other is no triad here'),
                });
              case DrillPromptKind.guitarPart:
                expect(q.expected, q.values['v0']);
                expect(guitarSpots.keys, containsAll(q.options));
              case DrillPromptKind.stringNote:
                expect(
                  noteMidi(q.expected),
                  standardTuningMidi[q.values['v0']],
                );
              case DrillPromptKind.careOrder:
                expect(q.options.toSet(), q.order.toSet());
                expect(q.options, isNot(q.order));
              case DrillPromptKind.openString:
                expect(
                  q.sound!.notes.single.midi,
                  standardTuningMidi[int.parse(q.expected)],
                );
                expect(
                  q.optionSounds![q.answer]!.notes.single.midi,
                  q.sound!.notes.single.midi,
                );
              case DrillPromptKind.chartSign:
                expect((q.figure! as ChordChartFigure).sign, q.expected);
              default:
                fail('${q.kind} is not one of the six');
            }
          }
        }
      }
    });

    test('a drill the screen cannot show is not asked', () {
      Map<String, Object?> params(String id) => {..._drill(id).params};
      final bad = [
        V1Drill('diagram_match', 8, params(_chords)..['chords'] = ['Em', 'H']),
        V1Drill('diagram_match', 8, params(_chords)..['chords'] = ['Em']),
        V1Drill('diagram_match', 8, params(_parts)..['parts'] = ['nut', 'cap']),
        V1Drill('diagram_match', 8, params(_parts)..['strings'] = ['E', 'A']),
        V1Drill('diagram_match', 8, params(_parts)..['parts'] = ['nut', 'nut']),
        V1Drill(
          'diagram_match',
          8,
          params(_parts)..['strings'] = ['E4', 'B3', 'G3', 'D3', 'A2', 'E2'],
        ),
        V1Drill('ordering', 4, params(_care)),
        V1Drill('ordering', 2, params(_care)..['items'] = ['case', 'x']),
        V1Drill('symbol_match', 4, params(_chart)..['set'] = ['coda', 'segno']),
        V1Drill('triad_quality', 8, params(_triads)..['display'] = 'staff'),
        V1Drill('triad_quality', 8, params(_triads)..['degrees'] = ['ii', 'x']),
        V1Drill('triad_quality', 8, params(_triads)..['keys'] = ['C', 'H']),
        const V1Drill('tempo_compare', 8, {}),
      ];
      for (final d in bad) {
        expect(isRustDrill(d), isFalse, reason: '${d.type} ${d.params}');
        expect(
          () => RustDrills.shared.questions(d, seed: 1),
          throwsUnsupportedError,
        );
      }
    });

    test('something unknown from Rust is refused, not shown', () {
      LessonDrillQuestion q(String kind, int answer) => LessonDrillQuestion(
        kind: kind,
        values: const ['a'],
        options: const ['a', 'b'],
        answer: answer,
      );
      expect(() => drillQuestionOf(q('new_kind', 0)), throwsArgumentError);
      expect(() => drillQuestionOf(q('chart_symbol', -1)), throwsRangeError);
      expect(() => drillQuestionOf(q('chart_symbol', 2)), throwsRangeError);
    });
  });

  test('order: steps in place count one by one, the second try teaches', () {
    final q = RustDrills.shared.questions(_drill(_care), seed: 1)!.single;
    DrillSession after(List<String> entered) =>
        DrillSession([q])..submitOrder(entered);
    final right = q.order;
    final two = [right[1], right[0], ...right.skip(2)];
    expect(after(right).matched, 5);
    expect(after(two).matched, 3);
    expect((after(right)..next()).passed, isTrue);
    final s = after(two)..next();
    expect(s.isReview, isTrue);
    s
      ..submitOrder(right)
      ..next();
    expect((s.finished, s.matched, s.passed), (true, 3, false));
    // Not every step entered: nothing is counted.
    final open = after(right.take(4).toList());
    expect((open.answered, open.matched), (false, 0));
  });

  for (final id in _six) {
    group(id, () {
      testWidgets('right answers pass', (tester) async {
        _view(tester, const Size(700, 1400));
        await _open(tester, id);
        while (!_session(tester).finished) {
          await _answer(tester, right: true);
          expect(_text(tester, 'drill-feedback'), DrillCopy.matches.$1);
          expect(tester.takeException(), isNull);
          await _tap(tester, 'drill-next');
        }
        final n = _drill(id).count;
        expect(_text(tester, 'drill-score'), startsWith('$n of $n '));
        expect(
          _text(tester, 'drill-verdict'),
          id == _ear ? DrillCopy.passedPart.$1 : DrillCopy.passed.$1,
        );
      });

      testWidgets('other answers: the expected one is said, no pass', (
        tester,
      ) async {
        _view(tester, const Size(700, 1400));
        await _open(tester, id);
        final asked = _session(tester).questionCount;
        for (var i = 0; i < asked; i++) {
          await _answer(tester, right: false);
          final said = _text(tester, 'drill-feedback');
          expect(said.toLowerCase(), isNot(contains('wrong')));
          if (id == _care) {
            expect(said, startsWith('0 of 5 '));
            final shown = [
              for (var k = 0; k < 5; k++)
                tester
                    .widget<OrderedStep>(
                      find.descendant(
                        of: find.byKey(Key('drill-order-$k')),
                        matching: find.byType(OrderedStep),
                      ),
                    )
                    .step,
            ];
            expect(shown, _session(tester).current.order);
          } else {
            expect(said, contains('·'));
          }
          await _tap(tester, 'drill-next');
        }
        expect(_session(tester).isReview, isTrue);
        while (!_session(tester).finished) {
          await _answer(tester, right: true);
          await _tap(tester, 'drill-next');
        }
        expect(_text(tester, 'drill-score'), startsWith('0 of '));
        expect(_text(tester, 'drill-verdict'), DrillCopy.notYet.$1);
        await _tap(tester, 'drill-new-set');
        expect(_session(tester).finished, isFalse);
      });

      testWidgets('no answer: no feedback, no way on, nothing passed', (
        tester,
      ) async {
        _view(tester, const Size(700, 1400));
        bool? popped;
        await tester.pumpWidget(
          practiceHost(
            Builder(
              builder: (context) => TextButton(
                onPressed: () async =>
                    popped = await Navigator.of(context).push<bool>(
                      MaterialPageRoute(
                        builder: (_) =>
                            DrillScreen(drill: _drill(id), title: 't', seed: 2),
                      ),
                    ),
                child: const Text('open'),
              ),
            ),
          ),
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('drill-prompt')), findsOneWidget);
        expect(find.byKey(const Key('drill-feedback')), findsNothing);
        expect(find.byKey(const Key('drill-next')), findsNothing);
        if (id == _care) {
          expect(
            tester
                .widget<FilledButton>(find.byKey(const Key('drill-check')))
                .onPressed,
            isNull,
          );
        }
        expect(_session(tester).matched, 0);
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        expect(popped, isFalse);
      });

      testWidgets('large text: nothing leaves the screen or is cut', (
        tester,
      ) async {
        _view(tester, const Size(360, 640));
        for (final tag in overflowLanguages) {
          for (final (scale, width) in overflowCases) {
            final at = '$id [$tag]/$scale/$width';
            tester.view.physicalSize = Size(width, 640);
            await tester.pumpWidget(
              MaterialApp(
                locale: localeForLanguageTag(tag),
                supportedLocales: appSupportedLocales,
                localizationsDelegates: appLocalizationsDelegates,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(scale)),
                  child: Builder(builder: (c) => ostinatoAppBuilder(c, child)),
                ),
                home: DrillScreen(
                  key: ValueKey(at),
                  drill: _drill(id),
                  title: 't',
                  seed: 5,
                ),
              ),
            );
            await tester.pumpAndSettle();
            // Both question types of the first lesson, before and after.
            final kinds = <DrillPromptKind>{};
            final all = id == _parts ? 2 : 1;
            while (kinds.length < all) {
              final fresh = kinds.add(_session(tester).current.kind);
              await _answer(tester, right: !fresh);
              expect(tester.takeException(), isNull, reason: at);
              expect(clippedParagraphs(tester), isEmpty, reason: at);
              await _tap(tester, 'drill-next');
            }
          }
        }
      });

      testWidgets('screen reader: every target is named and large enough', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        _view(tester, const Size(360, 1400));
        await _open(tester, id);
        final kinds = <DrillPromptKind>{};
        while (!_session(tester).finished) {
          if (kinds.add(_session(tester).current.kind)) {
            await expectLater(
              tester,
              meetsGuideline(labeledTapTargetGuideline),
            );
            await expectLater(
              tester,
              meetsGuideline(androidTapTargetGuideline),
            );
          }
          await _answer(tester, right: true);
          await _tap(tester, 'drill-next');
        }
        handle.dispose();
      });
    });
  }

  group('what is seen is also said, without the answer', () {
    testWidgets('open string by ear: named as in its lesson (O2-146), by '
        'number and note', (tester) async {
      _view(tester, const Size(700, 1400));
      await _open(tester, _ear);
      expect(find.text(DrillCopy.openString.$1), findsOneWidget);
      for (final s in ['6 · E', '5 · A', '4 · D', '3 · G', '2 · B', '1 · E']) {
        expect(find.text('String $s'), findsOneWidget);
      }
    });

    testWidgets('chord diagram: every string', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        practiceHost(const Scaffold(body: ChordDiagram(frets: 'x02210'))),
      );
      expect(
        find.bySemanticsLabel(
          'String 6: not played. String 5: open. String 4: fret 2. '
          'String 3: fret 2. String 2: fret 1. String 1: open',
        ),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('chord chart: five signs, five descriptions', (tester) async {
      final handle = tester.ensureSemantics();
      final said = <String>{};
      for (final MapEntry(key: sign, value: words) in {
        'repeat_start': 'two dots before the first bar',
        'repeat_end': 'after the fourth bar',
        'first_ending': 'with the number 1',
        'second_ending': 'with the number 2',
        'double_bar_line': 'after the last bar',
      }.entries) {
        await tester.pumpWidget(
          practiceHost(Scaffold(body: ChordChart(sign: sign))),
        );
        final label = tester
            .getSemantics(find.byKey(const Key('drill-chart')))
            .label;
        expect(label, contains(words));
        expect(label, isNot(matches(RegExp('repeat|ending|double'))));
        said.add(label);
      }
      expect(said, hasLength(5));
      handle.dispose();
    });

    testWidgets('guitar: each point is described, not named, and answers '
        'by the reader too', (tester) async {
      final handle = tester.ensureSemantics();
      _view(tester, const Size(360, 700));
      final chosen = <int>[];
      final parts = guitarFigureParts.toList();
      Widget figure(int? answer) => practiceHost(
        Scaffold(
          body: GuitarPartsAnswer(
            parts: parts,
            expected: 2,
            chosen: answer,
            onChoose: chosen.add,
          ),
        ),
      );
      await tester.pumpWidget(figure(null));
      for (var i = 0; i < parts.length; i++) {
        final node = tester.getSemantics(find.byKey(Key('drill-option-$i')));
        expect(node.label, startsWith('Point ${i + 1}: '));
        expect(node.label, isNot(contains(guitarPartCopy(parts[i]).$1)));
        tester.semantics.tap(
          find.semantics.byLabel(RegExp('^Point ${i + 1}:')),
        );
        // The targets do not cover each other.
        await tester.tap(find.byKey(Key('drill-option-$i')));
      }
      expect(chosen, [
        for (var i = 0; i < parts.length; i++) ...[i, i],
      ]);
      // After the answer: a sign as well as a colour, and no more taps.
      await tester.pumpWidget(figure(4));
      expect(find.byIcon(Icons.check), findsOneWidget);
      expect(find.byIcon(Icons.change_history), findsOneWidget);
      chosen.clear();
      await tester.tap(find.byKey(const Key('drill-option-0')));
      expect(chosen, isEmpty);
      handle.dispose();
    });

    testWidgets('guitar: same places in a right-to-left language', (
      tester,
    ) async {
      _view(tester, const Size(360, 700));
      final places = <List<Offset>>[];
      for (final tag in ['en', 'ar']) {
        await tester.pumpWidget(
          MaterialApp(
            locale: Locale(tag),
            supportedLocales: appSupportedLocales,
            localizationsDelegates: appLocalizationsDelegates,
            home: Scaffold(
              body: GuitarPartsAnswer(
                parts: guitarFigureParts.toList(),
                expected: 0,
                chosen: null,
                onChoose: (_) {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        places.add([
          for (var i = 0; i < guitarFigureParts.length; i++)
            tester.getCenter(find.byKey(Key('drill-option-$i'))),
        ]);
      }
      expect(places[0], places[1]);
    });

    testWidgets('order: undo, clear, and the number is part of the step', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      _view(tester, const Size(700, 1400));
      await _open(tester, _care);
      await _tap(tester, 'drill-step-0');
      await _tap(tester, 'drill-step-1');
      Finder numbered(String n) =>
          find.widgetWithText(OutlinedButton, n, skipOffstage: false);
      expect(numbered('2.'), findsOneWidget);
      expect(
        tester.getSemantics(find.byKey(const Key('drill-step-0'))).label,
        startsWith('1.'),
      );
      await _tap(tester, 'drill-undo');
      expect(numbered('2.'), findsNothing);
      expect(numbered('1.'), findsOneWidget);
      await _tap(tester, 'drill-clear');
      expect(numbered('1.'), findsNothing);
      handle.dispose();
    });
  });

  group('lesson page', () {
    Future<_Checks> read(
      WidgetTester tester,
      String id, {
      WayBack? wayBack,
    }) async {
      _view(tester, const Size(800, 4000));
      final checks = _Checks();
      await tester.pumpWidget(
        practiceHost(
          V1LessonReaderScreen(
            key: UniqueKey(),
            lesson: catalog.lesson(id)!,
            checks: checks,
            wayBack: wayBack,
          ),
        ),
      );
      await tester.pumpAndSettle();
      return checks;
    }

    Future<void> tickAll(WidgetTester tester) async {
      final n = find.byType(CheckboxListTile).evaluate().length;
      for (var i = 0; i < n; i++) {
        final box = find.byKey(Key('v1-reader-check-$i'));
        if (tester.widget<CheckboxListTile>(box).value != true) {
          await _tap(tester, 'v1-reader-check-$i');
        }
      }
    }

    // The Level 1 test asks inside its part 5: the group below.
    for (final id in _six.where((id) => id != _ear)) {
      testWidgets('$id: opens, and records what it may', (tester) async {
        final checks = await read(tester, id);
        expect(
          find.descendant(
            of: find.byKey(const Key('v1-reader-drill')),
            matching: find.text(
              id == _care
                  ? DrillCopy.startOne.$1
                  : DrillCopy.start.$1.replaceAll(
                      '{v0}',
                      '${_drill(id).count}',
                    ),
            ),
          ),
          findsOneWidget,
        );
        await _tap(tester, 'v1-reader-drill');
        while (!_session(tester).finished) {
          await _answer(tester, right: true);
          await _tap(tester, 'drill-next');
        }
        // The strumming of the chart lesson is not measured (O2-096).
        final note = switch (id) {
          _chart => DrillPassNote.playing,
          _ => DrillPassNote.lesson,
        };
        expect(_text(tester, 'drill-verdict'), note.copy.$1);
        await _tap(tester, 'drill-back');
        expect(checks.checks[id]!.evidence, V1CheckEvidence.drillPass);
        expect(_text(tester, 'v1-reader-status'), note.saved.$1);
      });

      testWidgets('$id: without the bridge the lesson is read and '
          'self-checked', (tester) async {
        RustDrills.shared = RustDrills(
          loader: () async => throw StateError('no library'),
        );
        final checks = await read(tester, id);
        expect(find.byKey(const Key('v1-reader-drill')), findsNothing);
        expect(find.byKey(const Key('v1-reader-check-0')), findsOneWidget);
        expect(find.text(V1CourseCopy.bannerDrill.$1), findsOneWidget);
        await tickAll(tester);
        await _tap(tester, 'v1-reader-mark-done');
        expect(checks.checks[id]!.evidence, V1CheckEvidence.selfReport);
      });

      testWidgets('$id: a bridge that fails while the page is open leaves '
          'a self-check that can be finished', (tester) async {
        final gate = Completer<void>();
        RustDrills.shared = RustDrills(loader: () => gate.future);
        final checks = await read(tester, id);
        final before = find.byType(CheckboxListTile).evaluate().length;
        await _tap(tester, 'v1-reader-check-0');
        gate.completeError(StateError('no library'));
        await tester.pumpAndSettle();
        final after = find.byType(CheckboxListTile).evaluate().length;
        expect(after, lessThanOrEqualTo(before));
        expect(after, greaterThan(0));
        await tickAll(tester);
        await _tap(tester, 'v1-reader-mark-done');
        expect(checks.checks[id]!.evidence, V1CheckEvidence.selfReport);
      });

      testWidgets('$id: a bridge that comes back while the page is open '
          'opens the drill', (tester) async {
        final gate = Completer<void>();
        var tries = 0;
        RustDrills.shared = RustDrills(
          loader: () async {
            if (++tries == 1) throw StateError('not yet');
            await gate.future;
          },
        );
        await RustDrills.shared.load();
        final checks = await read(tester, id);
        expect(find.byKey(const Key('v1-reader-drill')), findsNothing);
        gate.complete();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('v1-reader-drill')), findsOneWidget);
        await tickAll(tester);
        await _tap(tester, 'v1-reader-mark-done');
        expect(checks.checks[id]!.evidence, V1CheckEvidence.selfReport);
      });
    }
  });

  // O2-116 P3: the questions are a second way to do part 5 of the Level 1 test.
  group('part 5 of the Level 1 test', () {
    late _Flow flow;
    late _Checks checks;
    final self = find.byKey(const Key('test-flow-self-0'));
    final questions = find.byKey(const Key('test-flow-self-drill'));

    /// From the page of the test into its part 5.
    Future<void> openPart(WidgetTester tester, {WayBack? wayBack}) async {
      _view(tester, const Size(800, 4000));
      flow = _Flow();
      checks = _Checks();
      await tester.pumpWidget(
        practiceHost(
          V1LessonReaderScreen(
            lesson: catalog.lesson(_ear)!,
            checks: checks,
            testFlow: flow,
            wayBack: wayBack,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(TestFlowCopy.own.$1), findsOneWidget);
      expect(find.byKey(const Key('v1-reader-drill')), findsNothing);
      expect(find.byKey(const Key('v1-reader-check-0')), findsNothing);
      expect(find.byKey(const Key('v1-reader-mark-done')), findsNothing);
      await _tap(tester, 'v1-reader-test-flow');
      await _tap(tester, 'test-flow-part-4');
    }

    Future<void> answerAll(WidgetTester tester, {required int right}) async {
      final asked = _session(tester).questionCount;
      for (var i = 0; !_session(tester).finished; i++) {
        await _answer(tester, right: i < right || i >= asked);
        await _tap(tester, 'drill-next');
      }
    }

    testWidgets('right answers finish the part, not the test', (tester) async {
      await openPart(tester);
      expect(
        find.descendant(
          of: questions,
          matching: find.text(DrillCopy.start.$1.replaceAll('{v0}', '6')),
        ),
        findsOneWidget,
      );
      await _tap(tester, 'test-flow-self-drill');
      expect(_session(tester).needed, 5);
      // Its own passing number, not one more and not one less.
      await answerAll(tester, right: 5);
      expect(_text(tester, 'drill-verdict'), DrillPassNote.testPart.copy.$1);
      await _tap(tester, 'drill-back');
      expect(flow.parts.keys, [4]);
      expect(flow.parts[4]!.passed, isTrue);
      expect(checks.checks, isEmpty);
      expect(
        _text(tester, 'test-flow-result'),
        TestFlowCopy.ownProgress.$1
            .replaceAll('{v0}', '1')
            .replaceAll('{v1}', '5'),
      );
    });

    testWidgets('one right answer too few: nothing is saved and the own check '
        'is still there; only the lesson of this part is named', (
      tester,
    ) async {
      await openPart(
        tester,
        wayBack: WayBack(
          state: V1CourseState(catalog, const {}, const {}),
          onOpen: (_) {},
        ),
      );
      expect(catalog.lesson(_ear)!.lesson.practice.goBack.length, 5);
      final card = tester.widget<WayBackCard>(find.byType(WayBackCard));
      expect(card.ids, ['gtr-s1-m01-13']);
      await _tap(tester, 'test-flow-self-drill');
      await answerAll(tester, right: 4);
      expect(_text(tester, 'drill-verdict'), DrillCopy.notYet.$1);
      expect(find.byKey(const Key('way-back')), findsNothing);
      await _tap(tester, 'drill-back');
      expect(self, findsOneWidget);
      expect(questions, findsOneWidget);
      expect(flow.parts, isEmpty);
      await _tap(tester, 'test-flow-self-0');
      await _tap(tester, 'test-flow-self-done');
      expect(flow.parts[4]!.passed, isTrue);
      expect(checks.checks, isEmpty);
    });

    testWidgets('without the bridge the part is self-checked', (tester) async {
      RustDrills.shared = RustDrills(
        loader: () async => throw StateError('no library'),
      );
      await openPart(tester);
      expect(questions, findsNothing);
      await _tap(tester, 'test-flow-self-0');
      await _tap(tester, 'test-flow-self-done');
      expect(flow.parts[4]!.passed, isTrue);
    });

    testWidgets('a bridge that fails or comes back while the part is open '
        'changes only the questions, no tick is lost', (tester) async {
      for (final comesBack in [false, true]) {
        final gate = Completer<void>();
        var tries = 0;
        RustDrills.shared = RustDrills(
          loader: () async {
            if (comesBack && ++tries == 1) throw StateError('not yet');
            await gate.future;
          },
        );
        if (comesBack) await RustDrills.shared.load();
        await openPart(tester);
        await _tap(tester, 'test-flow-self-0');
        comesBack
            ? gate.complete()
            : gate.completeError(StateError('no library'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(questions, comesBack ? findsOneWidget : findsNothing);
        expect(tester.widget<CheckboxListTile>(self).value, isTrue);
        await _tap(tester, 'test-flow-self-done');
        expect(flow.parts[4]!.passed, isTrue);
        await tester.pumpWidget(const SizedBox());
      }
    });
  });

  testWidgets('drill screen: waits for the bridge, then asks', (tester) async {
    final gate = Completer<void>();
    RustDrills.shared = RustDrills(loader: () => gate.future);
    await tester.pumpWidget(
      practiceHost(DrillScreen(drill: _drill(_chords), title: 't', seed: 1)),
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byKey(const Key('drill-prompt')), findsNothing);
    gate.complete();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('drill-prompt')), findsOneWidget);
  });

  testWidgets('drill screen: a failed bridge is said plainly', (tester) async {
    RustDrills.shared = RustDrills(
      loader: () async => throw StateError('no library'),
    );
    await tester.pumpWidget(
      practiceHost(DrillScreen(drill: _drill(_chords), title: 't', seed: 1)),
    );
    await tester.pumpAndSettle();
    expect(_text(tester, 'drill-unavailable'), V1CourseCopy.bannerDrill.$1);
    expect(RustDrills.shared.questions(_drill(_chords), seed: 1), isNull);
  });

  test('a drill Rust refuses is closed alone, without throwing', () {
    // 65 questions are more than Rust makes.
    final drill = V1Drill('diagram_match', 65, _drill(_chords).params);
    expect(RustDrills.shared.closes(drill), isFalse);
    expect(RustDrills.shared.questions(drill, seed: 1), isNull);
    expect(RustDrills.shared.closes(drill), isTrue);
    expect(RustDrills.shared.down, isFalse);
    for (final id in _six) {
      expect(RustDrills.shared.closes(_drill(id)), isFalse, reason: id);
      expect(RustDrills.shared.questions(_drill(id), seed: 1), isNotNull);
    }
  });

  test('a bridge that did not load is tried again', () async {
    var tries = 0;
    final drills = RustDrills(
      loader: () async {
        if (++tries == 1) throw StateError('not yet');
      },
    );
    expect(await drills.load(), isFalse);
    expect(drills.closes(_drill(_chords)), isTrue);
    expect(await drills.load(), isTrue);
    expect(await drills.load(), isTrue);
    expect((tries, drills.down), (2, false));
    expect(drills.closes(_drill(_chords)), isFalse);
  });
}
