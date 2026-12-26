// YENİ-54: five guitar text matching sets run in the Dart generator (the
// founder's exceptions of 2026-12-17 and 2026-12-18); every other closed
// lesson stays closed.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/drill/drill_generator.dart';
import 'package:ostinato/app/drill/drill_screen.dart';
import 'package:ostinato/app/drill/rust_drills.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';

import 'support/practice_host.dart';

V1Lesson lesson(String id) => V1Lesson.fromJson(
  jsonDecode(File('content/v1/gtr/$id.json').readAsStringSync()),
);

/// The drill of a lesson, or of the one part of a test that has one.
V1Drill drillOf(String id) {
  final practice = lesson(id).practice;
  return practice.drill ??
      practice.sections.singleWhere((s) => s.drill != null).drill!;
}

/// Situation -> (answer, shown in the prompt), written out by hand from each
/// lesson's own explanation. `arrows_with_two_gaps` and
/// `a_in_the_chord_text` are not backed by the lesson text and are left out on
/// purpose.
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
  'gtr-s1-m01-10': {
    'wind_string_onto_post': (
      'string_tighter_pitch_up',
      'wind_string_onto_post',
    ),
    'unwind_string_from_post': (
      'string_looser_pitch_down',
      'unwind_string_from_post',
    ),
    'pitch_too_low': ('string_tighter_pitch_up', 'pitch_too_low'),
    'pitch_too_high': ('string_looser_pitch_down', 'pitch_too_high'),
    'string_goes_slack': ('string_looser_pitch_down', 'string_goes_slack'),
    'string_pulls_tight': ('string_tighter_pitch_up', 'string_pulls_tight'),
  },
  'gtr-s1-m02-11': {
    'three_on_the_lowest_line': ('tab_number', 'three_on_the_lowest_line'),
    'e_in_the_staff': ('note_name', 'e_in_the_staff'),
    'zero_on_a_string_line': ('tab_number', 'zero_on_a_string_line'),
    'g_named_in_a_song_sheet': ('note_name', 'g_named_in_a_song_sheet'),
    'two_on_the_fifth_line': ('tab_number', 'two_on_the_fifth_line'),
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
  'gtr-s1-m01-10' => switch (shown) {
    'wind_string_onto_post' =>
      'You wind the string onto the post. What happens?',
    'unwind_string_from_post' =>
      'You unwind the string from the post. What happens?',
    'pitch_too_low' => 'The pitch is too low. What must the peg turn do?',
    'pitch_too_high' => 'The pitch is too high. What must the peg turn do?',
    'string_goes_slack' => 'The string goes slack. What happens?',
    _ => 'The string pulls tight. What happens?',
  },
  'gtr-s1-m02-11' => switch (shown) {
    'three_on_the_lowest_line' =>
      'A 3 sits on the lowest line. Is it a TAB number or a note name?',
    'e_in_the_staff' =>
      'E is written in the staff. Is it a TAB number or a note name?',
    'zero_on_a_string_line' =>
      'A 0 sits on a string line. Is it a TAB number or a note name?',
    'g_named_in_a_song_sheet' =>
      'A song sheet names G. Is it a TAB number or a note name?',
    _ => 'A 2 sits on the fifth line. Is it a TAB number or a note name?',
  },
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
  'string_tighter_pitch_up': 'Tighter string, higher pitch',
  'string_looser_pitch_down': 'Looser string, lower pitch',
  'tab_number': 'TAB number',
  'note_name': 'Note name',
};

/// The only two lessons that may have two options (founder, 2026-12-18);
/// every other set needs three or more. Do not grow this set.
const twoChoiceLessons = {'gtr-s1-m01-10', 'gtr-s1-m02-11'};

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

      test('opens: supported, drillReady, option count', () {
        expect(supportsDrill(drill), isTrue);
        expect(
          catalog.lessons.firstWhere((l) => l.id == id).drillReady,
          isTrue,
        );
        if (twoChoiceLessons.contains(id)) {
          expect(choices, hasLength(2));
        } else {
          expect(choices.length, greaterThanOrEqualTo(3));
        }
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
        String key(List<DrillQuestion> qs) => [
          for (final q in qs) '${q.kind}${q.values}${q.options}${q.answer}',
        ].join('|');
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

  test(
    'the two-choice exception is exactly two lessons, both with 2 options',
    () {
      expect(twoChoiceLessons, {'gtr-s1-m01-10', 'gtr-s1-m02-11'});
      for (final id in twoChoiceLessons) {
        expect(tables.keys, contains(id));
        expect(lesson(id).practice.drill!.params['choices'], hasLength(2));
      }
      // No other open set may have fewer than three options.
      for (final id in tables.keys.where(
        (i) => !twoChoiceLessons.contains(i),
      )) {
        expect(
          lesson(id).practice.drill!.params['choices'] as List,
          hasLength(greaterThanOrEqualTo(3)),
          reason: id,
        );
      }
    },
  );

  // Two choices must not make the answers guessable: the "not twice in a row"
  // rule is about the shown value, so answers may repeat.
  for (final id in twoChoiceLessons) {
    test('$id: shown values never repeat, answers repeat and vary', () {
      final drill = lesson(id).practice.drill!;
      var sessions = 0;
      var withRepeat = 0;
      var alternating = 0;
      final answers = <String>{};
      for (var seed = 0; seed < 300; seed++) {
        final qs = generateDrill(drill, seed: seed);
        sessions++;
        var repeat = false;
        var alternates = true;
        for (var i = 0; i < qs.length; i++) {
          answers.add(qs[i].expected);
          if (i == 0) continue;
          expect(qs[i].values['v0'], isNot(qs[i - 1].values['v0']), reason: id);
          if (qs[i].expected == qs[i - 1].expected) {
            repeat = true;
            alternates = false;
          }
        }
        if (repeat) withRepeat++;
        if (alternates) alternating++;
      }
      expect(withRepeat, greaterThan(sessions * 0.8));
      expect(alternating, lessThan(sessions * 0.1));
      expect(answers, (drill.params['choices'] as List).toSet());
    });
  }

  test('matchSets: exactly two sets have two choices', () {
    expect(
      {
        for (final e in matchSets.entries)
          if (e.value.choices.length == 2) e.key,
      },
      {'peg_turn_pitch', 'tab_or_note_name'},
    );
  });

  // The six lessons the scope note names have no Dart producer. O2-143: Rust
  // asks them (test/o2_143_six_lessons_test.dart); the Level 1 test stays held.
  const fromRust = <String, String>{
    'gtr-s1-m04-12': 'chord diagram',
    'gtr-s3-m14-13': 'diminished roman numerals',
    'gtr-s1-m01-01': 'guitar parts illustration',
    'gtr-s1-m01-09': 'ordering',
    'gtr-s1-test': 'open strings by ear (held)',
    'gtr-s2-m07-08': 'repeat-sign glyphs',
  };
  for (final MapEntry(key: id, value: why) in fromRust.entries) {
    test('$id ($why) comes from Rust', () {
      final drill = drillOf(id);
      expect(supportsDrill(drill), isFalse, reason: id);
      expect(() => generateDrill(drill, seed: 1), throwsUnsupportedError);
      expect(isRustDrill(drill), isTrue, reason: id);
      expect(
        catalog.lessons.firstWhere((l) => l.id == id).drillReady,
        id != 'gtr-s1-test',
      );
    });
  }
}
