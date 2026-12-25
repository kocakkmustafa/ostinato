// The question sets of nine piano lessons that no code asked before: their
// answers against the lessons, over many seeds, and their screens.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart'
    show ExternalLibrary;
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_theme.dart';
import 'package:ostinato/app/app_translation_catalog.dart'
    show localeForLanguageTag;
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/design/ostinato_theme.dart';
import 'package:ostinato/app/drill/drill_copy.dart';
import 'package:ostinato/app/drill/drill_generator.dart';
import 'package:ostinato/app/drill/drill_hand.dart';
import 'package:ostinato/app/drill/drill_keyboard.dart';
import 'package:ostinato/app/drill/drill_order.dart';
import 'package:ostinato/app/drill/drill_piano_copy.dart';
import 'package:ostinato/app/drill/drill_screen.dart';
import 'package:ostinato/app/drill/drill_session.dart';
import 'package:ostinato/app/drill/drill_staff.dart';
import 'package:ostinato/app/drill/drill_theory.dart';
import 'package:ostinato/app/drill/rust_drills.dart';
import 'package:ostinato/src/rust/frb_generated.dart';

import 'support/localized_widget_ready.dart';
import 'support/overflow_rig.dart';
import 'support/practice_host.dart';
import 'support/rust_host_library.dart';

const _white = 'pno-s1-m01-03';
const _finger = 'pno-s1-m01-05';
const _black = 'pno-s1-m01-07';
const _signs = 'pno-s1-m04-07';
const _scales = 'pno-s2-m06-11';
const _map = 'pno-s2-m08-10';
const _pedal = 'pno-s3-m12-01';
const _dry = 'pno-s3-m12-05';
const _symbols = 'pno-s3-m13-01';

/// The sets made in Dart, with the kinds of question each asks.
const _sets = {
  _white: {DrillPromptKind.keyTap},
  _finger: {DrillPromptKind.handFinger},
  _black: {DrillPromptKind.keyTap, DrillPromptKind.keyName},
  _signs: {DrillPromptKind.staffSign},
  _scales: {DrillPromptKind.scaleFinger, DrillPromptKind.scaleKey},
  _pedal: {DrillPromptKind.pedalFact},
  _dry: {DrillPromptKind.pedalChoice},
  _symbols: {DrillPromptKind.chordTones, DrillPromptKind.symbolOfNotes},
};

V1Lesson _lesson(String id) => V1Lesson.fromJson(
  jsonDecode(File('content/v1/pno/$id.json').readAsStringSync()),
);
V1Drill _drill(String id) => _lesson(id).practice.drill!;

Iterable<List<DrillQuestion>> _rounds(String id, [int seeds = 300]) sync* {
  final drill = _drill(id);
  for (var seed = 0; seed < seeds; seed++) {
    yield generateDrill(drill, seed: seed);
  }
}

Iterable<DrillQuestion> _all(String id) => _rounds(id).expand((r) => r);

int _pc(String note) => SpelledNote.parse(note).pitchClass;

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

Future<void> _answer(WidgetTester tester, {required bool right}) async {
  final q = _session(tester).current;
  if (q.order.isEmpty) {
    final i = right ? q.answer : (q.answer + 1) % q.options.length;
    return _tap(tester, 'drill-option-$i');
  }
  for (final step in right ? q.order : q.order.reversed) {
    await _tap(tester, 'drill-step-${q.options.indexOf(step)}');
  }
  await _tap(tester, 'drill-check');
}

Future<void> _open(
  WidgetTester tester,
  String id, {
  int seed = 5,
  String locale = 'en',
}) async {
  await tester.pumpWidget(
    practiceHost(
      DrillScreen(
        key: UniqueKey(),
        drill: _drill(id),
        title: 't',
        seed: seed,
        minCorrect: _lesson(id).practice.pass.minCorrect,
      ),
      locale: locale,
    ),
  );
  await tester.pumpAndSettle();
}

String _text(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key(key))).data!;

void main() {
  setUpAll(() async {
    await RustLib.init(
      externalLibrary: ExternalLibrary.open(
        rustHostLibraryPath('ostinato_native'),
      ),
    );
    await loadRealFonts();
    await prepareRootTranslations();
    RustDrills.shared = RustDrills();
    await RustDrills.shared.load();
  });
  tearDownAll(() {
    RustDrills.shared = RustDrills();
    RustLib.dispose();
  });

  group('questions', () {
    for (final MapEntry(key: id, value: kinds) in _sets.entries) {
      test('$id: its number, its kinds, one answer, no repeat', () {
        final drill = _drill(id);
        expect(supportsDrill(drill), isTrue);
        expect(isRustDrill(drill), isFalse);
        final seen = <DrillPromptKind>{};
        for (final round in _rounds(id)) {
          expect(round, hasLength(drill.count));
          String? last;
          for (final q in round) {
            seen.add(q.kind);
            expect(q.options.length, greaterThanOrEqualTo(3));
            expect(q.options.toSet(), hasLength(q.options.length));
            expect(q.answer, inInclusiveRange(0, q.options.length - 1));
            // What the learner sees; the places of the options do not count.
            final asked = [
              q.kind,
              q.values,
              q.hand,
              q.finger,
              q.staff?.sign,
              q.expected,
              if (q.figure case KeyboardFigure(:final marked)) marked,
            ].join(' ');
            expect(asked, isNot(last));
            last = asked;
          }
        }
        expect(seen, kinds);
      });

      test('$id: one answer for everything does not pass', () {
        final needed = _lesson(id).practice.pass.minCorrect!;
        final rounds = _rounds(id).toList();
        final patterns = <bool Function(DrillQuestion)>[
          for (var i = 0; i < 5; i++) (q) => q.answer == i,
          for (final option in {
            for (final r in rounds)
              for (final q in r) q.expected,
          })
            (q) => q.expected == option,
        ];
        for (final hits in patterns) {
          final passed = rounds.where((r) => r.where(hits).length >= needed);
          expect(passed.length, lessThan(rounds.length ~/ 25));
        }
      });
    }

    test('tapped keys: the drawing has the named key once', () {
      for (final id in [_white, _black]) {
        final asked = <String>{};
        for (final q in _all(id)) {
          if (q.kind != DrillPromptKind.keyTap) continue;
          final f = q.figure! as KeyboardFigure;
          final name = q.values['v0']! as String;
          asked.add(name);
          expect(q.expected, name);
          expect(f.choices, [...f.choices]..sort());
          expect(f.choices, hasLength(q.options.length));
          for (final (i, midi) in f.choices.indexed) {
            expect(midi % 12, _pc(q.options[i]));
            expect(midi % 12 == _pc(name), i == q.answer);
            expect(q.optionSounds![i]!.notes.single.midi, midi);
          }
          expect(q.sound!.notes.single.midi, f.choices[q.answer]);
          // Every key to choose is in the drawing.
          final shown = KeyboardPlaces(
            f.first,
            f.whites,
          ).keys(const Size(320, 120)).map((k) => k.$1).toSet();
          expect(shown, containsAll(f.choices));
        }
        expect(asked, hasLength(id == _white ? 7 : 10));
      }
    });

    test('a marked black key: one of its two names is offered', () {
      final names = <String>{};
      for (final q in _all(_black)) {
        if (q.kind != DrillPromptKind.keyName) continue;
        final marked = (q.figure! as KeyboardFigure).marked!;
        expect(
          [
            for (final o in q.options)
              if (_pc(o) == marked % 12) o,
          ],
          [q.expected],
        );
        expect(q.sound!.notes.single.midi, marked);
        names.add(q.expected);
      }
      expect(names, hasLength(10));
    });

    test('fingers: thumb 1 … little 5, in either hand', () {
      final asked = <String>{};
      for (final q in _all(_finger)) {
        expect(q.options, ['1', '2', '3', '4', '5']);
        expect(q.expected, '${q.finger}');
        asked.add('${q.hand} ${q.finger}');
      }
      expect(asked, hasLength(10));
    });

    test('scale fingers: the maps of the lesson, for each key and hand', () {
      // As `explanation` of the lesson has it.
      final said = _lesson(_scales).explanation.map((t) => t.en).join(' ');
      expect(said, contains('1-2-3-1-2-3-4-5'));
      expect(said, contains('5-4-3-2-1-3-2-1'));
      expect(said, contains('1-2-3-4-1-2-3-4'));
      const notes = {
        'C': 'C D E F G A B',
        'G': 'G A B C D E F#',
        'F': 'F G A Bb C D E',
        'D': 'D E F# G A B C#',
        'Am': 'A B C D E F G#',
        'Em': 'E F# G A B C D#',
        'Dm': 'D E F G A Bb C#',
      };
      expect(_drill(_scales).params['keys'], notes.keys);
      for (final MapEntry(key: scale, value: spelled) in notes.entries) {
        expect(pianoScale(scale).map((n) => n.name).join(' '), spelled);
      }
      // No thumb on a black key, in any scale and hand.
      for (final scale in notes.keys) {
        for (final hand in ['right', 'left']) {
          // The three maps as the lesson writes them.
          expect(
            pianoScaleFingers(scale, hand).join('-'),
            hand == 'left'
                ? '5-4-3-2-1-3-2-1'
                : scale == 'F'
                ? '1-2-3-4-1-2-3-4'
                : '1-2-3-1-2-3-4-5',
          );
          final keys = [...pianoScale(scale), pianoScale(scale).first];
          for (final (i, f) in pianoScaleFingers(scale, hand).indexed) {
            if (f == 1) expect(keys[i].natural, isTrue, reason: scale);
          }
        }
      }
      final asked = <String>{};
      for (final q in _all(_scales)) {
        final scale = q.values['v0']! as String;
        final fingers = pianoScaleFingers(scale, q.hand!);
        final f = q.figure! as KeyboardFigure;
        expect(f.scale, hasLength(8));
        expect(f.scale.last - f.scale.first, 12);
        expect(
          [for (final m in f.scale) m % 12],
          [
            for (final n in [...pianoScale(scale), pianoScale(scale).first])
              n.pitchClass,
          ],
        );
        expect(q.sound!.notes.map((n) => n.midi), f.scale);
        asked.add('${q.kind.name} $scale ${q.hand}');
        if (q.kind == DrillPromptKind.scaleFinger) {
          expect(q.expected, '${fingers[f.scale.indexOf(f.marked!)]}');
          continue;
        }
        // The reverse: the asked finger plays the expected key and none of
        // the other notes, in either octave.
        expect(f.numbered, isFalse);
        for (final (i, midi) in f.choices.indexed) {
          expect(midi % 12, _pc(q.options[i]));
          final playedBy = {
            for (final (at, m) in f.scale.indexed)
              if (m % 12 == midi % 12) fingers[at],
          };
          expect(playedBy.contains(q.values['v1']), i == q.answer);
        }
      }
      expect(asked, hasLength(2 * 7 * 2));
    });

    test('signs, pedal and passages: each comes once in a round', () {
      for (final round in _rounds(_signs)) {
        expect({for (final q in round) q.expected}, hasLength(4));
        for (final q in round) {
          expect(q.staff!.sign, q.expected);
          expect(q.options.toSet(), staffSignNames);
        }
      }
      for (final id in [_pedal, _dry]) {
        for (final round in _rounds(id)) {
          expect({
            for (final q in round) q.values['v0'],
          }, (_drill(id).params['items']! as List).toSet());
        }
      }
    });

    test('pedal: what the lesson explains is the answer', () {
      const right = {
        'right_pedal': 'The right one',
        'dampers_lift': 'It lifts all the dampers',
        'ped_mark': 'Pedal down',
        'release_mark': 'Pedal up',
        'change_notch': 'Pedal up and quickly down again',
        'scale_steps': 'Without pedal: neighbouring notes',
        'staccato': 'Without pedal: the pedal would fill the silences',
        'rests': 'Without pedal: the pedal would fill the silences',
        'one_chord_broken': 'With pedal: the notes of one chord',
      };
      for (final q in [..._all(_pedal), ..._all(_dry)]) {
        expect(
          pianoAnswerCopy(q.expected).$1,
          startsWith(right[q.values['v0']]!),
        );
      }
    });

    test('a passage is heard dry, then with its notes ringing on', () {
      for (final q in _all(_dry).take(40)) {
        final notes = q.sound!.notes;
        final n = notes.length ~/ 2;
        final dry = notes.take(n).toList(), wet = notes.skip(n).toList();
        // Only the steps have neighbours to blur, only the chord has notes of
        // a chord.
        expect(
          {for (final d in dry) d.midi % 12}.length,
          switch (q.values['v0']) {
            'scale_steps' => greaterThan(3),
            'one_chord_broken' => 3,
            _ => 1,
          },
        );
        expect(wet.map((x) => x.midi), dry.map((x) => x.midi));
        final dryEnd = dry.last.at + dry.last.seconds;
        expect(wet.first.at, greaterThan(dryEnd));
        for (final (i, d) in dry.indexed) {
          if (i > 0) {
            expect(
              d.at,
              greaterThanOrEqualTo(dry[i - 1].at + dry[i - 1].seconds - 1e-9),
            );
          }
        }
        for (final w in wet) {
          expect(w.at + w.seconds, greaterThan(wet.last.at));
        }
      }
    });

    test('chord symbols: three notes and symbol belong together', () {
      const notes = {'C': 'C E G', 'Am': 'A C E', 'F': 'F A C', 'G': 'G B D'};
      for (final q in _all(_symbols)) {
        final toNotes = q.kind == DrillPromptKind.chordTones;
        final symbol = toNotes ? q.values['v0'] : q.expected;
        final spelled = toNotes ? q.expected : q.values['v0'];
        expect(spelled, notes[symbol]);
        expect(q.options, hasLength(4));
      }
    });

    test('the practice map is one ordering task, in the lesson\'s order', () {
      final drill = _drill(_map);
      expect(isRustDrill(drill), isTrue);
      expect(canRunDrill(drill), isTrue);
      const order = [
        DrillCopy.mapKeyAndTime,
        DrillCopy.mapHands,
        DrillCopy.mapSections,
        DrillCopy.mapHardest,
        DrillCopy.mapOrder,
      ];
      for (var seed = 0; seed < 40; seed++) {
        final q = RustDrills.shared.questions(drill, seed: seed)!.single;
        expect(q.order.map(careStepCopy), order);
        expect(q.options, isNot(q.order));
      }
    });

    test('a set the screen cannot show stays closed', () {
      V1Drill changed(String id, String key, Object? value) {
        final d = _drill(id);
        return V1Drill(d.type, d.count, {...d.params, key: value});
      }

      final bad = [
        changed(_white, 'notes', ['C', 'D', 'E']),
        changed(_white, 'notes', ['C', 'D', 'E', 'H']),
        changed(_white, 'notes', ['C', 'D', 'E', 'E']),
        changed(_white, 'diagram', 'staff'),
        changed(_black, 'names', ['C♯', 'D♭', 'D♯', 'E♭']),
        changed(_black, 'names', ['C♯', 'E♯', 'F♯', 'G♯', 'A♯']),
        changed(_finger, 'fingers', [0, 1, 2]),
        changed(_finger, 'hands', null),
        changed(_finger, 'hands', ['both']),
        changed(_scales, 'keys', ['C', 'B']),
        changed(_scales, 'hands', <String>[]),
        changed(_signs, 'set', ['bar_line', 'final_bar_line', 'coda']),
        changed(_pedal, 'items', ['right_pedal', 'half_pedal']),
        changed(_dry, 'items', ['scale_steps', 'chord_change']),
        changed(_symbols, 'symbols', ['C', 'F', 'G7sus']),
        changed(_symbols, 'directions', ['by_ear']),
        changed(_map, 'items', ['sections', 'hardest_bars', 'x', 'y', 'z']),
      ];
      for (final d in bad) {
        expect(canRunDrill(d), isFalse, reason: '${d.params}');
        expect(() => generateDrill(d, seed: 1), throwsUnsupportedError);
      }
    });
  });

  group('keyboard', () {
    test('the keys lie where a real keyboard has them', () {
      const size = Size(320, 120);
      // From F4: a black key on the left edge would be E♯, so there is none.
      const from5 = KeyboardPlaces(65, 10);
      final keys = [for (final (m, _) in from5.keys(size)) m]..sort();
      expect(keys, [for (var m = 65; m <= 82; m++) m]);
      // From D4 the C♯ beside it shows half.
      const from2 = KeyboardPlaces(62, 8);
      final at2 = {for (final (m, r) in from2.keys(size)) m: r};
      expect(at2.keys.where((m) => m < 62), [61]);
      expect(at2[61]!.left, isNegative);
      expect(at2[61]!.right, isPositive);
      // Black keys come last; D♯5 shows half on the right.
      expect(from2.keys(size).last.$1, 75);
    });

    testWidgets('a tap on a key answers, a tap beside the choices does not', (
      tester,
    ) async {
      _view(tester, const Size(400, 900));
      await _open(tester, _white);
      final q = _session(tester).current;
      final f = q.figure! as KeyboardFigure;
      final drawn = find.byKey(const Key('drill-piano-keys'));
      final box = tester.getRect(drawn);
      Offset on(int midi) {
        final (_, place) = KeyboardPlaces(
          f.first,
          f.whites,
        ).keys(box.size).firstWhere((k) => k.$1 == midi);
        return box.topLeft + Offset(place.center.dx, place.bottom - 4);
      }

      final other = [
        for (var m = f.first; m < f.first + 12; m++)
          if (!f.choices.contains(m)) m,
      ].first;
      await tester.tapAt(on(other));
      await tester.pumpAndSettle();
      expect(_session(tester).answered, isFalse);
      expect(find.text('Key 1'), findsOneWidget);
      await tester.tapAt(on(f.choices[q.answer]));
      await tester.pumpAndSettle();
      expect(_session(tester).chosen, q.answer);
      expect(_text(tester, 'drill-feedback'), DrillCopy.matches.$1);
      expect(find.text('Key 1'), findsNothing);
      expect(find.text('Key ${q.answer + 1} · ${q.expected}'), findsOneWidget);
      // The answer stands.
      await tester.tapAt(on(f.choices[(q.answer + 1) % 4]));
      await tester.pumpAndSettle();
      expect(_session(tester).chosen, q.answer);
    });

    testWidgets('a black key over a choice takes the touch', (tester) async {
      _view(tester, const Size(400, 900));
      await _open(tester, _white);
      final f = _session(tester).current.figure! as KeyboardFigure;
      final box = tester.getRect(find.byKey(const Key('drill-piano-keys')));
      final keys = {
        for (final (m, r) in KeyboardPlaces(f.first, f.whites).keys(box.size))
          m: r,
      };
      final black = keys.keys.firstWhere(
        (m) =>
            KeyboardPlaces.black(m) &&
            keys[m]!.left > 0 &&
            (f.choices.contains(m - 1) || f.choices.contains(m + 1)),
      );
      final white = f.choices.contains(black - 1) ? black - 1 : black + 1;
      final over = keys[black]!.intersect(keys[white]!).center;
      await tester.tapAt(box.topLeft + over);
      await tester.pumpAndSettle();
      expect(_session(tester).answered, isFalse);
    });

    testWidgets('a hardware keyboard reaches and answers with a key', (
      tester,
    ) async {
      _view(tester, const Size(400, 900));
      await _open(tester, _white);
      final q = _session(tester).current;
      final f = q.figure! as KeyboardFigure;
      final key = find.byKey(Key('drill-piano-key-${f.choices[q.answer]}'));
      bool focused() => find
          .descendant(of: key, matching: find.byType(Focus))
          .evaluate()
          .any(
            (e) => Focus.of(
              tester.element(find.byWidget((e.widget as Focus).child)),
            ).hasPrimaryFocus,
          );
      for (var i = 0; i < 30 && !focused(); i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
      }
      expect(focused(), isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(_session(tester).chosen, q.answer);
    });

    testWidgets('a screen reader hears where a key is, not its name', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      _view(tester, const Size(400, 1000));
      await _open(tester, _white);
      final context = tester.element(find.byType(DrillKeyboard));
      final places = [for (var m = 60; m < 72; m++) keyPlace(context, m)];
      expect(places.toSet(), hasLength(12));
      expect(places[0], 'white key just left of a group of 2 black keys');
      expect(places[9], 'white key between black keys 2 and 3 of a group of 3');
      expect(places[10], 'black key 3 of a group of 3');
      final q = _session(tester).current;
      final f = q.figure! as KeyboardFigure;
      for (final (i, midi) in f.choices.indexed) {
        expect(
          tester.getSemantics(find.byKey(Key('drill-option-$i'))).label,
          'Key ${i + 1}. ${places[midi % 12]}',
        );
      }
      var seed = 0;
      do {
        await _open(tester, _black, seed: seed++);
      } while (_session(tester).current.kind != DrillPromptKind.keyName);
      final marked =
          (_session(tester).current.figure! as KeyboardFigure).marked!;
      expect(find.bySemanticsLabel(places[marked % 12]), findsOneWidget);
      // The two ends of a scale lie at the same place: the number differs.
      final ends = <int, String>{};
      for (seed = 0; ends.length < 2 && seed < 200; seed++) {
        await _open(tester, _scales, seed: seed);
        final f = _session(tester).current.figure! as KeyboardFigure;
        if (f.marked == null) continue;
        final n = f.scale.indexOf(f.marked!) + 1;
        if (n != 1 && n != 8) continue;
        ends[n] = 'Key $n. ${places[f.marked! % 12]}';
        expect(find.bySemanticsLabel(ends[n]!), findsOneWidget);
      }
      expect(ends.keys, unorderedEquals([1, 8]));
      handle.dispose();
    });

    test('no question marks a key in a group cut by the edge', () {
      for (final q in [..._all(_white), ..._all(_black)]) {
        final f = q.figure! as KeyboardFigure;
        final drawn = [
          for (final (m, _) in KeyboardPlaces(
            f.first,
            f.whites,
          ).keys(const Size(320, 120)))
            if (!KeyboardPlaces.black(m)) m,
        ];
        for (final m in [?f.marked, ...f.choices]) {
          final (from, to) = m % 12 < 5 ? (0, 4) : (5, 11);
          expect(drawn, containsAll([m - m % 12 + from, m - m % 12 + to]));
        }
      }
    });

    testWidgets('Polish writes the root of a minor key small', (tester) async {
      Future<String> name(String tag, String scale) async {
        await tester.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            locale: localeForLanguageTag(tag),
            supportedLocales: appSupportedLocales,
            localizationsDelegates: appLocalizationsDelegates,
            home: Builder(
              builder: (context) => Text(pianoScaleName(context, scale)),
            ),
          ),
        );
        await tester.pumpAndSettle();
        return tester.widget<Text>(find.byType(Text)).data!;
      }

      expect(await name('pl', 'Am'), startsWith('a-moll'));
      expect(await name('pl', 'C'), startsWith('C'));
      expect(await name('de', 'Am'), startsWith('A-Moll'));
    });

    testWidgets('repaints when what it shows changes', (tester) async {
      late OstinatoPalette palette;
      await tester.pumpWidget(
        practiceHost(
          Builder(
            builder: (context) {
              palette = OstinatoPalette.of(context);
              return const SizedBox();
            },
          ),
        ),
      );
      DrillKeyboardPainter keys({List<int> marked = const [], int? chosen}) =>
          DrillKeyboardPainter(
            marked: marked,
            palette: palette,
            chosen: chosen,
          );
      expect(keys().shouldRepaint(keys()), isFalse);
      expect(keys(marked: [60]).shouldRepaint(keys()), isTrue);
      expect(keys(chosen: 60).shouldRepaint(keys()), isTrue);
      DrillHandPainter hand(bool mirrored) =>
          DrillHandPainter(marked: 0, palette: palette, mirrored: mirrored);
      expect(hand(true).shouldRepaint(hand(true)), isFalse);
      expect(hand(true).shouldRepaint(hand(false)), isTrue);
    });
  });

  testWidgets('hand: thumb first, the right hand mirrored, the finger said', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    _view(tester, const Size(400, 1000));
    const fingers = ['thumb', 'index', 'middle', 'ring', 'little'];
    final seen = <String>{};
    for (var seed = 0; seed < 12; seed++) {
      await _open(tester, _finger, seed: seed);
      final q = _session(tester).current;
      final hand =
          tester
                  .widget<CustomPaint>(find.byKey(const Key('drill-hand')))
                  .painter!
              as DrillHandPainter;
      expect(hand.marked, q.finger! - 1);
      expect(hand.mirrored, q.hand == 'right');
      expect(_text(tester, 'drill-prompt'), DrillCopy.handFinger.$1);
      expect(_text(tester, 'drill-which-hand'), 'Hand: ${q.hand}');
      expect(
        find.bySemanticsLabel(RegExp('^${fingers[q.finger! - 1]}')),
        findsOneWidget,
      );
      seen.add(q.hand!);
    }
    expect(seen, {'right', 'left'});
    handle.dispose();
  });

  testWidgets('staff: each sign is drawn and described without its name', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    _view(tester, const Size(400, 1000));
    final seen = <String>{};
    for (var seed = 0; seen.length < 5 && seed < 60; seed++) {
      await _open(tester, _signs, seed: seed);
      final sign = _session(tester).current.staff!.sign!;
      if (!seen.add(sign)) continue;
      final said = staffSignSeen(sign).$1;
      expect(said, isNot(matches(RegExp('repeat|end|bar|double|final'))));
      expect(find.bySemanticsLabel(said), findsOneWidget);
      final staff = find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is DrillStaffPainter,
      );
      // Two dots at each end, on the lines with repeats only.
      final dots = sign.startsWith('repeat') ? 4 : 0;
      expect(staff, paintsExactlyCountTimes(#drawCircle, dots));
      final thin = <double>[], thick = <double>[];
      final marks = <RRect>[];
      expect(
        staff,
        paints..everything((method, args) {
          if (method == #drawRRect) marks.add(args[0] as RRect);
          if (method == #drawLine) {
            final from = args[0] as Offset, to = args[1] as Offset;
            final wide = (args[2] as Paint).strokeWidth > 2.5;
            if (from.dx == to.dx) (wide ? thick : thin).add(from.dx);
          }
          return true;
        }),
      );
      // The thick line ends the piece or stands at a repeat.
      expect(
        thick,
        hasLength(switch (sign) {
          'double_bar_line' => 0,
          'repeat_start' || 'repeat_end' => 2,
          _ => 1,
        }),
      );
      final lines = [...thin, ...thick]..sort();
      bool marked(double x) => marks.any((r) => r.left < x && x < r.right);
      expect(marks, isNotEmpty);
      expect(marked(lines.last), !{'bar_line', 'repeat_start'}.contains(sign));
      if (dots > 0) expect(marked(lines.first), sign == 'repeat_start');
    }
    expect(seen, staffSignNames);
    expect({for (final s in seen) staffSignSeen(s)}, hasLength(5));
    handle.dispose();
  });

  testWidgets('Turkish: note names are Do Re Mi, "minör" is said', (
    tester,
  ) async {
    _view(tester, const Size(400, 1000));
    var seed = 0;
    do {
      await _open(tester, _scales, seed: seed++, locale: 'tr');
    } while (_session(tester).current.values['v0'] != 'Am');
    expect(
      _text(tester, 'drill-prompt'),
      contains('A (La) armonik minör gamı'),
    );
    await _open(tester, _symbols, locale: 'tr');
    while (_session(tester).current.kind != DrillPromptKind.symbolOfNotes) {
      await _answer(tester, right: true);
      await _tap(tester, 'drill-next');
    }
    expect(
      _text(tester, 'drill-prompt'),
      matches(RegExp(r'\((Do|Fa|Sol|La)\) · .*\((Mi|La|Si|Do)\) · ')),
    );
  });

  for (final id in [..._sets.keys, _map]) {
    group(id, () {
      testWidgets('right answers pass, others do not', (tester) async {
        _view(tester, const Size(700, 1600));
        for (final right in [true, false]) {
          await _open(tester, id);
          while (!_session(tester).finished) {
            await _answer(tester, right: right || _session(tester).isReview);
            final said = _text(tester, 'drill-feedback');
            if (right) expect(said, DrillCopy.matches.$1);
            expect(said.toLowerCase(), isNot(contains('wrong')));
            await _tap(tester, 'drill-next');
          }
          expect(
            _text(tester, 'drill-verdict'),
            (right ? DrillCopy.passed : DrillCopy.notYet).$1,
          );
        }
        expect(tester.takeException(), isNull);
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
                  // A round with every kind of the set.
                  seed: 5,
                ),
              ),
            );
            await tester.pumpAndSettle();
            final kinds = <DrillPromptKind>{};
            while (!_session(tester).finished &&
                kinds.length < (_sets[id]?.length ?? 1)) {
              final fresh = kinds.add(_session(tester).current.kind);
              await _answer(tester, right: !fresh);
              expect(tester.takeException(), isNull, reason: at);
              expect(clippedParagraphs(tester), isEmpty, reason: at);
              await _tap(tester, 'drill-next');
            }
            expect(kinds, _sets[id] ?? {DrillPromptKind.careOrder});
          }
        }
      });

      testWidgets('screen reader: every target is named and large enough', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        _view(tester, const Size(360, 1600));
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
}
