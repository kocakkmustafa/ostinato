/// One note or rest of a made line. [eighths]: how long it lasts in eighths,
/// also when it is played short.
final class MadeNote {
  const MadeNote({
    required this.left,
    required int this.midi,
    required this.name,
    required this.eighths,
    this.staccato = false,
    this.accent = false,
  });

  const MadeNote.rest(this.eighths)
    : left = false,
      midi = null,
      name = '',
      staccato = false,
      accent = false;

  final bool left;
  final int? midi;

  /// `B♭3`, as it is spelled in the line.
  final String name;
  final int eighths;
  final bool staccato;
  final bool accent;

  bool get isRest => midi == null;
}

/// How a made line stands on a staff: bars of notes one after another, never
/// two at once, for both hands together.
final class PianoNotation {
  const PianoNotation({
    required this.beatsPerBar,
    required this.fifths,
    required this.bars,
    this.chords = const [],
  });

  final int beatsPerBar;

  /// Key signature: 1 = one sharp, −1 = one flat.
  final int fifths;
  final List<List<MadeNote>> bars;

  /// One chord symbol for every bar of a lead sheet, `''` for the pickup;
  /// else empty.
  final List<String> chords;

  /// The bar before bar 1. It is not counted, so the bar after it is bar 1.
  bool get hasPickup => chords.isNotEmpty && chords.first.isEmpty;

  String chordOf(int bar) => chords.isEmpty ? '' : chords[bar];

  bool plays({required bool left}) =>
      bars.any((b) => b.any((n) => !n.isRest && n.left == left));

  /// What one hand's staff shows in [bar]: its notes, and the time of the
  /// other hand and of the rests as rests of standard lengths. [at] in eighths
  /// from the bar line. A bar without a note of this hand is one whole rest.
  List<({int at, MadeNote note})> staff(int bar, {required bool left}) {
    final out = <({int at, MadeNote note})>[];
    var at = 0, silent = 0;
    void rest() {
      while (silent > 0) {
        final from = at - silent;
        // A half rest stands only on beat 1 or 3; in 3/4 quarters do.
        final length = from.isOdd || silent == 1
            ? 1
            : beatsPerBar == 4 && silent >= 4 && from % 4 == 0
            ? 4
            : 2;
        out.add((at: from, note: MadeNote.rest(length)));
        silent -= length;
      }
    }

    for (final n in bars[bar]) {
      if (n.isRest || n.left != left) {
        silent += n.eighths;
      } else {
        rest();
        out.add((at: at, note: n));
      }
      at += n.eighths;
    }
    if (silent == at) {
      return [(at: 0, note: MadeNote.rest(beatsPerBar * 2))];
    }
    rest();
    return out;
  }
}
