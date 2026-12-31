import 'dart:math' as math;

import '../practice/loop/practice_score.dart';
import 'voice_rules.dart';

/// One reading of the pitch curve. [at] is in seconds from the first beat;
/// [midi] is null where nothing clear was heard.
typedef VoicePoint = ({double at, double? midi});

enum VoiceNoteResult {
  /// The person did not sing this note: another phrase, or left out.
  notSung,

  /// Too little clear sound: no judgement, and never a "wrong" note.
  notHeard,
  matched,
  different,

  /// The reader is not proven for a note of this kind: no judgement. Only the
  /// person can mark it.
  notMeasured,
}

final class VoiceNote {
  const VoiceNote(this.result, [this.cents]);
  final VoiceNoteResult result;

  /// Median distance in cents, octaves folded: + is above the note.
  final double? cents;
}

/// Whether the reader is proven for a note of this pitch and written length:
/// the classes of `tool/voice_pilot/LIMITS.md` that held on both recording
/// sets. Those are low notes (under E3), short and long, and short middle notes
/// (E3 to D#4). Long middle notes, every high note (from E4) and notes under
/// 0.25 s are not shown.
bool voiceProven(double midi, double seconds) =>
    seconds >= _shortest - 1e-9 &&
    (midi < _middleFrom || midi < _highFrom && seconds < _longFrom - 1e-9);

const double _shortest = .25, _longFrom = .5;
const int _middleFrom = 52, _highFrom = 64;

/// Level defaults of the lesson contract, section 6.2 (A5).
const List<int> _cents = [50, 40, 35, 30];
const List<double> _share = [.75, .80, .80, .85];

final class VoiceResult {
  const VoiceResult(this.notes, {required this.level});
  final List<VoiceNote> notes;
  final int level;

  int _count(VoiceNoteResult r) => notes.where((n) => n.result == r).length;
  int get matched => _count(VoiceNoteResult.matched);
  int get different => _count(VoiceNoteResult.different);
  int get notHeard => _count(VoiceNoteResult.notHeard);
  int get notMeasured => _count(VoiceNoteResult.notMeasured);
  int get judged => matched + different;
  int get sung => judged + notHeard;

  /// Enough was heard to say anything: at least half of the sung notes.
  bool get enough => judged > 0 && judged * 2 >= sung;

  /// Only the sung notes count (question 14).
  bool get passed => enough && matched >= judged * _share[level - 1] - 1e-9;

  /// The same notes after a run in which no voice was heard: a note without a
  /// measurement is then simply not heard.
  VoiceResult silent() => VoiceResult([
    for (final n in notes)
      n.result == VoiceNoteResult.notMeasured
          ? const VoiceNote(VoiceNoteResult.notHeard)
          : n,
  ], level: level);

  /// [passed], with the person's own word for [marked] of the notes that were
  /// not measured. Without such a note this is [passed] itself; with one it is
  /// never a measured result.
  bool passedWith(int marked) {
    if (notMeasured == 0) return passed;
    final told = judged + notMeasured;
    return told * 2 >= sung + notMeasured &&
        matched + marked >= told * _share[level - 1] - 1e-9;
  }
}

/// Compares the curve with the line, octaves folded ("sing in your own
/// octave"). A breath never costs a note, and a note counts as complete after
/// [kVoiceLongestNote] seconds. The person may start a little late: one shift
/// for the whole line, up to [maxLate] seconds, is found first. A note of which
/// less than [heldShare] was heard is not judged.
VoiceResult judgeVoice({
  required PracticeScore score,
  required List<int> notes,
  required Set<int> sung,
  required List<VoicePoint> curve,
  required int bpm,
  required int level,
  int? cents,
  double maxLate = .45,
  double heldShare = 1 / 3,
}) {
  assert(level >= 1 && level <= 4);
  VoiceResult at(double late) => VoiceResult([
    for (final (i, e) in score.events.indexed)
      sung.contains(i)
          ? _judge(
              e,
              notes[i],
              curve,
              bpm,
              late,
              cents ?? _cents[level - 1],
              heldShare,
            )
          : const VoiceNote(VoiceNoteResult.notSung),
  ], level: level);
  var best = at(0);
  for (var late = .05; late <= maxLate + 1e-9; late += .05) {
    final next = at(late);
    if (next.matched > best.matched) best = next;
  }
  return best;
}

VoiceNote _judge(
  PracticeEvent e,
  int note,
  List<VoicePoint> curve,
  int bpm,
  double late,
  int tolerance,
  double heldShare,
) {
  final beat = 60 / bpm;
  final written = e.durationBeats * beat;
  if (!voiceProven(note.toDouble(), written)) {
    return const VoiceNote(VoiceNoteResult.notMeasured);
  }
  final length = math.min(written, kVoiceLongestNote);
  final start = e.startBeat * beat + late;
  // The slide into the note and its end say little about the note.
  final from = start + math.min(length * .25, .2);
  final to = start + length * .9;
  final heard = <double>[], sung = <double>[];
  var all = 0;
  for (final p in curve) {
    if (p.at < from || p.at >= to) continue;
    all++;
    final midi = p.midi;
    if (midi != null) {
      heard.add(foldedCents(midi, note));
      sung.add(midi);
    }
  }
  if (heard.length < 2 || heard.length < all * heldShare) {
    return const VoiceNote(VoiceNoteResult.notHeard);
  }
  // Any octave is welcome, but the voice itself has to be in a proven class.
  if (!voiceProven(voiceMedian(sung), written)) {
    return const VoiceNote(VoiceNoteResult.notMeasured);
  }
  heard.sort();
  final cents = heard[heard.length ~/ 2];
  return VoiceNote(
    cents.abs() <= tolerance
        ? VoiceNoteResult.matched
        : VoiceNoteResult.different,
    cents,
  );
}

/// A line of note values, sung on one easy note. When a voice starts a note was
/// never measured against recordings, so no start gets a judgement.
VoiceResult judgeVoiceRhythm({
  required PracticeScore score,
  required int level,
}) => VoiceResult([
  for (final _ in score.events) const VoiceNote(VoiceNoteResult.notMeasured),
], level: level);

/// One sound of a free task: from, to (seconds) and its readings.
typedef VoiceSound = ({double from, double to, List<double> midi});

/// The separate sounds of a curve: silence longer than [gap] ends one, and
/// anything shorter than [atLeast] is no sound.
List<VoiceSound> voiceSounds(
  List<VoicePoint> curve, {
  double gap = .15,
  double atLeast = .06,
}) {
  final sounds = <VoiceSound>[];
  for (final p in curve) {
    final midi = p.midi;
    if (midi == null) continue;
    if (sounds.isEmpty || p.at - sounds.last.to > gap) {
      sounds.add((from: p.at, to: p.at, midi: [midi]));
    } else {
      final last = sounds.removeLast();
      sounds.add((from: last.from, to: p.at, midi: last.midi..add(midi)));
    }
  }
  return [
    for (final s in sounds)
      if (s.to - s.from >= atLeast) s,
  ];
}

double voiceMedian(List<double> midi) => ([...midi]..sort())[midi.length ~/ 2];

/// Distance to the nearest octave of [note], -600 to 600 cents.
double foldedCents(double midi, int note) {
  final d = (midi - note) * 100;
  return d - 1200 * (d / 1200).round();
}

/// Question 16. A jump of the curve inside one slide: a hint, never a fault.
/// The voice breaks off on one pitch and is on another, four half steps away or
/// more, within [_crackGap]: what is read in between, or not read at all, is
/// the reading window across the break. On both sides the voice stays for a
/// moment, so one or two readings that slip are no crack, and neither is an
/// octave step (a known slip of pitch finders) or a new note after a breath.
int voiceCracks(List<VoicePoint> curve) {
  bool stays(int from, int step) {
    final here = curve[from];
    for (var i = from + step; i >= 0 && i < curve.length; i += step) {
      final midi = curve[i].midi;
      if (midi == null || (midi - here.midi!).abs() > 2) return false;
      if ((curve[i].at - here.at).abs() > .015) return true;
    }
    // The end of the curve so far says nothing yet; its start does.
    return step < 0;
  }

  var cracks = 0;
  var counted = double.negativeInfinity;
  for (var i = 0; i + 1 < curve.length; i++) {
    // One break counts once, whatever is read across it.
    if (curve[i].at - counted < _crackGap) continue;
    final a = curve[i].midi, next = curve[i + 1].midi;
    if (a == null || next != null && (next - a).abs() <= 2) continue;
    if (!stays(i, -1)) continue;
    for (
      var j = i + 1;
      j < curve.length && curve[j].at - curve[i].at < _crackGap;
      j++
    ) {
      final b = curve[j].midi;
      if (b == null) continue;
      final jump = (b - a).abs();
      if (jump < 4 || (jump - 12).abs() <= .5 || !stays(j, 1)) continue;
      cracks++;
      counted = curve[i].at;
      break;
    }
  }
  return cracks;
}

/// The reading window (46 ms) and two readings more.
const double _crackGap = .07;
