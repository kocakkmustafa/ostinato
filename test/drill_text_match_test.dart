// YENİ-54: three guitar text matching sets run in the Dart generator (the
// founder's exception of 2026-12-17); every other closed lesson stays closed.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/drill/drill_generator.dart';
import 'package:ostinato/app/drill/drill_screen.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';

import 'support/practice_host.dart';

V1Lesson lesson(String id) => V1Lesson.fromJson(
  jsonDecode(File('content/v1/gtr/$id.json').readAsStringSync()),
);

/// Situation -> (answer, shown in the prompt), written out by hand from each
/// lesson's own explanation. `arrows_with_two_gaps` is not backed by the
/// lesson text and is left out on purpose.
const tables = <String, Map<String, (String, String)>>{
  'gtr-s1-m03-11': {
    'very_slow': ('largo', 'very_slow'),
    'slow': ('adagio', 'slow'),
    'walking_pace': ('andante', 'walking_pace'),
    'medium': ('moderato', 'medium'),
    'fast': ('allegro', 'fast'),
    'slowest_of_the_five': ('largo', 'slowest_of_the_five'),
    'fastest_of_the_five': ('allegro', 'fastest_of_the_five'),
  },
  'gtr-s2-m06-14': {
    'four_down_arrows': ('all_down', '↓ ↓ ↓ ↓'),
    'one_down_arrow_per_beat': ('all_down', '1 ↓   2 ↓   3 ↓   4 ↓'),
    'eight_alternating_arrows': ('down_up_eighths', '↓ ↑ ↓ ↑ ↓ ↑ ↓ ↑'),
    'down_up_arrows_each_beat': (
      'down_up_eighths',
      '1 ↓↑   2 ↓↑   3 ↓↑   4 ↓↑',
    ),
    'd_du_udu_arrows': ('d_du_udu', '↓   ↓ ↑   ↑ ↓ ↑'),
  },
  'gtr-s2-m07-11': {
    'd_sus4': ('suspended', 'Dsus4'),
    'a_sus2': ('suspended', 'Asus2'),
    'e7': ('dominant_seventh', 'E7'),
    'a7': ('dominant_seventh', 'A7'),
    'c_add9': ('added_ninth', 'Cadd9'),
    'g_add9': ('added_ninth', 'Gadd9'),
  },
};

/// What the learner reads, written out by hand: the question for each shown
/// value and the label of each choice (English source text).
String promptOf(String id, String shown) => switch (id) {
  'gtr-s1-m03-11' => switch (shown) {
    'very_slow' => 'Which tempo word means very slow?',
    'slow' => 'Which tempo word means slow?',
    'walking_pace' => 'Which tempo word means a walking pace?',
    'medium' => 'Which tempo word means medium speed?',
    'fast' => 'Which tempo word means fast?',
    'slowest_of_the_five' => 'Which of the five tempo words is the slowest?',
    _ => 'Which of the five tempo words is the fastest?',
  },
  'gtr-s2-m06-14' => 'Which pattern name fits these arrows? $shown',
  _ => 'Match the chord symbol $shown to its kind.',
};

const labels = <String, String>{
  'largo': 'Largo',
  'adagio': 'Adagio',
  'andante': 'Andante',
  'moderato': 'Moderato',
  'allegro': 'Allegro',
  'all_down': 'All down',
  'down_up_eighths': 'Down-up eighths',
  'd_du_udu': 'D DU UDU',
  'suspended': 'Suspended (sus)',
  'dominant_seventh': 'Dominant seventh',
  'added_ninth': 'Added ninth (add9)',
};

void main() {
  final catalog = V1CourseCatalog([
    for (final f in Directory('content/v1/gtr').listSync())
      if (f is File && f.path.endsWith('.json'))
        V1Lesson.fromJson(jsonDecode(f.readAsStringSync())),
  ]);

  for (final MapEntry(key: id, value: table) in tables.entries) {
    group(id, () {
      final drill = lesson(id).practice.drill!;
      final choices = (drill.params['choices'] as List).cast<String>();

      test('opens: supported, drillReady, three or more options', () {
        expect(supportsDrill(drill), isTrue);
        expect(
          catalog.lessons.firstWhere((l) => l.id == id).drillReady,
          isTrue,
        );
        expect(choices.length, greaterThanOrEqualTo(3));
      });

      test('every answer is one of the choices; every entry is covered', () {
        final seen = <String>{};
        for (var seed = 0; seed < 200; seed++) {
          final qs = generateDrill(drill, seed: seed);
          expect(qs, hasLength(drill.count));
          for (final q in qs) {
            expect(q.options.toSet(), choices.toSet());
            expect(q.options, hasLength(choices.length));
            expect(choices, contains(q.expected));
            final shown = q.values['v0'];
            final hits = table.entries.where((e) => e.value.$2 == shown);
            expect(hits, isNotEmpty, reason: '$shown');
            expect(hits.map((e) => e.value.$1), contains(q.expected));
            seen.addAll(hits.map((e) => e.key));
          }
        }
        expect(seen, table.keys.toSet());
      });

      test('the same seed replays the same session', () {
        String key(List<DrillQuestion> qs) =>
            [for (final q in qs) '${q.kind}${q.values}${q.options}${q.answer}']
                .join('|');
        expect(
          key(generateDrill(drill, seed: 11)),
          key(generateDrill(drill, seed: 11)),
        );
        expect(
          key(generateDrill(drill, seed: 11)),
          isNot(key(generateDrill(drill, seed: 12))),
        );
      });

      testWidgets('screen: every shown value has its question and labels', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(900, 2400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final shownValues = {for (final row in table.values) row.$2};
        final seen = <String>{};
        for (var seed = 1; seed <= 12 && seen.length < shownValues.length;) {
          final qs = generateDrill(drill, seed: seed);
          await tester.pumpWidget(
            practiceHost(
              DrillScreen(
                key: ValueKey(seed),
                drill: drill,
                title: 'Drill',
                seed: seed,
              ),
            ),
          );
          await tester.pumpAndSettle();
          for (final q in qs) {
            final shown = q.values['v0']! as String;
            seen.add(shown);
            expect(
              tester.widget<Text>(find.byKey(const Key('drill-prompt'))).data,
              promptOf(id, shown),
            );
            for (var i = 0; i < q.options.length; i++) {
              expect(
                find.descendant(
                  of: find.byKey(Key('drill-option-$i')),
                  matching: find.text(labels[q.options[i]]!),
                ),
                findsOneWidget,
                reason: q.options[i],
              );
            }
            await tester.tap(find.byKey(Key('drill-option-${q.answer}')));
            await tester.pump();
            await tester.ensureVisible(find.byKey(const Key('drill-next')));
            await tester.tap(find.byKey(const Key('drill-next')));
            await tester.pumpAndSettle();
          }
          expect(find.byKey(const Key('drill-score')), findsOneWidget);
          seed++;
        }
        expect(seen, shownValues);
      });
    });
  }

  // Closed on purpose: the two-choice sets (the guitar rule wants three or
  // more options), and the six lessons the scope note names.
  const stayClosed = <String, String>{
    'gtr-s1-m01-10': 'peg_turn_pitch: two choices',
    'gtr-s1-m02-11': 'tab_or_note_name: two choices',
    'gtr-s1-m04-12': 'chord diagram (Rust slice 1, not bridged)',
    'gtr-s3-m14-13': 'diminished roman numerals (not bridged)',
    'gtr-s1-m01-01': 'guitar parts illustration',
    'gtr-s1-m01-09': 'ordering without a form',
    'gtr-s1-test': 'open strings by ear (held)',
    'gtr-s2-m07-08': 'repeat-sign glyphs',
  };
  for (final MapEntry(key: id, value: why) in stayClosed.entries) {
    test('$id ($why) stays closed', () {
      final drill = lesson(id).practice.drill!;
      expect(supportsDrill(drill), isFalse, reason: id);
      expect(() => generateDrill(drill, seed: 1), throwsUnsupportedError);
      expect(catalog.lessons.firstWhere((l) => l.id == id).drillReady, isFalse);
    });
  }
}
