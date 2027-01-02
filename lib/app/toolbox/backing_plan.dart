/// OS-43 — what a play-along backing sounds like, as data for
/// `renderDrillSound`: a bass note on beats 1 and 3, the chord on beats 2
/// and 4. Synthesized; nothing is recorded or shipped as audio.
library;

import '../drill/drill_sound.dart';
import '../drill/drill_theory.dart';
import 'chord_library.dart';

const int backingMinBpm = 40, backingMaxBpm = 200;

/// The clip is rendered in one piece, so it is one round that the player
/// repeats.
const int backingMaxBars = 32;

const _beatsPerBar = 4;

/// [chords] holds one symbol per bar (`C`, `Am`, `G7`, `Fmaj7`, `Dm7`).
/// [countIn] adds one bar of clicks first; leave it out for a repeat.
DrillSound backingSound(
  List<String> chords, {
  required int bpm,
  bool countIn = true,
}) {
  RangeError.checkValueInInterval(chords.length, 1, backingMaxBars, 'chords');
  RangeError.checkValueInInterval(bpm, backingMinBpm, backingMaxBpm, 'bpm');
  final beat = 60 / bpm;
  final notes = <DrillNote>[
    if (countIn)
      for (var i = 0; i < _beatsPerBar; i++)
        DrillNote(
          at: i * beat,
          midi: 0,
          seconds: .05,
          gain: i == 0 ? 1 : .5,
          timbre: DrillTimbre.click,
        ),
  ];
  var at = countIn ? _beatsPerBar * beat : 0.0;
  for (final symbol in chords) {
    final parsed = parseChord(symbol);
    final quality = ChordQuality.values.firstWhere(
      (q) => q.theoryName == parsed.quality,
    );
    // The octave from C2 for the bass; the chord sits above middle G.
    final bass = 36.0 + parsed.root.pitchClass;
    final chord = [
      for (final midi in keyboardChord(parsed.root, quality))
        (55 + (midi - 55) % 12).toDouble(),
    ];
    for (var i = 0; i < _beatsPerBar; i++) {
      if (i.isEven) {
        notes.add(DrillNote(at: at, midi: bass, seconds: beat * .9, gain: .8));
      } else {
        for (final midi in chord) {
          notes.add(
            DrillNote(at: at, midi: midi, seconds: beat * .6, gain: .4),
          );
        }
      }
      at += beat;
    }
  }
  return DrillSound(List.unmodifiable(notes));
}
