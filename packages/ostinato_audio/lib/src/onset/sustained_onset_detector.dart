import 'dart:math' as math;

import '../pitch/yin.dart';

/// Where blown notes (flute, recorder) begin. Their sound rises slowly and a
/// slur changes the pitch without any new attack, so a detector that listens
/// for sudden spectral change misses most of them. This one asks for a pitch
/// that holds, and says a note begins where such a pitch
///
/// - appears after quiet or after sound without a pitch,
/// - moves to another note, or
/// - comes back after a dip in level (the same note tongued again).
///
/// Only sound with a steady pitch counts, so a knock or a rustle gives no
/// beginning. Not for plucked strings, claps or voice.
final class SustainedOnsetDetector {
  const SustainedOnsetDetector({
    this.minHz = 200,
    this.maxHz = 2600,
    this.minPeriodicity = 0.8,
    this.holdFrames = 8,
    this.sameNoteSemitones = 0.6,
    this.dipDb = 8,
    this.returnDb = 5,
    this.quietBelowPeakDb = 35,
    this.startBelowNoteDb = 20,
  });

  /// The range searched for a pitch. A soprano recorder reaches 2350 Hz.
  final double minHz, maxHz;
  final double minPeriodicity;

  /// A pitch must hold this many 10 ms steps to be a note.
  final int holdFrames;

  /// Pitches this close belong to one note (vibrato stays inside).
  final double sameNoteSemitones;

  /// A level that falls [dipDb] under the note and comes back [returnDb] is a
  /// new beginning.
  final double dipDb, returnDb;

  /// Frames this far under the loudest frame are quiet.
  final double quietBelowPeakDb;

  /// A note is taken to start at its first sound no more than this under its
  /// own level.
  final double startBelowNoteDb;

  static const double _windowS = 0.023, _hopS = 0.010;

  /// How far back from the first steady frame a start is looked for.
  static const int _lookBackFrames = 15;

  /// Sample indices of the note beginnings in [samples], in time order.
  List<int> attacks(List<double> samples, int sampleRate) {
    final hop = (_hopS * sampleRate).round();
    // As for the other detectors: a fault of the caller.
    if (hop <= 0) throw ArgumentError.value(sampleRate, 'sampleRate');
    final window = (_windowS * sampleRate).round();
    if (samples.length < window) return const [];
    final count = (samples.length - window) ~/ hop + 1;

    final level = List<double>.filled(count, -160);
    for (var i = 0; i < count; i++) {
      var e = 0.0;
      for (var j = i * hop; j < i * hop + window; j++) {
        e += samples[j] * samples[j];
      }
      level[i] = 10 * math.log(math.max(e / window, 1e-16)) / math.ln10;
    }
    final quiet = level.reduce(math.max) - quietBelowPeakDb;

    // One pitch per frame, in semitones; null where nothing holds a pitch.
    final yin = YinPitchSource(minHz: minHz, maxHz: maxHz);
    final pitch = List<double?>.filled(count, null);
    for (var i = 0; i < count; i++) {
      // Also false for NaN, so broken audio gives no beginnings.
      if (!(level[i] > quiet)) continue;
      final r = yin.analyze(samples.sublist(i * hop, i * hop + window),
          sampleRate: sampleRate, tStartUs: 0);
      final f0 = r.f0Hz;
      if (f0 != null && r.periodicity >= minPeriodicity) {
        pitch[i] = 12 * math.log(f0 / 440) / math.ln2;
      }
    }

    final found = <int>[];
    var i = 0;
    var previousEnd = 0; // first frame after the note before
    while (i + holdFrames <= count) {
      if (!_holds(pitch, i)) {
        i++;
        continue;
      }
      var note = pitch[i]!;
      var peak = level[i];
      var dip = peak;
      var end = i + 1;
      var tongued = false;
      // Follow the note. One odd frame does not end it.
      while (end < count) {
        final p = pitch[end];
        final same = p != null && (p - note).abs() <= sameNoteSemitones;
        if (!same) {
          final next = end + 1 < count ? pitch[end + 1] : null;
          if (next == null || (next - note).abs() > sameNoteSemitones) break;
        } else {
          note += (p - note) * 0.2;
        }
        if (dip <= peak - dipDb && level[end] >= dip + returnDb) {
          tongued = true;
          break;
        }
        if (level[end] > peak) {
          peak = level[end];
          dip = peak;
        } else {
          dip = math.min(dip, level[end]);
        }
        end++;
      }

      // Walk back over the rise of the sound to where it starts.
      var start = i;
      final floor = peak - startBelowNoteDb;
      while (start > previousEnd &&
          start > i - _lookBackFrames &&
          level[start - 1] > floor &&
          level[start - 1] <= level[start] + 1) {
        start--;
      }
      // The middle of the first window, as the level there is what rose.
      found.add(start == 0 ? 0 : start * hop + window ~/ 2);
      previousEnd = end;
      // After a tongue the dip itself belongs to neither note.
      i = tongued ? math.max(end, i + 1) : end;
    }
    return found;
  }

  /// A pitch stands from frame [i] on for [holdFrames] frames.
  bool _holds(List<double?> pitch, int i) {
    final first = pitch[i];
    if (first == null) return false;
    var off = 0;
    for (var j = i + 1; j < i + holdFrames; j++) {
      final p = pitch[j];
      if (p == null || (p - first).abs() > sameNoteSemitones) {
        if (++off > 1) return false;
      }
    }
    return true;
  }
}
