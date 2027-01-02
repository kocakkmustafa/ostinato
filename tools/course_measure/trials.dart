// What is asked of the engine, and how the answers are counted.
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ostinato/app/practice/loop/practice_judge.dart';
import 'package:ostinato/app/practice/loop/practice_marks.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';
import 'package:ostinato_audio/ostinato_audio.dart';

import 'sounds.dart';

/// A note with a known beginning.
final class Clip {
  const Clip(this.samples, this.midi, this.attack);
  final Float64List samples;
  final int midi, attack;
}

Clip madeUpClip(Instrument i, int midi, Condition c, {int seed = 1}) {
  final pre = (preRollSeconds * sampleRate).round();
  final note = madeUpNote(i, midi, 1, seed: seed);
  return Clip(
    hear([...List<double>.filled(pre, 0), ...note], c, seed: seed),
    midi,
    pre,
  );
}

/// `app` is the judge the lessons use, unchanged. `opened` keeps the same
/// attack finder and gives the pitch check the instrument's own range.
enum Judge { app, opened }

const _config = JudgeConfig();

int _ms(int ms) => (ms * sampleRate / 1000).round();

PracticeMark judge(Clip clip, int expectedMidi, Judge which, Instrument i) {
  final floor = rmsDbOf(clip.samples, 0, clip.attack - _ms(20));
  final from = clip.attack - _ms(_config.earlyMs);
  final to = clip.attack + _ms(_config.lateMs);
  if (which == Judge.app) {
    return judgeNote(
      NoteJudgeRequest(
        samples: clip.samples,
        sampleRate: sampleRate,
        kind: PracticeEventKind.pitch,
        expectedMidi: expectedMidi,
        expectedIndex: clip.attack,
        searchFrom: math.max(0, from),
        searchTo: to,
        analysisMs: _config.analysisMs,
        roomFloorDb: floor,
      ),
    ).mark;
  }
  int? best;
  for (final a in noteAttacks(
    clip.samples,
    sampleRate,
    PracticeEventKind.pitch,
  )) {
    if (a < from || a > to) continue;
    if (best == null || (a - clip.attack).abs() < (best - clip.attack).abs()) {
      best = a;
    }
  }
  if (best == null) return PracticeMark.couldNotHear;
  return _pitch(clip, expectedMidi, which, i, best);
}

/// The lessons' pitch check from a given beginning; `opened` widens its range.
PracticeMark _pitch(
  Clip clip,
  int expectedMidi,
  Judge which,
  Instrument i,
  int beginning,
) {
  const standard = NoteVerifierConfig();
  final opened = which == Judge.opened;
  final verdict =
      GuitarNoteVerifier(
            config: NoteVerifierConfig(
              analysisMs: _config.analysisMs,
              minAnalysisMs: _config.minAnalysisMs,
              minHz: opened ? midiHz(i.lowMidi - 2) : standard.minHz,
              maxHz: opened ? midiHz(i.highMidi + 2) : standard.maxHz,
            ),
          )
          .verify(
            clip.samples,
            sampleRate: sampleRate,
            expectedMidi: expectedMidi,
            onsetIndex: beginning,
            roomFloorDb: rmsDbOf(clip.samples, 0, clip.attack - _ms(20)),
          )
          .verdict;
  return switch (verdict) {
    NoteVerdict.correct => PracticeMark.correct,
    NoteVerdict.differentNote => PracticeMark.differentNote,
    NoteVerdict.couldNotHear => PracticeMark.couldNotHear,
  };
}

/// Whether a beginning is found inside the judge's search window.
bool hasBeginning(Clip clip) =>
    noteAttacks(clip.samples, sampleRate, PracticeEventKind.pitch).any(
      (a) =>
          a >= clip.attack - _ms(_config.earlyMs) &&
          a <= clip.attack + _ms(_config.lateMs),
    );

/// Right notes asked as themselves, and asked as a wrong note.
final class NoteScore {
  int notes = 0, correct = 0, refused = 0, unheard = 0;
  int wrongAsked = 0, wrongAccepted = 0;

  /// Of [unheard]: no beginning was found where the note began.
  int noBeginning = 0;

  /// Right notes the pitch check accepts when it is told the true beginning:
  /// what the pitch side can do apart from the beginning finder.
  int correctFromTruth = 0;
  final List<int> missed = [];

  void add(Clip clip, Judge which, Instrument i) {
    notes++;
    if (_pitch(clip, clip.midi, which, i, clip.attack) ==
        PracticeMark.correct) {
      correctFromTruth++;
    }
    switch (judge(clip, clip.midi, which, i)) {
      case PracticeMark.correct:
        correct++;
      case PracticeMark.differentNote:
        refused++;
        missed.add(clip.midi);
      default:
        unheard++;
        if (!hasBeginning(clip)) noBeginning++;
        missed.add(clip.midi);
    }
    // A semitone off and an octave off: neither may be accepted.
    for (final wrong in [clip.midi + 1, clip.midi + 12]) {
      wrongAsked++;
      if (judge(clip, wrong, which, i) == PracticeMark.correct) wrongAccepted++;
    }
  }

  Map<String, Object> toJson() => {
    'notes': notes,
    'correct': correct,
    'calledDifferent': refused,
    'couldNotHear': unheard,
    'noBeginning': noBeginning,
    'correctFromTruth': correctFromTruth,
    'wrongAsked': wrongAsked,
    'wrongAccepted': wrongAccepted,
    'missedMidi': missed,
  };
}

/// Pairs each true beginning with at most one found one within [toleranceMs].
({int hit, int truth, int found, List<double> errorsMs}) matchOnsets(
  List<int> truth,
  List<int> found, {
  double toleranceMs = 50,
}) {
  final used = <int>{};
  final errors = <double>[];
  for (final t in truth) {
    int? best;
    for (var j = 0; j < found.length; j++) {
      if (used.contains(j)) continue;
      if (best == null || (found[j] - t).abs() < (found[best] - t).abs()) {
        best = j;
      }
    }
    if (best == null) continue;
    final ms = (found[best] - t) * 1000 / sampleRate;
    if (ms.abs() > toleranceMs) continue;
    used.add(best);
    errors.add(ms);
  }
  return (
    hit: errors.length,
    truth: truth.length,
    found: found.length,
    errorsMs: errors,
  );
}

double percentile(List<double> values, double p) {
  if (values.isEmpty) return double.nan;
  final s = List<double>.of(values)..sort();
  return s[((s.length - 1) * p).round()];
}

/// A line of notes on a beat, some early and some late on purpose.
final class Line {
  const Line(this.samples, this.attacks, this.beats);
  final List<double> samples;
  final List<int> attacks, beats;
}

const beatSeconds = .6;

/// [notes] are laid on a 100 beats-a-minute grid, each moved by up to 60 ms.
Line lineOf(List<List<double>> notes, {int seed = 3}) {
  final rng = math.Random(seed);
  final beats = <int>[], attacks = <int>[];
  final step = (beatSeconds * sampleRate).round();
  final out = List<double>.filled(step * (notes.length + 2), 0);
  final keep = (.5 * sampleRate).round();
  final fade = (.03 * sampleRate).round();
  for (var n = 0; n < notes.length; n++) {
    final beat = step * (n + 1);
    final at = beat + _ms(rng.nextInt(121) - 60);
    beats.add(beat);
    attacks.add(at);
    final length = math.min(keep, notes[n].length);
    for (var i = 0; i < length; i++) {
      final gain = i > length - fade ? (length - i) / fade : 1.0;
      out[at + i] += notes[n][i] * gain;
    }
  }
  return Line(out, attacks, beats);
}

final class TimingScore {
  int truth = 0, found = 0, hit = 0;
  final List<double> onsetErrorsMs = [], rhythmErrorsMs = [];

  /// [samples] must already have gone through the channel.
  void add(List<double> samples, List<int> attacks, [List<int>? beats]) {
    final starts = noteAttacks(samples, sampleRate, PracticeEventKind.pitch);
    final m = matchOnsets(attacks, starts);
    truth += m.truth;
    found += m.found;
    hit += m.hit;
    onsetErrorsMs.addAll(m.errorsMs);
    if (beats == null) return;
    int us(int sample) => (sample * 1000000 / sampleRate).round();
    final report = const MetronomeAligner().align(
      onsets: [for (final s in starts) Onset(tUs: us(s), strength: 1)],
      beatTimesUs: [for (final b in beats) us(b)],
    );
    for (final d in report.deviations) {
      final n = beats.indexWhere((b) => us(b) == d.beatTUs);
      final played = (attacks[n] - beats[n]) * 1000 / sampleRate;
      rhythmErrorsMs.add((d.deviationMs - played).abs());
    }
  }

  Map<String, Object?> toJson() => {
    'beginnings': truth,
    'found': found,
    'hit': hit,
    'onsetBiasMs': _round(percentile(onsetErrorsMs, .5)),
    'rhythmBeats': rhythmErrorsMs.length,
    'rhythmErrorMedianMs': _round(percentile(rhythmErrorsMs, .5)),
    'rhythmErrorP90Ms': _round(percentile(rhythmErrorsMs, .9)),
  };

  static double? _round(double v) =>
      v.isNaN ? null : double.parse(v.toStringAsFixed(1));
}
