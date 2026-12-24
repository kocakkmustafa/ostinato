import 'dart:math' as math;

import '../practice/loop/practice_score.dart';
import 'voice_key.dart';
import 'voice_tone.dart';

/// The second sound of a lesson (O2-158): a drone, chords or another voice,
/// all made by this code. It only sounds while the microphone is off, so
/// nothing is measured then. The second voices are the ones written in each
/// lesson's notes for the author.
final class VoiceBacking {
  const VoiceBacking._({
    this.second,
    this.chords,
    this.drone = false,
    this.lastApart = 0,
  });

  /// A new second voice, with chords chosen from both voices (part 4 of the
  /// level 4 test).
  const VoiceBacking.harmony(String this.second)
    : chords = const [],
      drone = false,
      lastApart = 0;

  /// A drone on do, and nothing else.
  final bool drone;

  /// The other voice, in the same bars as the lesson's line.
  final String? second;

  /// The root of the chord in each bar, as a degree; the last one goes on.
  /// Empty: chosen from the notes of both voices.
  final List<int>? chords;

  /// So many notes at the end of [second] sound an octave away.
  final int lastApart;

  static VoiceBacking? of(String lessonId) => _of[lessonId];

  PracticeScore? get secondScore =>
      second == null ? null : PracticeScore.parse(second!);

  /// The person hears this before the own first note: one bar, or for a drone
  /// a few seconds to tune in.
  double lead(PracticeScore score, int bpm) =>
      drone ? 4 : score.beatsPerBar * 60 / bpm;

  /// The second voice in the person's key: beats and MIDI notes.
  List<({double from, double to, int midi})> secondNotes(int doMidi) {
    final events = secondScore?.events ?? const <PracticeEvent>[];
    return [
      for (final (i, e) in events.indexed)
        (
          from: e.startBeat,
          to: e.endBeat,
          midi:
              doMidi +
              degreeSemitones(e) +
              (i < events.length - lastApart ? 0 : _apart(doMidi)),
        ),
    ];
  }

  /// Up, unless that would be too high to blend.
  static int _apart(int doMidi) => doMidi + 5 + 12 > 76 ? -12 : 12;

  /// The whole sound. [own]: the person's part too, a little softer, to hear
  /// how the two fit. Times start with the [lead].
  List<VoicePart> parts(
    PracticeScore score, {
    required int doMidi,
    required List<int> notes,
    required int bpm,
    bool own = false,
  }) {
    final beat = 60 / bpm, start = lead(score, bpm);
    final end = start + _beats(score) * beat;
    VoicePart tone(double from, double to, num midi, double gain, bool voice) =>
        (
          at: from,
          midi: midi.clamp(24, 96).toDouble(),
          seconds: to - from,
          gain: gain,
          timbre: voice ? VoiceTimbre.voice : VoiceTimbre.plain,
        );
    final roots = chordRoots(score);
    final bar = score.beatsPerBar * beat;
    // Under the own part, but not so low that a phone cannot play it.
    final low = doMidi - 12 < 45 ? doMidi : doMidi - 12;
    return [
      if (drone) tone(0, end, low, .5, false),
      // The other voice alone has no chord to start from: the own first note
      // sounds in the bar before it.
      if (!drone && roots.isEmpty) tone(0, start * .75, notes.first, .6, true),
      for (final (i, root) in roots.indexed)
        for (final step in _triads[root]!)
          // Close together around C3 to B3, whatever the key.
          tone(
            // The first chord also fills the lead.
            i == 0 ? 0 : start + i * bar,
            start + (i + 1) * bar - .04,
            48 + (doMidi + step) % 12,
            .22,
            false,
          ),
      for (final n in secondNotes(doMidi))
        tone(
          start + n.from * beat,
          start + n.to * beat - (n.to - n.from) * beat * .05,
          n.midi,
          .8,
          true,
        ),
      if (own)
        for (final (i, e) in score.events.indexed)
          tone(
            start + e.startBeat * beat,
            start + e.endBeat * beat - e.durationBeats * beat * .05,
            notes[i],
            .6,
            true,
          ),
    ];
  }

  double _beats(PracticeScore score) =>
      math.max(score.totalBeats, secondScore?.totalBeats ?? 0);

  /// One chord per bar; empty without chords.
  List<int> chordRoots(PracticeScore score) {
    final given = chords;
    if (given == null) return const [];
    final bars = (_beats(score) / score.beatsPerBar).ceil();
    if (given.isNotEmpty) {
      return [
        for (var b = 0; b < bars; b++) given[math.min(b, given.length - 1)],
      ];
    }
    final all = [...score.events, ...?secondScore?.events];
    return [
      // Home at the start and at the end, so that the key is clear.
      for (var b = 0; b < bars; b++)
        b == 0 || b == bars - 1 ? 1 : _root(all, b * score.beatsPerBar, score),
    ];
  }

  /// The chord that holds the most of what both voices sing in this bar; the
  /// note on the first beat counts twice. I before V before IV before the
  /// minor chords when it is a draw.
  static int _root(List<PracticeEvent> all, int from, PracticeScore score) {
    var best = 1;
    var most = -1.0;
    for (final MapEntry(key: root, value: tones) in _triads.entries) {
      final pitches = {for (final t in tones) t % 12};
      var held = 0.0;
      for (final e in all) {
        final length =
            math.min(e.endBeat, from + score.beatsPerBar) -
            math.max(e.startBeat, from);
        if (length <= 0 || !pitches.contains(degreeSemitones(e) % 12)) continue;
        held += e.startBeat <= from ? length * 2 : length;
      }
      if (held > most + 1e-6) {
        most = held;
        best = root;
      }
    }
    return best;
  }

  /// Half steps above do; the order is the order of preference.
  static const Map<int, List<int>> _triads = {
    1: [0, 4, 7],
    5: [7, 11, 14],
    4: [5, 9, 12],
    6: [9, 12, 16],
    2: [2, 5, 9],
  };

  static const _drone = VoiceBacking._(drone: true);

  static const Map<String, VoiceBacking> _of = {
    'voc-s2-m05-01': _drone,
    'voc-s2-m06-04': _drone,
    'voc-s3-m12-02': _drone,
    'voc-s4-m18-01': _drone,
    'voc-s4-m18-02': VoiceBacking._(
      second: "3-4-5-3 | wr | 5-6-5-4 | wr | 1'-7-6-7 | wr | 5,-6,-7,-6,",
    ),
    'voc-s4-m18-03': VoiceBacking._(
      second: '1:h hr | 3:h hr | 5:h hr | 4:h hr | 2:h hr | 1:h hr',
      lastApart: 3,
    ),
    'voc-s4-m18-04': VoiceBacking._(
      second: '3-4-5-3 | 4-5 6:h | 5-4-3-2 | 3:w',
      chords: [],
    ),
    'voc-s4-m18-05': VoiceBacking._(
      second: '1-3-2-4 | 3-5 4:h | 3-2-1-2 | 1:w',
      chords: [],
    ),
    'voc-s4-m18-06': VoiceBacking._(
      second: "1'-7-6-5 | 6-5 4:h | 3-4-5-7 | 1':w",
      chords: [],
    ),
    'voc-s4-m18-07': VoiceBacking._(
      second: '5-6-5-2 | 3-2 5:h | 6-5-3-2 | 5:w',
      chords: [],
    ),
    'voc-s4-m18-08': VoiceBacking._(
      second: '1-7,-6,-4, | 3,:w | 3,-4,-5,-7, | 1:w',
      chords: [],
    ),
    'voc-s4-m18-09': VoiceBacking._(
      second:
          '3-4-5-3 | 2-3 4:h | 5-6-5-4 | 3:w | '
          '3-4-5-6 | 5-4 3:h | 2-3-4-2 | 3:w',
      chords: [],
    ),
    // The rounds: the same tune two bars earlier, then a held do.
    'voc-s4-m18-10': VoiceBacking._(
      second:
          '1-2-3-1 | 1-2-3-1 | 3-4 5:h | 3-4 5:h | '
          '5:e 6:e 5:e 4:e 3:q 1:q | 5:e 6:e 5:e 4:e 3:q 1:q | '
          '1-5, 1:h | 1-5, 1:h | 1:w | 1:w',
      chords: [1],
    ),
    'voc-s4-m18-11': VoiceBacking._(
      second:
          '3/4: 1:q. 1:q. | 1:q 2:e 3:q. | 3:q 2:e 3:q 4:e | 5:h. | '
          "1':e 1':e 1':e 5:e 5:e 5:e | 3:e 3:e 3:e 1:e 1:e 1:e | "
          '5:q 4:e 3:q 2:e | 1:h. | 1:h. | 1:h.',
      chords: [1],
    ),
    'voc-s4-m18-12': VoiceBacking._(
      second:
          "5-6-5-1' | 1'-7 6:h | 6-5-4-6 | 5:w | "
          "5-6-7-1' | 6-1'-6-4 | 5:h 7:h | 1':w",
      chords: [1, 6, 4, 5, 1, 4, 5, 1],
    ),
    'voc-s4-m18-13': VoiceBacking._(
      second:
          '5-4-3-5 | 6-5 4:h | 3-4-5-6 | 5:w | '
          "1'-7-6-5 | 4-3 2:h | 5-4-3-2 | 3:w",
      chords: [],
    ),
    // Two bars for each chord.
    'voc-s4-m18-14': VoiceBacking._(
      chords: [1, 1, 4, 4, 5, 5, 1, 1, 6, 6, 4, 4, 5, 5, 1, 1],
    ),
    // Each chord goes on through the rest after it.
    'voc-s4-m18-15': VoiceBacking._(chords: [1, 1, 4, 4, 5, 5, 1]),
    'voc-s4-m18-16': VoiceBacking._(
      second:
          "5-6-5-3 | 4-3 2:h | 3-4-5-4 | 3:w | 1'-7-6-5 | 4-5 6:h | "
          "5-6-7-1' | 7:w | 3-4-5-3 | 1'-7 5:h | 5-6-5-2 | 3-2 5:h | "
          "3:e 4:e 5:q 6:q 5:q | 1':h 7:q 6:q | 5:q 4:q 2:h | 3:w",
      chords: [],
    ),
  };
}
