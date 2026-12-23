import 'dart:math' as math;

import '../../src/rust/api.dart';
import '../curriculum/v1_lesson.dart';
import '../drill/drill_sound.dart';
import '../practice/loop/practice_score.dart';
import '../practice/loop/reference_passage.dart' show kMaxReferenceSeconds;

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

/// The written run of a piano lesson: which keys, which hand, how long.
final class PianoTask {
  PianoTask._(this.lesson, this.hands);

  /// Null for a lesson without written keys (`practice.hands`).
  static PianoTask? of(V1Lesson lesson) {
    final hands = lesson.practice.hands;
    return lesson.course != 'pno' || hands == null
        ? null
        : PianoTask._(lesson, hands);
  }

  final V1Lesson lesson;
  final V1Hands hands;

  /// Null: the lesson has no tempo, so there is no click.
  V1Tempo? get tempo => lesson.practice.tempo;

  PianoSound get sound => PianoSound.synthesized;

  /// B♭ and not A♯ where the lesson writes flats.
  bool get flats =>
      RegExp('[A-G]b').hasMatch('${hands.right ?? ''} ${hands.left ?? ''}');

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
