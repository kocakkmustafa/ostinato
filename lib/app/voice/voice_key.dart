import 'dart:math' as math;

import '../practice/loop/practice_score.dart';
import 'voice_rules.dart';
import 'voice_state.dart';

/// R4 and questions 13, 14: which notes of a line this person sings, and in
/// which key. The person is never sorted into a voice type and never compared
/// with an average pitch.

const List<int> _major = [0, 2, 4, 5, 7, 9, 11];

/// Half steps of a degree event above "do": `8` = `1'` = 12, `7,` = -1.
int degreeSemitones(PracticeEvent e) {
  final step = e.degree! - 1;
  return _major[step % 7] +
      12 * (step ~/ 7) +
      e.degreeShift +
      12 * e.degreeOctave;
}

/// The notes a person may sing now, as MIDI notes, both ends included.
typedef VoiceWindow = ({int low, int high});

/// With both limits saved: R4. Without them: the window of question 13 around
/// "do", narrowed by a limit that is saved already. Null: no own pitch known.
VoiceWindow? voiceWindow(VoiceState s, VoiceTaskRules task) {
  final low = s.low, high = s.high;
  if (low != null && high != null) {
    return (low: low + task.margin, high: high - task.margin);
  }
  final base = voiceDo(s, task);
  if (base == null) return null;
  return (
    low: math.max(base - kVoiceBelowDo, low == null ? 0 : low + task.margin),
    high: math.min(
      base + kVoiceAboveDo,
      high == null ? 127 : high - task.margin,
    ),
  );
}

/// The person's own "do" to start from: the speaking pitch, or before that
/// lesson the middle of the three free hums, for three lessons only.
int? voiceDo(VoiceState s, VoiceTaskRules task) =>
    s.speakingPitch ??
    (kVoiceTemporaryDoLessons.contains(task.lessonId) ? s.temporaryDo : null);

/// Notes `[from, to)` of a line that belong together.
final class VoicePhrase {
  const VoicePhrase(this.from, this.to, {required this.afterRest});
  final int from, to;

  /// Only such a phrase may move by an octave (question 14, step 3).
  final bool afterRest;
}

/// The phrases of [score]: a rest ends a phrase, and nothing longer than one
/// breath ([kVoiceLongestBreath]) stays in one piece: it is cut at a bar line,
/// or before the note that would make it too long. The screen shows a breath
/// mark at every cut.
List<VoicePhrase> voicePhrases(PracticeScore score, {required int bpm}) {
  final events = score.events;
  final longest = kVoiceLongestBreath * bpm / 60;
  final phrases = <VoicePhrase>[];
  var from = 0;
  var afterRest = true;
  int? barLine;
  for (var i = 1; i <= events.length; i++) {
    final rest =
        i < events.length && events[i].startBeat - events[i - 1].endBeat > 1e-6;
    if (i == events.length || rest) {
      phrases.add(VoicePhrase(from, i, afterRest: afterRest));
      from = i;
      afterRest = true;
      barLine = null;
      continue;
    }
    if (events[i].bar != events[i - 1].bar) barLine = i;
    if (events[i].endBeat - events[from].startBeat > longest + 1e-6) {
      final cut = barLine != null && barLine > from ? barLine : i;
      phrases.add(VoicePhrase(from, cut, afterRest: afterRest));
      from = cut;
      afterRest = false;
      barLine = null;
    }
  }
  return phrases;
}

enum VoicePlanKind {
  /// Every phrase is sung.
  whole,

  /// At least half of the phrases are sung; the app plays the others.
  part,

  /// Less than half fits: listening and reading only, done without singing.
  listenOnly,

  /// No own pitch known, or the line needs more than the first window.
  waitForPitch,
  waitForRange,
}

final class VoicePlan {
  const VoicePlan({
    required this.kind,
    this.doMidi = 60,
    this.notes = const [],
    this.phrases = const [],
    this.sungPhrases = const {},
    this.movedPhrases = const {},
  });

  final VoicePlanKind kind;
  final int doMidi;

  /// One entry per event: the MIDI note to sing or hear, in the person's key.
  final List<int> notes;
  final List<VoicePhrase> phrases;
  final Set<int> sungPhrases;

  /// Phrase index → octaves it was moved (+1 or -1); the screen says so.
  final Map<int, int> movedPhrases;

  /// Notes that the person sings; a left-out note is only heard.
  Set<int> sungNotes(Set<int> leftOut) => {
    for (final p in sungPhrases)
      for (var i = phrases[p].from; i < phrases[p].to; i++)
        if (!leftOut.contains(notes[i])) i,
  };
}

/// Question 14 in its order: another key, then only the phrases that fit, then
/// a whole phrase by an octave, then listening only.
VoicePlan voicePlan(
  PracticeScore score,
  VoiceState s,
  VoiceTaskRules task, {
  required int bpm,
}) {
  final window = voiceWindow(s, task);
  if (window == null) {
    return const VoicePlan(kind: VoicePlanKind.waitForPitch);
  }
  final steps = [for (final e in score.events) degreeSemitones(e)];
  final phrases = voicePhrases(score, bpm: bpm);
  bool fits(VoicePhrase p, int base) {
    for (var i = p.from; i < p.to; i++) {
      final note = base + steps[i];
      if (note < window.low || note > window.high) return false;
    }
    return true;
  }

  if (!s.hasRange) {
    // Question 13: "do" stays the person's own pitch; no other key is tried.
    final base = voiceDo(s, task)!;
    return phrases.every((p) => fits(p, base))
        ? VoicePlan(
            kind: VoicePlanKind.whole,
            doMidi: base,
            notes: [for (final v in steps) base + v],
            phrases: phrases,
            sungPhrases: {for (var i = 0; i < phrases.length; i++) i},
          )
        : const VoicePlan(kind: VoicePlanKind.waitForRange);
  }

  // The key with the most phrases as written, then with the most after an
  // octave move, then the one nearest to the person's speaking pitch.
  final near = s.speakingPitch ?? (window.low + window.high) ~/ 2;
  VoicePlan? best;
  (int, int, int)? bestScore;
  for (var base = window.low - 24; base <= window.high + 24; base++) {
    final sung = <int>{};
    final moved = <int, int>{};
    for (var i = 0; i < phrases.length; i++) {
      if (fits(phrases[i], base)) {
        sung.add(i);
      } else if (phrases[i].afterRest) {
        for (final octave in const [-1, 1]) {
          if (fits(phrases[i], base + 12 * octave)) {
            moved[i] = octave;
            break;
          }
        }
      }
    }
    final value = (sung.length, moved.length, -(base - near).abs());
    if (bestScore != null && !_better(value, bestScore)) continue;
    bestScore = value;
    final all = {...sung, ...moved.keys};
    best = VoicePlan(
      kind: all.length == phrases.length
          ? VoicePlanKind.whole
          : all.length * 2 >= phrases.length
          ? VoicePlanKind.part
          : VoicePlanKind.listenOnly,
      doMidi: base,
      notes: [
        for (var p = 0; p < phrases.length; p++)
          for (var i = phrases[p].from; i < phrases[p].to; i++)
            base + steps[i] + 12 * (moved[p] ?? 0),
      ],
      phrases: phrases,
      sungPhrases: all,
      movedPhrases: moved,
    );
  }
  return best!;
}

bool _better((int, int, int) a, (int, int, int) b) => a.$1 != b.$1
    ? a.$1 > b.$1
    : a.$2 != b.$2
    ? a.$2 > b.$2
    : a.$3 > b.$3;
