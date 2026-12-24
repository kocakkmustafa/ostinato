import 'dart:math' as math;

import '../../src/rust/api.dart';
import '../curriculum/v1_lesson.dart';
import '../drill/drill_sound.dart';
import '../guitar_journey.dart' show GuitarText;
import '../practice/loop/practice_score.dart';
import '../practice/loop/reference_passage.dart' show kMaxReferenceSeconds;
import '../tuner/tunings.dart' show midiNoteName;
import 'piano_notation.dart';

/// O2-164: what tells the app which notes were played.
enum PianoInput {
  microphone,
  cable,
  bluetooth;

  bool get isKeyboard => this != microphone;
}

/// Where a piano sound of the app comes from. Every result names it.
enum PianoSound {
  /// Made by the app (`renderDrillSound`).
  synthesized,

  /// A true recording of a piano. The app has none today.
  recorded,
}

/// The judge of `rust/src/practice/key_judge.rs`; tests bring their own.
typedef KeyJudge = KeyRunReport Function({required KeyRunInput input});

/// O2-166: what it takes to pass a piano test played at the keys, in the words
/// of the lesson; null for every other lesson. Only these rules are written for
/// the learner: in a voice lesson the same field holds the author's notes.
GuitarText? pianoTestRule(V1Lesson lesson) =>
    lesson.course == 'pno' &&
        lesson.practice.sections.any((s) => s.kind == V1SectionKind.keys)
    ? lesson.practice.pass.text
    : null;

/// The written run of a piano lesson: which keys, which hand, how long.
final class PianoTask {
  PianoTask._(this.lesson, this.hands, this.notation);

  /// Null for a lesson without written keys (`practice.hands`). [notation]: the
  /// staff of a line just made.
  static PianoTask? of(V1Lesson lesson, {PianoNotation? notation}) {
    final hands = lesson.practice.hands;
    return lesson.course != 'pno' || hands == null
        ? null
        : PianoTask._(lesson, hands, notation);
  }

  final V1Lesson lesson;
  final V1Hands hands;

  /// Null: the line is shown by the names of its notes.
  final PianoNotation? notation;

  /// Null: the lesson has no tempo, so there is no click.
  V1Tempo? get tempo => lesson.practice.tempo;

  PianoSound get sound => PianoSound.synthesized;

  /// The names of the notes as the lesson writes them: D♭ stays D♭ and C♯
  /// stays C♯, also in one line (a chromatic scale up and down).
  List<String> names(KeyRunReport line) {
    final names = List.filled(line.notes.length, '');
    for (final left in [false, true]) {
      final written = [
        for (final m in RegExp(
          r'[A-G][#♯b♭]?-?\d',
        ).allMatches((left ? hands.left : hands.right) ?? ''))
          m[0]!.replaceAll('#', '♯').replaceAll('b', '♭'),
      ];
      final open = [
        for (final (i, n) in line.notes.indexed)
          if (n.leftHand == left) i,
      ];
      // In a chord the judge may order the keys differently, and two notes
      // tied together are one key: so look ahead for the next one that fits.
      var from = 0;
      final spelled = <int, String>{};
      for (final i in open) {
        final midi = line.notes[i].midi;
        final at = written.indexWhere((w) => _midiOf(w) == midi, from);
        if (at < 0) {
          // Played again (`×2`): as it was spelled before.
          names[i] = spelled[midi] ?? midiNoteName(midi);
          continue;
        }
        names[i] = spelled[midi] = written[at];
        // The place moves on only when everything before it was read.
        written[at] = '';
        while (from < written.length && written[from].isEmpty) {
          from++;
        }
      }
    }
    return names;
  }

  static int? _midiOf(String name) {
    if (name.isEmpty) return null;
    final base = const {
      'C': 0,
      'D': 2,
      'E': 4,
      'F': 5,
      'G': 7,
      'A': 9,
      'B': 11,
    }[name[0]]!;
    final sign = name.contains('♯')
        ? 1
        : name.contains('♭')
        ? -1
        : 0;
    final octave = int.parse(name.replaceAll(RegExp('[A-G♯♭]'), ''));
    return (octave + 1) * 12 + base + sign;
  }

  KeyRunInput input({
    List<KeyRunPress> presses = const [],
    double? bpm,
    double startMs = 0,
    double? nowMs,
    bool calibrated = false,
  }) => KeyRunInput(
    right: hands.right,
    left: hands.left,
    presses: presses,
    bpm: bpm,
    startMs: startMs,
    nowMs: nowMs,
    level: lesson.level,
    calibrated: calibrated,
  );

  /// The line itself: a run in which nothing was played. Throws what the
  /// judge throws for a line it cannot read.
  KeyRunReport schedule(KeyJudge judge) => judge(input: input(nowMs: 0));
}

int barCountOf(KeyRunReport line) =>
    math.max(1, (line.totalBeats / line.beatsPerBar).ceil());

int barOf(KeyRunReport line, KeyRunNote note) =>
    (note.startBeat + 1e-6) ~/ line.beatsPerBar;

/// What one hand does in a bar, in order: keys that are pressed together, or
/// a rest ([notes] is empty). [beats] is how long it lasts as written.
typedef PianoStep = ({List<int> notes, double beats});

List<PianoStep> pianoSteps(KeyRunReport line, int bar, {required bool left}) {
  final from = (bar * line.beatsPerBar).toDouble();
  final steps = <PianoStep>[];
  final byStrike = <int, List<int>>{};
  // Until when the hand is busy, with what it carries over from bars before.
  var busy = from;
  for (final (i, n) in line.notes.indexed) {
    if (n.leftHand != left) continue;
    final at = barOf(line, n);
    if (at < bar) busy = math.max(busy, n.startBeat + n.holdBeats);
    if (at == bar) (byStrike[n.strike] ??= []).add(i);
  }
  void rest(double until) {
    if (until - busy > 1e-3) steps.add((notes: const [], beats: until - busy));
  }

  for (final keys in byStrike.values) {
    rest(line.notes[keys.first].startBeat);
    final beats = [
      for (final i in keys) line.notes[i].holdBeats,
    ].reduce(math.max);
    steps.add((notes: keys, beats: beats));
    busy = math.max(busy, line.notes[keys.first].startBeat + beats);
  }
  rest(math.min(from + line.beatsPerBar, line.totalBeats));
  return steps;
}

/// 2, ½, 1½; what has no simple sign is written with a point.
String beatsText(double beats) {
  final whole = (beats + 1e-3).floor();
  final part = beats - whole;
  for (final (value, sign) in const [
    (.0, ''),
    (.25, '¼'),
    (.5, '½'),
    (.75, '¾'),
    (1 / 3, '⅓'),
    (2 / 3, '⅔'),
  ]) {
    if ((part - value).abs() < 2e-3) {
      return whole == 0 && sign.isNotEmpty ? sign : '$whole$sign';
    }
  }
  return beats.toStringAsFixed(2);
}

/// The sound of the line, and how many bars of it fit into one clip.
({DrillSound sound, int bars}) pianoLineSound(KeyRunReport line, int bpm) {
  final beat = 60 / bpm;
  final all = barCountOf(line);
  final fit = ((kMaxReferenceSeconds - 1) / (beat * line.beatsPerBar)).floor();
  final bars = fit.clamp(1, all);
  return (
    bars: bars,
    sound: DrillSound([
      for (final n in line.notes)
        if (barOf(line, n) < bars)
          DrillNote(
            at: n.startBeat * beat,
            midi: n.midi.toDouble(),
            seconds: n.holdBeats * beat,
            gain: .5,
          ),
    ]),
  );
}

/// The only thing the microphone may be asked to judge at the piano: a line in
/// which never two keys sound together. [of] is the one way to get it, so no
/// path can lead a chord, two hands together or a melody over a held key to
/// the microphone. Measured on 2026-12-22 (O2-163): of 303 pairs of keys the
/// microphone judge recognised 1 to 4; with one key at a time and loud enough
/// 56 of 58.
final class SingleKeyLine {
  const SingleKeyLine._(this.score);

  final PracticeScore score;

  static SingleKeyLine? of(PianoTask task, KeyRunReport line) {
    final practice = task.lesson.practice;
    final written = practice.sequence;
    if (written == null || !practice.engineSteps.contains('A6')) return null;
    // `C3_:q`: the pedal carries the note, or the lesson does not say how long
    // it sounds.
    for (final hand in [task.hands.right, task.hands.left]) {
      if (hand != null && RegExp(r'_(?=[:/|\s]|$)').hasMatch(hand)) return null;
    }
    for (var i = 1; i < line.notes.length; i++) {
      final before = line.notes[i - 1], note = line.notes[i];
      if (note.strike == before.strike) return null;
    }
    // Every earlier key, not only the last one: a bass may be held long.
    var soundsUntil = 0.0;
    for (final note in line.notes) {
      if (note.startBeat < soundsUntil - 1e-6) return null;
      soundsUntil = math.max(soundsUntil, note.startBeat + note.holdBeats);
    }
    final PracticeScore score;
    try {
      score = PracticeScore.parse(written);
    } on FormatException {
      return null;
    }
    // The microphone reads `sequence`, the keyboard `hands`: both must be the
    // same line, or the check above says nothing about this one.
    if (score.events.length != line.notes.length) return null;
    for (final (i, e) in score.events.indexed) {
      final note = line.notes[i];
      if (e.kind != PracticeEventKind.pitch ||
          e.midi != note.midi ||
          (e.startBeat - note.startBeat).abs() > 1e-6) {
        return null;
      }
    }
    return SingleKeyLine._(score);
  }
}
