/// OS-43 — scales: spelled notes, sounding notes inside an instrument's
/// range, and where to finger them on a stringed instrument.
library;

import '../drill/drill_theory.dart';
import 'toolbox_instrument.dart';

enum ScaleKind {
  major([(0, 0), (1, 2), (2, 4), (3, 5), (4, 7), (5, 9), (6, 11)]),
  naturalMinor([(0, 0), (1, 2), (2, 3), (3, 5), (4, 7), (5, 8), (6, 10)]),
  harmonicMinor([(0, 0), (1, 2), (2, 3), (3, 5), (4, 7), (5, 8), (6, 11)]),

  /// The rising form.
  melodicMinor([(0, 0), (1, 2), (2, 3), (3, 5), (4, 7), (5, 9), (6, 11)]),
  majorPentatonic([(0, 0), (1, 2), (2, 4), (4, 7), (5, 9)]),
  minorPentatonic([(0, 0), (2, 3), (3, 5), (4, 7), (6, 10)]),
  blues([(0, 0), (2, 3), (3, 5), (4, 6), (4, 7), (6, 10)]);

  const ScaleKind(this.degrees);

  /// (letters above the tonic, semitones above the tonic), rising.
  final List<(int, int)> degrees;

  bool get isMinor => switch (this) {
    major || majorPentatonic => false,
    _ => true,
  };
}

const _majorTonics = [
  'C', 'Db', 'D', 'Eb', 'E', 'F', 'F#', 'G', 'Ab', 'A', 'Bb', 'B', //
];
const _minorTonics = [
  'C', 'C#', 'D', 'Eb', 'E', 'F', 'F#', 'G', 'G#', 'A', 'Bb', 'B', //
];

/// Twelve tonics as they are usually written for [kind].
List<SpelledNote> scaleTonics(ScaleKind kind) => [
  for (final name in kind.isMinor ? _minorTonics : _majorTonics)
    SpelledNote.parse(name),
];

List<SpelledNote> scaleNotes(SpelledNote tonic, ScaleKind kind) => [
  for (final (letters, semitones) in kind.degrees) tonic.up(letters, semitones),
];

final class ScaleNote {
  const ScaleNote({
    required this.midi,
    required this.name,
    this.string,
    this.fret,
  });

  final int midi;
  final SpelledNote name;

  /// Index into `ToolboxInstrument.strings` and the fret; null where the
  /// instrument has no strings.
  final int? string, fret;
}

/// How many octaves (1 or more) of any scale on [tonic] fit [instrument],
/// counted from the lowest place the tonic has on it.
int scaleOctaves(ToolboxInstrument instrument, SpelledNote tonic) =>
    (instrument.high - _lowestTonic(instrument, tonic)) ~/ 12;

int _lowestTonic(ToolboxInstrument instrument, SpelledNote tonic) =>
    instrument.low + (tonic.pitchClass - instrument.low) % 12;

/// The scale rising from its lowest tonic on [instrument] to the tonic
/// [octaves] above. On strings each note takes the highest open string that
/// reaches it, which gives the lowest fret (first position until the run
/// goes on along the top string).
List<ScaleNote> scaleRun(
  ToolboxInstrument instrument,
  SpelledNote tonic,
  ScaleKind kind, {
  int octaves = 1,
}) {
  RangeError.checkValueInInterval(
    octaves,
    1,
    scaleOctaves(instrument, tonic),
    'octaves',
  );
  final bottom = _lowestTonic(instrument, tonic);
  final names = scaleNotes(tonic, kind);
  ScaleNote at(int midi, SpelledNote name) {
    final strings = instrument.strings;
    if (strings.isEmpty) return ScaleNote(midi: midi, name: name);
    final string = strings.lastIndexWhere((open) => open <= midi);
    return ScaleNote(
      midi: midi,
      name: name,
      string: string,
      fret: midi - strings[string],
    );
  }

  return [
    for (var octave = 0; octave < octaves; octave++)
      for (var i = 0; i < names.length; i++)
        at(bottom + 12 * octave + kind.degrees[i].$2, names[i]),
    at(bottom + 12 * octaves, tonic),
  ];
}
