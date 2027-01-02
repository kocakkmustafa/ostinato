import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/correction/correction_advice.dart';
import 'package:ostinato/app/correction/note_comparison.dart';
import 'package:ostinato/app/correction/take_confidence.dart';
import 'package:ostinato/app/practice/loop/practice_marks.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';

import 'take_builder.dart';

CorrectionAdvice? advice(PracticeRunSummary s, {bool rhythm = false}) =>
    adviceFor(
      s,
      score: rhythm ? rhythmScore : pitchScore,
      lesson: lesson,
      freeTempo: false,
    );

void main() {
  group('below the limit', () {
    // Each of these takes holds a different note that would otherwise be named.
    final unclear = {
      'too few heard': take([d, c, c, c, c, u, u, u]),
      'heard above the card limit, below the result limit': take([
        d, c, c, c, c, c, u, u, //
      ]),
      'too few decided': take([d, c]),
      'capture missing': take([d, c, c, c, c, c, c, c], notJudged: [5, 6, 7]),
    };

    for (final MapEntry(:key, :value) in unclear.entries) {
      test('$key: nothing is said and no note is a different one', () {
        expect(takeIsClear(value), isFalse);
        expect(advice(value), isNull);
        final notes = compareTake(value, pitchScore);
        expect(notes, isNotEmpty);
        for (final note in notes) {
          expect(note.mark, PracticeMark.couldNotHear);
          expect(note.playedMidi, isNull);
          expect(note.timing, isNull);
        }
      });
    }

    test('a rhythm line says nothing either', () {
      final s = take(
        [d, d, d, u, u, u, u, u],
        rhythm: true,
        timing: {0: -150, 1: -150, 2: -150},
      );
      expect(advice(s, rhythm: true), isNull);
    });
  });

  group('comparison', () {
    test('expected beside played, bar numbers as the lesson counts them', () {
      final notes = compareTake(take([c, c, c, c, c, d, c, u]), pitchScore);
      expect(notes, hasLength(8));
      expect(notes[5].bar, 2);
      expect(notes[5].mark, PracticeMark.differentNote);
      expect(notes[5].expectedMidi, 41);
      expect(notes[5].playedMidi, 42);
      expect(notes[0].playedMidi, 40);
      expect(notes[7].mark, PracticeMark.couldNotHear);
      expect(notes[7].playedMidi, isNull);
    });

    test('a different note without a heard pitch is not a finding', () {
      final s = take([d, c, c, c, c, c, c, c], played: {0: null});
      expect(compareTake(s, pitchScore).first.mark, PracticeMark.couldNotHear);
      expect(advice(s), isNull);
    });

    test('notes never reached are left out', () {
      expect(compareTake(take([c, c, c, c]), pitchScore), hasLength(4));
    });

    test('a rhythm line says early or late', () {
      final s = take(
        [d, d, c, c, c, c, c, c],
        rhythm: true,
        timing: {0: -150, 1: 150},
      );
      final notes = compareTake(s, rhythmScore);
      expect(notes[0].timing, NoteTiming.early);
      expect(notes[1].timing, NoteTiming.late);
    });
  });

  group('advice', () {
    test('names the first note that differed', () {
      final a = advice(take([c, c, c, c, c, d, d, c]))!;
      expect(a.kind, CorrectionKind.otherNote);
      expect(a.values, {'bar': 2, 'expected': 'F', 'heard': 'F♯'});
    });

    test('octave and tuning have sentences of their own', () {
      for (final (heard, kind) in [
        (52, CorrectionKind.octaveHigher),
        (28, CorrectionKind.octaveLower),
        (40, CorrectionKind.offPitch),
      ]) {
        final a = advice(take([d, c, c, c, c, c, c, c], played: {0: heard}))!;
        expect(a.kind, kind);
        expect(a.values, {'bar': 1, 'expected': 'E'});
      }
    });

    test('nothing differed: nothing to say', () {
      expect(advice(take([c, c, c, c, c, c, c, c])), isNull);
    });

    test('a rhythm line says what the card says', () {
      for (final (marks, timing, kind) in [
        ([d, d, d, c, c, c, c, c], -150.0, CorrectionKind.early),
        ([d, d, d, c, c, c, c, c], 150.0, CorrectionKind.late),
      ]) {
        final a = advice(
          take(marks, rhythm: true, timing: {0: timing, 1: timing, 2: timing}),
          rhythm: true,
        )!;
        expect(a.kind, kind);
        expect(a.values, {'bar': 1});
      }
    });

    test('beats not heard are named only where the result still counts', () {
      final marks = [u, u, c, c, c, c, c, c];
      expect(advice(take(marks, rhythm: true), rhythm: true), isNull);
      final a = advice(
        take(marks, rhythm: true, everyNoteCounts: true),
        rhythm: true,
      )!;
      expect(a.kind, CorrectionKind.missedBeat);
    });

    test('one late beat alone is no finding', () {
      final s = take([d, c, c, c, c, c, c, c], rhythm: true, timing: {0: 150});
      expect(advice(s, rhythm: true), isNull);
    });
  });
}
