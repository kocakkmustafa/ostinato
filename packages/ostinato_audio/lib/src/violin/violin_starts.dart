import 'dart:math' as math;

import 'violin_pitch_track.dart';

/// What began at an event.
enum ViolinStartKind {
  /// Sound out of silence.
  fromSilence,

  /// A new bow stroke without silence: the level dips between the strokes.
  bowChange,

  /// A new note under the same bow (a finger went down or lifted).
  noteChange,

  /// The pitch travelled to the new note.
  slide,
}

final class ViolinStart {
  const ViolinStart({required this.tUs, required this.kind, this.midi});

  /// When it began. For a slide, when the pitch left the old note.
  final int tUs;
  final ViolinStartKind kind;

  /// Nearest MIDI number of the note that follows, if it held long enough.
  final int? midi;

  @override
  String toString() => '${kind.name}@${(tUs / 1000).round()}ms midi=$midi';
}

/// Finds where strokes, notes and slides begin.
///
/// Two independent traces are read: a fine level envelope (a bow turning round
/// always loses level for a moment) and the pitch track (a new note changes the
/// pitch). One alone cannot tell a re-bowed note from a slurred one.
final class ViolinStartDetector {
  const ViolinStartDetector({
    this.tracker = const ViolinPitchTracker(),
    this.belowLoudDb = 30,
    this.aboveRoomDb = 8,
    this.minSilenceUs = 40000,
    this.dipDb = 6,
    this.dipReachUs = 100000,
    this.roughPeriodicity = 0.5,
    this.deepDipDb = 18,
    this.minPeriodicity = 0.8,
    this.smoothUs = 168000,
    this.minNoteUs = 90000,
    this.minSlideUs = 60000,
    this.minGapUs = 90000,
    this.restSemitones = 0.15,
  });

  final ViolinPitchTracker tracker;

  /// The string is not sounding this far below the loud parts of the
  /// recording (its 95th percentile), or less than [aboveRoomDb] over the room.
  /// Relative, because soft playing on one phone is loud playing on another.
  final double belowLoudDb;
  final double aboveRoomDb;
  final int minSilenceUs;

  /// A bow change is a fall of at least this much below the level on both
  /// sides, found within [dipReachUs].
  final double dipDb;
  final int dipReachUs;

  /// A held note also swells and fades by more than [dipDb] (vibrato, the body
  /// of the instrument), but its sound stays periodic. A dip counts as a bow
  /// turning only when the period is lost around it (below [roughPeriodicity])
  /// or when it is at least [deepDipDb] deep.
  final double roughPeriodicity;
  final double deepDipDb;
  final double minPeriodicity;

  /// Running median over the pitch, about one vibrato cycle long.
  final int smoothUs;

  /// A new pitch has to hold this long to be a note.
  final int minNoteUs;

  /// Time spent between two notes that makes the change a slide.
  final int minSlideUs;

  /// Two events nearer than this are one.
  final int minGapUs;

  /// A finger rests on a note when the smoothed pitch stays within this for
  /// [minNoteUs]. A slide passes through the notes between without resting, so
  /// they are not reported; one slower than about 1.7 semitones a second looks
  /// like resting and is not told apart.
  final double restSemitones;

  static const int _envelopeHopUs = 5000;

  /// [roomFloorDb] is the level of the room without playing, in dBFS.
  List<ViolinStart> detect(List<double> samples,
      {required int sampleRate, int tStartUs = 0, double roomFloorDb = -70}) {
    final frames =
        tracker.track(samples, sampleRate: sampleRate, tStartUs: tStartUs);
    final envelope = _envelope(samples, sampleRate);
    if (envelope.isEmpty) return const [];
    final sorted = [...envelope]..sort();
    final silenceDb = math.max(roomFloorDb + aboveRoomDb,
        sorted[(sorted.length - 1) * 95 ~/ 100] - belowLoudDb);
    int time(int i) => tStartUs + i * _envelopeHopUs + _envelopeHopUs;

    final starts = <ViolinStart>[];
    // From silence.
    var silent = minSilenceUs;
    for (var i = 0; i < envelope.length; i++) {
      if (envelope[i] < silenceDb) {
        silent += _envelopeHopUs;
      } else {
        if (silent >= minSilenceUs) {
          starts.add(
              ViolinStart(tUs: time(i), kind: ViolinStartKind.fromSilence));
        }
        silent = 0;
      }
    }
    // Bow changes: dips that stay above silence or are shorter than a rest.
    for (final (at: i, :depth) in _dips(envelope, silenceDb)) {
      final t = time(i);
      if (depth < deepDipDb &&
          !frames.any((f) =>
              f.tUs > t - dipReachUs &&
              f.tUs < t + 20000 &&
              f.periodicity < roughPeriodicity)) {
        continue;
      }
      // The new stroke begins where the level rises again.
      starts.add(ViolinStart(tUs: time(i), kind: ViolinStartKind.bowChange));
    }
    starts.sort((a, b) => a.tUs.compareTo(b.tUs));
    final strokes = <ViolinStart>[];
    for (final s in starts) {
      if (strokes.isEmpty || s.tUs - strokes.last.tUs >= minGapUs) {
        strokes.add(s);
      }
    }

    // Pitch changes.
    final notes = _notes(frames, silenceDb);
    final events = <ViolinStart>[];
    for (final stroke in strokes) {
      // Only a note of this stroke: it has to sound between the stroke and the
      // next one, or the next silence. A stroke too short for a note has none.
      var until = tStartUs + envelope.length * _envelopeHopUs;
      for (var i = (stroke.tUs - tStartUs) ~/ _envelopeHopUs;
          i < envelope.length;
          i++) {
        if (envelope[i] < silenceDb) {
          until = time(i);
          break;
        }
      }
      for (final s in strokes) {
        if (s.tUs > stroke.tUs) {
          until = math.min(until, s.tUs);
          break;
        }
      }
      int? midi;
      for (final n in notes) {
        if (math.min(n.endUs, until) - math.max(n.startUs, stroke.tUs) >=
            minNoteUs ~/ 2) {
          midi = n.midi;
          break;
        }
      }
      events.add(ViolinStart(tUs: stroke.tUs, kind: stroke.kind, midi: midi));
    }
    for (var k = 1; k < notes.length; k++) {
      final from = notes[k - 1];
      final to = notes[k];
      if (to.midi == from.midi) continue;
      // A stroke at the change already tells of it.
      if (strokes.any((s) =>
          s.tUs >= from.restEndUs - minGapUs &&
          s.tUs <= to.restStartUs + minGapUs)) {
        continue;
      }
      final between = _timeBetween(frames, from, to);
      events.add(ViolinStart(
        tUs: between.fromUs,
        kind: between.lengthUs >= minSlideUs
            ? ViolinStartKind.slide
            : ViolinStartKind.noteChange,
        midi: to.midi,
      ));
    }
    events.sort((a, b) => a.tUs.compareTo(b.tUs));
    return events;
  }

  /// RMS level in dBFS of 10 ms pieces, one every 5 ms.
  List<double> _envelope(List<double> x, int sampleRate) {
    final hop = math.max(1, (sampleRate * _envelopeHopUs / 1000000).round());
    final out = <double>[];
    for (var start = 0; start + 2 * hop <= x.length; start += hop) {
      var sum = 0.0;
      for (var i = start; i < start + 2 * hop; i++) {
        sum += x[i] * x[i];
      }
      out.add(10 * math.log(sum / (2 * hop) + 1e-16) / math.ln10);
    }
    return out;
  }

  /// Envelope positions where the level has come back after a dip, and how far
  /// it had fallen below the lower of the two sides.
  List<({int at, double depth})> _dips(List<double> env, double silenceDb) {
    final reach = dipReachUs ~/ _envelopeHopUs;
    final out = <({int at, double depth})>[];
    var i = 1;
    while (i < env.length - 1) {
      if (env[i] > env[i - 1] || env[i] > env[i + 1]) {
        i++;
        continue;
      }
      var left = env[i], right = env[i];
      for (var j = math.max(0, i - reach); j < i; j++) {
        left = math.max(left, env[j]);
      }
      for (var j = i + 1; j <= math.min(env.length - 1, i + reach); j++) {
        right = math.max(right, env[j]);
      }
      if (math.min(left, right) - env[i] < dipDb || left < silenceDb) {
        i++;
        continue;
      }
      var back = i;
      while (back + 1 < env.length && env[back] < env[i] + dipDb / 2) {
        back++;
      }
      if (env[back] >= silenceDb) {
        out.add((at: back, depth: math.min(left, right) - env[i]));
      }
      i = back + 1;
    }
    return out;
  }

  /// Stretches of one note, read from the smoothed pitch.
  List<_Note> _notes(List<ViolinFrame> frames, double silenceDb) {
    if (frames.length < 2) return const [];
    final stepUs = frames[1].tUs - frames[0].tUs;
    final half = smoothUs ~/ stepUs ~/ 2;
    double? pitch(ViolinFrame f) =>
        f.hz != null && f.periodicity >= minPeriodicity && f.rmsDb >= silenceDb
            ? violinMidi(f.hz!)
            : null;
    final raw = [for (final f in frames) pitch(f)];
    final smooth = List<double?>.generate(raw.length, (i) {
      if (raw[i] == null) return null;
      final near = [
        for (var j = math.max(0, i - half);
            j <= math.min(raw.length - 1, i + half);
            j++)
          if (raw[j] != null) raw[j]!
      ]..sort();
      return near[near.length ~/ 2];
    });

    final notes = <_Note>[];
    var first = -1;
    var centre = 0.0;
    var last = -1;
    void close() {
      if (first >= 0 && (last - first + 1) * stepUs >= minNoteUs) {
        final rest = _resting(smooth, first, last, minNoteUs ~/ stepUs);
        if (rest.isNotEmpty) {
          final values = [for (final i in rest) smooth[i]!]..sort();
          notes.add(_Note(
            frames[first].tUs,
            frames[last].tUs,
            frames[rest.first].tUs,
            frames[rest.last].tUs,
            values[values.length ~/ 2].round(),
          ));
        }
      }
      first = -1;
    }

    for (var i = 0; i < smooth.length; i++) {
      final v = smooth[i];
      if (v == null) continue;
      // 0.7 semitone: wider than a vibrato, narrower than a semitone step.
      if (first >= 0 && (v - centre).abs() > 0.7) close();
      if (first < 0) {
        first = i;
        centre = v;
      }
      last = i;
    }
    close();
    return notes;
  }

  /// The frames of [first]..[last] that lie in a run of [run] frames over which
  /// the pitch stays within [restSemitones].
  List<int> _resting(List<double?> pitch, int first, int last, int run) {
    final out = <int>[];
    var done = first;
    for (var a = first; a + run - 1 <= last; a++) {
      double? lo, hi;
      for (var i = a; i < a + run; i++) {
        final v = pitch[i];
        if (v == null) continue;
        lo = lo == null ? v : math.min(lo, v);
        hi = hi == null ? v : math.max(hi, v);
      }
      if (lo == null || hi! - lo > restSemitones) continue;
      for (var i = math.max(a, done); i < a + run; i++) {
        if (pitch[i] != null) out.add(i);
      }
      done = a + run;
    }
    return out;
  }

  /// When the raw pitch was between two notes, clear of both by a quarter of
  /// the way.
  ({int fromUs, int lengthUs}) _timeBetween(
      List<ViolinFrame> frames, _Note from, _Note to) {
    final span = (to.midi - from.midi).toDouble();
    final stepUs = frames[1].tUs - frames[0].tUs;
    int? start;
    var count = 0;
    for (final f in frames) {
      if (f.tUs < from.restEndUs - smoothUs ||
          f.tUs > to.restStartUs + smoothUs) {
        continue;
      }
      final hz = f.hz;
      if (hz == null || f.periodicity < minPeriodicity) continue;
      final share = (violinMidi(hz) - from.midi) / span;
      if (share > 0.25 && share < 0.75) {
        start ??= f.tUs;
        count++;
      }
    }
    return (fromUs: start ?? to.restStartUs, lengthUs: count * stepUs);
  }
}

final class _Note {
  const _Note(
      this.startUs, this.endUs, this.restStartUs, this.restEndUs, this.midi);

  /// The whole stretch, and the part of it where the finger rested.
  final int startUs, endUs, restStartUs, restEndUs, midi;
}
