import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/drill/drill_theory.dart';
import 'package:ostinato/app/toolbox/chord_library.dart';
import 'package:ostinato/app/toolbox/toolbox_instrument.dart';

/// Semitones above the root, written here again so that the shapes are not
/// checked against the code that made them.
const _intervals = {
  ChordQuality.major: {0, 4, 7},
  ChordQuality.minor: {0, 3, 7},
  ChordQuality.dominant7: {0, 4, 7, 10},
  ChordQuality.major7: {0, 4, 7, 11},
  ChordQuality.minor7: {0, 3, 7, 10},
};

void main() {
  for (final instrument in [
    ToolboxInstrument.guitar,
    ToolboxInstrument.ukulele,
  ]) {
    test(
      'every ${instrument.name} shape sounds its chord and is reachable',
      () {
        for (final quality in ChordQuality.values) {
          final roots = chordRoots(quality);
          expect(roots.map((r) => r.pitchClass), List.generate(12, (i) => i));
          for (final root in roots) {
            final shape = chordShape(instrument, root, quality);
            final why = '${instrument.name} ${shape.symbol} ${shape.frets}';
            expect(
              shape.frets,
              hasLength(instrument == ToolboxInstrument.guitar ? 6 : 4),
              reason: why,
            );
            final heard = {
              for (final m in shape.midis) (m - root.pitchClass) % 12,
            };
            final wanted = _intervals[quality]!;
            // Only the open C7 of the guitar leaves a note out: its fifth.
            expect(
              heard,
              shape.symbol == 'C7' && instrument == ToolboxInstrument.guitar
                  ? wanted.difference({7})
                  : wanted,
              reason: why,
            );
            final fretted = [
              for (final f in shape.frets)
                if (f != null && f > 0) f,
            ];
            for (final f in shape.frets) {
              expect(f ?? 0, inInclusiveRange(0, 9), reason: why);
            }
            if (fretted.isNotEmpty) {
              fretted.sort();
              expect(fretted.last - fretted.first, lessThan(4), reason: why);
            }
            if (instrument == ToolboxInstrument.guitar) {
              final lowest = shape.midis.reduce((a, b) => a < b ? a : b);
              expect(lowest % 12, root.pitchClass, reason: why);
              expect(shape.midis.length, greaterThanOrEqualTo(4), reason: why);
              for (final m in shape.midis) {
                expect(
                  m,
                  inInclusiveRange(instrument.low, instrument.high),
                  reason: why,
                );
              }
            }
          }
        }
      },
    );
  }

  test('well-known shapes are the ones players learn', () {
    List<int?> frets(ToolboxInstrument i, String root, ChordQuality q) =>
        chordShape(i, SpelledNote.parse(root), q).frets;
    const g = ToolboxInstrument.guitar;
    const u = ToolboxInstrument.ukulele;
    expect(frets(g, 'C', ChordQuality.major), [null, 3, 2, 0, 1, 0]);
    expect(frets(g, 'E', ChordQuality.major), [0, 2, 2, 1, 0, 0]);
    expect(frets(g, 'A', ChordQuality.minor), [null, 0, 2, 2, 1, 0]);
    expect(frets(g, 'F', ChordQuality.major), [1, 3, 3, 2, 1, 1]);
    expect(frets(g, 'B', ChordQuality.minor), [null, 2, 4, 4, 3, 2]);
    expect(frets(u, 'C', ChordQuality.major), [0, 0, 0, 3]);
    expect(frets(u, 'F', ChordQuality.major), [2, 0, 1, 0]);
    expect(frets(u, 'G', ChordQuality.major), [0, 2, 3, 2]);
    expect(frets(u, 'A', ChordQuality.minor), [2, 0, 0, 0]);
    expect(frets(u, 'Bb', ChordQuality.major), [3, 2, 1, 1]);
  });

  test('keyboard chords rise from the root, inversions move it up', () {
    for (final quality in ChordQuality.values) {
      for (final root in chordRoots(quality)) {
        final size = _intervals[quality]!.length;
        for (var inversion = 0; inversion < size; inversion++) {
          final notes = keyboardChord(root, quality, inversion: inversion);
          expect([...notes]..sort(), notes);
          expect({
            for (final n in notes) (n - root.pitchClass) % 12,
          }, _intervals[quality]);
          expect(notes, hasLength(size));
          expect(notes.first, greaterThanOrEqualTo(48));
          expect(notes.last, lessThan(ToolboxInstrument.piano.high));
        }
      }
    }
    final c = SpelledNote.parse('C');
    expect(keyboardChord(c, ChordQuality.major), [48, 52, 55]);
    expect(keyboardChord(c, ChordQuality.major, inversion: 1), [52, 55, 60]);
    expect(
      () => keyboardChord(c, ChordQuality.major, inversion: 3),
      throwsRangeError,
    );
  });

  test('instruments without shapes are refused', () {
    expect(
      () => chordShape(
        ToolboxInstrument.flute,
        SpelledNote.parse('C'),
        ChordQuality.major,
      ),
      throwsArgumentError,
    );
  });
}
