// How the note text of a stored piece is read.
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/pieces/piece_line.dart';

void main() {
  test('notes, rests, dots and ties', () {
    expect(pieceBars('C4:q F#4:e Bb3:h. | qr  h.r'), [
      [
        (pitch: 'C4', beats: 1.0),
        (pitch: 'F#4', beats: .5),
        (pitch: 'Bb3', beats: 3.0),
      ],
      [(pitch: null, beats: 1.0), (pitch: null, beats: 3.0)],
    ]);
    expect(pieceBars('G4:q~q q.r A4:s E4:w'), [
      [
        (pitch: 'G4', beats: 2.0),
        (pitch: null, beats: 1.5),
        (pitch: 'A4', beats: .25),
        (pitch: 'E4', beats: 4.0),
      ],
    ]);
  });

  test('anything else is refused', () {
    for (final line in ['', 'C4', 'C4:x', 'x:q', 'H4:q', 'qq', 'C4:q | ']) {
      expect(() => pieceBars(line), throwsFormatException, reason: line);
    }
  });
}
