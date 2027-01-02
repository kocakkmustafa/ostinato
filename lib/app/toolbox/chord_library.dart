/// OS-43 — chord shapes for guitar and ukulele and chord notes for the
/// keyboard. No finger numbers: a shape says which fret sounds on which
/// string.
library;

import '../drill/drill_theory.dart';
import 'toolbox_instrument.dart';

enum ChordQuality {
  major('major'),
  minor('minor'),
  dominant7('dominant7'),
  major7('major7'),
  minor7('minor7');

  const ChordQuality(this.theoryName);

  /// The name `chordTones` and `chordSymbol` of the drill theory use.
  final String theoryName;
}

/// The usual spelling of each of the twelve roots, by pitch class.
const _majorRoots = [
  'C', 'Db', 'D', 'Eb', 'E', 'F', 'F#', 'G', 'Ab', 'A', 'Bb', 'B', //
];
const _minorRoots = [
  'C', 'C#', 'D', 'Eb', 'E', 'F', 'F#', 'G', 'G#', 'A', 'Bb', 'B', //
];

/// Twelve roots as they are usually written for [quality].
List<SpelledNote> chordRoots(ChordQuality quality) => [
  for (final name
      in quality == ChordQuality.minor || quality == ChordQuality.minor7
          ? _minorRoots
          : _majorRoots)
    SpelledNote.parse(name),
];

/// A chord on a fretted instrument.
final class ChordShape {
  const ChordShape({
    required this.root,
    required this.quality,
    required this.frets,
    required this.openStrings,
  });

  final SpelledNote root;
  final ChordQuality quality;

  /// One entry per string in [openStrings] order; null = not played.
  final List<int?> frets;
  final List<int> openStrings;

  String get symbol => chordSymbol(root, quality.theoryName);

  /// Sounding notes in string order.
  List<int> get midis => [
    for (var i = 0; i < frets.length; i++)
      if (frets[i] != null) openStrings[i] + frets[i]!,
  ];
}

const _guitarOpen = [40, 45, 50, 55, 59, 64];
const _ukuleleOpen = [67, 60, 64, 69];

typedef _Frets = List<int?>;

/// Chords played with open strings, where a beginner learns them.
const Map<String, _Frets> _guitarOpenShapes = {
  'C': [null, 3, 2, 0, 1, 0],
  'G': [3, 2, 0, 0, 0, 3],
  'D': [null, null, 0, 2, 3, 2],
  'Dm': [null, null, 0, 2, 3, 1],
  'C7': [null, 3, 2, 3, 1, 0],
  'G7': [3, 2, 0, 0, 0, 1],
  'D7': [null, null, 0, 2, 1, 2],
  'B7': [null, 2, 1, 2, 0, 2],
  'Cmaj7': [null, 3, 2, 0, 0, 0],
  'Gmaj7': [3, 2, 0, 0, 0, 2],
  'Dmaj7': [null, null, 0, 2, 2, 2],
  'Fmaj7': [null, null, 3, 2, 1, 0],
  'Dm7': [null, null, 0, 2, 1, 1],
};

/// Barre shapes with the root on string 6 (E) or string 5 (A), at fret 0.
const Map<ChordQuality, _Frets> _eShapes = {
  ChordQuality.major: [0, 2, 2, 1, 0, 0],
  ChordQuality.minor: [0, 2, 2, 0, 0, 0],
  ChordQuality.dominant7: [0, 2, 0, 1, 0, 0],
  ChordQuality.major7: [0, 2, 1, 1, 0, 0],
  ChordQuality.minor7: [0, 2, 0, 0, 0, 0],
};
const Map<ChordQuality, _Frets> _aShapes = {
  ChordQuality.major: [null, 0, 2, 2, 2, 0],
  ChordQuality.minor: [null, 0, 2, 2, 1, 0],
  ChordQuality.dominant7: [null, 0, 2, 0, 2, 0],
  ChordQuality.major7: [null, 0, 2, 1, 2, 0],
  ChordQuality.minor7: [null, 0, 2, 0, 1, 0],
};

/// Ukulele shapes at their lowest place, each with the pitch class of its
/// root there; all of them can be moved up fret by fret.
const Map<ChordQuality, List<(int, _Frets)>> _ukuleleShapes = {
  ChordQuality.major: [
    (9, [2, 1, 0, 0]),
    (0, [0, 0, 0, 3]),
    (5, [2, 0, 1, 0]),
    (7, [0, 2, 3, 2]),
    (2, [2, 2, 2, 0]),
  ],
  ChordQuality.minor: [
    (9, [2, 0, 0, 0]),
    (0, [0, 3, 3, 3]),
    (5, [1, 0, 1, 3]),
    (7, [0, 2, 3, 1]),
    (2, [2, 2, 1, 0]),
  ],
  ChordQuality.dominant7: [
    (9, [0, 1, 0, 0]),
    (0, [0, 0, 0, 1]),
    (7, [0, 2, 1, 2]),
    (2, [2, 2, 2, 3]),
  ],
  ChordQuality.major7: [
    (9, [1, 1, 0, 0]),
    (0, [0, 0, 0, 2]),
    (7, [0, 2, 2, 2]),
    (2, [2, 2, 2, 4]),
  ],
  ChordQuality.minor7: [
    (9, [0, 0, 0, 0]),
    (0, [3, 3, 3, 3]),
    (7, [0, 2, 1, 1]),
    (2, [2, 2, 1, 3]),
  ],
};

_Frets _moved(_Frets shape, int up) => [
  for (final f in shape) f == null ? null : f + up,
];

int _highest(_Frets shape) =>
    shape.whereType<int>().reduce((a, b) => a > b ? a : b);

_Frets _lowestOf(Iterable<_Frets> shapes) =>
    shapes.reduce((a, b) => _highest(b) < _highest(a) ? b : a);

/// The shape of [root] [quality] on guitar or ukulele: the open chord where
/// one is listed, else the movable shape that stays lowest on the neck.
ChordShape chordShape(
  ToolboxInstrument instrument,
  SpelledNote root,
  ChordQuality quality,
) {
  final symbol = chordSymbol(root, quality.theoryName);
  final pc = root.pitchClass;
  final (frets, open) = switch (instrument) {
    ToolboxInstrument.guitar => (
      _guitarOpenShapes[symbol] ??
          _lowestOf([
            _moved(_eShapes[quality]!, (pc - 4) % 12),
            _moved(_aShapes[quality]!, (pc - 9) % 12),
          ]),
      _guitarOpen,
    ),
    ToolboxInstrument.ukulele => (
      _lowestOf([
        for (final (base, shape) in _ukuleleShapes[quality]!)
          _moved(shape, (pc - base) % 12),
      ]),
      _ukuleleOpen,
    ),
    _ => throw ArgumentError.value(instrument, 'instrument', 'has no shapes'),
  };
  return ChordShape(
    root: root,
    quality: quality,
    frets: List.unmodifiable(frets),
    openStrings: open,
  );
}

/// The chord on the keyboard, low to high, with the root in the octave from
/// C3. [inversion] 1 puts the root on top, 2 the next note too, and so on.
List<int> keyboardChord(
  SpelledNote root,
  ChordQuality quality, {
  int inversion = 0,
}) {
  final tones = chordTones(root, quality.theoryName);
  RangeError.checkValueInInterval(inversion, 0, tones.length - 1, 'inversion');
  final bottom = 48 + root.pitchClass;
  final notes = [
    for (final tone in tones) bottom + (tone.pitchClass - root.pitchClass) % 12,
  ];
  return [
    ...notes.skip(inversion),
    for (final n in notes.take(inversion)) n + 12,
  ];
}
