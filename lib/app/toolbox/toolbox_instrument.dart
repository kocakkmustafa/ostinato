/// OS-43 — the instruments of the chord and scale library (pure data).
/// Pitches are sounding MIDI numbers (C4 = 60).
library;

enum ToolboxInstrument {
  /// Standard tuning, string 6 to string 1.
  guitar(low: 40, high: 76, strings: [40, 45, 50, 55, 59, 64], maxFret: 12),

  /// High-G tuning. Scales use the C, E and A strings only: the G string is
  /// higher than the C string, so a run over it would not rise in order.
  ukulele(low: 60, high: 83, strings: [60, 64, 69], maxFret: 14),

  /// Four strings, E A D G.
  bass(low: 28, high: 55, strings: [28, 33, 38, 43], maxFret: 12),

  /// First position: up to 7 semitones above an open string.
  violin(low: 55, high: 83, strings: [55, 62, 69, 76], maxFret: 7),
  flute(low: 60, high: 96),

  /// Soprano recorder; it sounds an octave above the written note.
  recorder(low: 72, high: 98),

  /// The 61 keys a small keyboard has.
  piano(low: 36, high: 96);

  const ToolboxInstrument({
    required this.low,
    required this.high,
    this.strings = const [],
    this.maxFret = 0,
  });

  /// Lowest and highest sounding note a library entry may use.
  final int low, high;

  /// Open strings a scale is played on, lowest first; empty for winds and
  /// keyboard.
  final List<int> strings;

  /// Highest fret (on the violin: semitones above the open string).
  final int maxFret;
}
