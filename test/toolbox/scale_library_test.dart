import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/drill/drill_theory.dart';
import 'package:ostinato/app/toolbox/scale_library.dart';
import 'package:ostinato/app/toolbox/toolbox_instrument.dart';

const _semitones = {
  ScaleKind.major: [0, 2, 4, 5, 7, 9, 11],
  ScaleKind.naturalMinor: [0, 2, 3, 5, 7, 8, 10],
  ScaleKind.harmonicMinor: [0, 2, 3, 5, 7, 8, 11],
  ScaleKind.melodicMinor: [0, 2, 3, 5, 7, 9, 11],
  ScaleKind.majorPentatonic: [0, 2, 4, 7, 9],
  ScaleKind.minorPentatonic: [0, 3, 5, 7, 10],
  ScaleKind.blues: [0, 3, 5, 6, 7, 10],
};

String _names(String tonic, ScaleKind kind) =>
    scaleNotes(SpelledNote.parse(tonic), kind).map((n) => n.name).join(' ');

void main() {
  test('notes are spelled by letter', () {
    expect(_names('C', ScaleKind.major), 'C D E F G A B');
    expect(_names('F', ScaleKind.major), 'F G A Bb C D E');
    expect(_names('F#', ScaleKind.major), 'F# G# A# B C# D# E#');
    expect(_names('A', ScaleKind.harmonicMinor), 'A B C D E F G#');
    expect(_names('D', ScaleKind.melodicMinor), 'D E F G A B C#');
    expect(_names('G', ScaleKind.majorPentatonic), 'G A B D E');
    expect(_names('E', ScaleKind.minorPentatonic), 'E G A B D');
    expect(_names('A', ScaleKind.blues), 'A C D Eb E G');
  });

  test('every run on every instrument is right and inside range', () {
    for (final instrument in ToolboxInstrument.values) {
      for (final kind in ScaleKind.values) {
        final tonics = scaleTonics(kind);
        expect(tonics.map((t) => t.pitchClass), List.generate(12, (i) => i));
        for (final tonic in tonics) {
          final most = scaleOctaves(instrument, tonic);
          expect(most, greaterThanOrEqualTo(1), reason: instrument.name);
          for (var octaves = 1; octaves <= most; octaves++) {
            final run = scaleRun(instrument, tonic, kind, octaves: octaves);
            final why =
                '${instrument.name} ${tonic.name} ${kind.name} x$octaves';
            final steps = _semitones[kind]!;
            expect(run.map((n) => n.midi - run.first.midi), [
              for (var o = 0; o < octaves; o++)
                for (final s in steps) 12 * o + s,
              12 * octaves,
            ], reason: why);
            for (final note in run) {
              expect(note.name.pitchClass, note.midi % 12, reason: why);
              expect(
                note.midi,
                inInclusiveRange(instrument.low, instrument.high),
                reason: why,
              );
              if (instrument.strings.isEmpty) {
                expect(note.string, isNull, reason: why);
                expect(note.fret, isNull, reason: why);
              } else {
                expect(
                  instrument.strings[note.string!] + note.fret!,
                  note.midi,
                  reason: why,
                );
                expect(
                  note.fret,
                  inInclusiveRange(0, instrument.maxFret),
                  reason: why,
                );
              }
            }
          }
          expect(
            () => scaleRun(instrument, tonic, kind, octaves: most + 1),
            throwsRangeError,
          );
        }
      }
    }
  });

  test('first position on the violin and the guitar', () {
    final violin = scaleRun(
      ToolboxInstrument.violin,
      SpelledNote.parse('G'),
      ScaleKind.major,
    );
    expect(violin.map((n) => (n.string, n.fret)), [
      (0, 0),
      (0, 2),
      (0, 4),
      (0, 5),
      (1, 0),
      (1, 2),
      (1, 4),
      (1, 5),
    ]);
    final guitar = scaleRun(
      ToolboxInstrument.guitar,
      SpelledNote.parse('E'),
      ScaleKind.minorPentatonic,
      octaves: 2,
    );
    expect(guitar.map((n) => n.fret), [0, 3, 0, 2, 0, 2, 0, 2, 0, 3, 0]);
  });
}
