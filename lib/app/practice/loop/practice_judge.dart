import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ostinato_audio/ostinato_audio.dart';

import '../../audio/audio_continuity.dart';
import 'hearing_hint.dart';
import 'metronome.dart';
import 'practice_marks.dart';
import 'practice_score.dart';

/// F2.4 — from microphone samples to one of three marks per expected note
/// (pure Dart; the controller only schedules). RAM only: nothing here writes
/// or sends audio, and [CaptureBuffer.clear] zero-fills what it held.

/// Fixed analysis constants. Windows are wide because output/input latency is
/// not calibrated yet (F4.2); timing is reported separately and shown only
/// after calibration. All values `expertPending`.
final class JudgeConfig {
  const JudgeConfig({
    this.earlyMs = 160,
    this.lateMs = 260,
    this.maxShareOfGap = .5,
    this.skipAfterOnsetMs = 80,
    this.analysisMs = 320,
    this.minAnalysisMs = 120,
    this.marginMs = 40,
    this.levelAboveFloorDb = 6,
    this.clipPeak = .98,
    this.tuningOffsetCents = 0,
    this.sustainedTone = false,
  });

  /// Attack search window around the expected (heard) time.
  final int earlyMs, lateMs;

  /// The window never reaches past this share of the gap to a neighbour.
  final double maxShareOfGap;
  final int skipAfterOnsetMs, analysisMs, minAnalysisMs, marginMs;
  final double levelAboveFloorDb, clipPeak;

  /// O2-164: how far the learner's piano is from A4 = 440 Hz. It moves the
  /// centre of the pitch window; the width stays, so nothing is judged more
  /// mildly.
  final double tuningOffsetCents;

  /// The instrument is blown (flute, recorder): notes begin slowly or slurred
  /// and reach above the other instruments.
  final bool sustainedTone;
}

/// RAM ring of recent capture, on the capture clock. Samples pass a click-band
/// reject filter on the way in, so the 6 kHz metronome (F2.2) stays out of
/// the pitch analysis as well as the onset band.
final class CaptureBuffer {
  CaptureBuffer({this.keepSeconds = 8});

  final double keepSeconds;
  final List<_Chunk> _chunks = [];
  ClickBandReject? _filter;
  int? _sampleRate;

  int? get sampleRate => _sampleRate;
  bool get isEmpty => _chunks.isEmpty;
  int? get endUs => _chunks.isEmpty ? null : _chunks.last.endUs;

  /// Returns the RMS level (dBFS) of the filtered chunk.
  double push(AudioChunk chunk) {
    if (_sampleRate != chunk.sampleRate) {
      clear();
      _sampleRate = chunk.sampleRate;
      _filter = ClickBandReject(chunk.sampleRate);
    }
    final x = Float64List.fromList(chunk.samples);
    _filter!.process(x);
    final c = _Chunk(chunk.tStartUs, x, chunk.playbackActive, chunk.sampleRate);
    _chunks.add(c);
    final keepFrom = c.endUs - (keepSeconds * 1e6).round();
    while (_chunks.length > 1 && _chunks.first.endUs < keepFrom) {
      final old = _chunks.removeAt(0).samples;
      old.fillRange(0, old.length, 0);
    }
    return rmsDb(x);
  }

  /// Samples covering `[fromUs, toUs)`; gaps are zeros. Also says whether any
  /// covered chunk carried `playbackActive` within `[flagFromUs, flagToUs)`,
  /// and whether capture is missing anywhere in the range (more than the
  /// jitter [AudioContinuity] already allows between two chunks).
  CaptureSlice slice(int fromUs, int toUs, {int? flagFromUs, int? flagToUs}) {
    final rate = _sampleRate ?? 48000;
    final n = math.max(0, ((toUs - fromUs) * rate / 1e6).round());
    final out = Float64List(n);
    var playback = false, incomplete = false;
    var coveredToUs = fromUs;
    const jitterUs = AudioContinuity.schedulingJitterUs;
    final fa = flagFromUs ?? fromUs, fb = flagToUs ?? toUs;
    for (final c in _chunks) {
      if (c.playback && c.endUs > fa && c.startUs < fb) playback = true;
      if (c.endUs <= fromUs || c.startUs >= toUs) continue;
      if (c.startUs - coveredToUs > jitterUs) incomplete = true;
      coveredToUs = math.max(coveredToUs, c.endUs);
      final offset = ((c.startUs - fromUs) * rate / 1e6).round();
      for (var i = 0; i < c.samples.length; i++) {
        final j = offset + i;
        if (j >= 0 && j < n) out[j] = c.samples[i];
      }
    }
    if (toUs - coveredToUs > jitterUs) incomplete = true;
    return CaptureSlice(out, fromUs, rate, playback, incomplete: incomplete);
  }

  void clear() {
    for (final c in _chunks) {
      c.samples.fillRange(0, c.samples.length, 0);
    }
    _chunks.clear();
    _filter = null;
    _sampleRate = null;
  }

  static double rmsDb(List<double> x) {
    if (x.isEmpty) return -160;
    var e = 0.0;
    for (final v in x) {
      e += v * v;
    }
    return 10 * math.log(math.max(e / x.length, 1e-16)) / math.ln10;
  }
}

final class _Chunk {
  _Chunk(this.startUs, this.samples, this.playback, int rate)
    : endUs = startUs + (samples.length * 1e6 / rate).round();
  final int startUs, endUs;
  final Float64List samples;
  final bool playback;
}

final class CaptureSlice {
  const CaptureSlice(
    this.samples,
    this.startUs,
    this.sampleRate,
    this.playback, {
    this.incomplete = false,
  });
  final Float64List samples;
  final int startUs;
  final int sampleRate;
  final bool playback;

  /// Part of the range was never captured (it is zeros in [samples]).
  final bool incomplete;

  int indexOf(int tUs) => ((tUs - startUs) * sampleRate / 1e6).round();
  int timeOf(int index) => startUs + (index * 1e6 / sampleRate).round();
}

/// 4th-order Butterworth low-pass at 4.8 kHz plus a notch at the click
/// frequency. Stateful across chunks.
final class ClickBandReject {
  ClickBandReject(int sampleRate)
    : _stages = [
        _Biquad.lowPass(sampleRate, 4800, .5412),
        _Biquad.lowPass(sampleRate, 4800, 1.3066),
        _Biquad.notch(sampleRate, kMetronomeClickHz, 2),
      ];
  final List<_Biquad> _stages;

  void process(Float64List x) {
    for (final s in _stages) {
      s.process(x);
    }
  }
}

final class _Biquad {
  _Biquad(this.b0, this.b1, this.b2, this.a1, this.a2);

  factory _Biquad.lowPass(int rate, double hz, double q) {
    final w = 2 * math.pi * hz / rate, alpha = math.sin(w) / (2 * q);
    final c = math.cos(w), a0 = 1 + alpha;
    return _Biquad(
      (1 - c) / 2 / a0,
      (1 - c) / a0,
      (1 - c) / 2 / a0,
      -2 * c / a0,
      (1 - alpha) / a0,
    );
  }

  factory _Biquad.notch(int rate, double hz, double q) {
    final w = 2 * math.pi * hz / rate, alpha = math.sin(w) / (2 * q);
    final c = math.cos(w), a0 = 1 + alpha;
    return _Biquad(1 / a0, -2 * c / a0, 1 / a0, -2 * c / a0, (1 - alpha) / a0);
  }

  final double b0, b1, b2, a1, a2;
  double _x1 = 0, _x2 = 0, _y1 = 0, _y2 = 0;

  void process(Float64List x) {
    for (var i = 0; i < x.length; i++) {
      final v = x[i];
      final y = b0 * v + b1 * _x1 + b2 * _x2 - a1 * _y1 - a2 * _y2;
      // A ringing filter decays into subnormal numbers, which are tens of
      // times slower to compute with; this far down they are silence.
      final kept = y.abs() < 1e-30 ? 0.0 : y;
      _x2 = _x1;
      _x1 = v;
      _y2 = _y1;
      _y1 = kept;
      x[i] = kept;
    }
  }
}

/// One analysis job, self-contained so it can run in another isolate.
final class NoteJudgeRequest {
  const NoteJudgeRequest({
    required this.samples,
    required this.sampleRate,
    required this.kind,
    required this.expectedIndex,
    required this.searchFrom,
    required this.searchTo,
    required this.analysisMs,
    this.expectedMidi,
    this.roomFloorDb,
    this.playback = false,
    this.incomplete = false,
    this.config = const JudgeConfig(),
  });

  final Float64List samples;
  final int sampleRate;
  final PracticeEventKind kind;
  final int? expectedMidi;

  /// Expected attack sample and the attack search range (sample indices).
  final int expectedIndex, searchFrom, searchTo;
  final int analysisMs;
  final double? roomFloorDb;

  /// App output was audible: never a verdict, always "could not hear".
  final bool playback;

  /// Capture is missing inside the window ([CaptureSlice.incomplete]). The
  /// edge of a hole looks like an attack, so a string that was already
  /// ringing would be marked: never a verdict, always "could not hear".
  final bool incomplete;
  final JudgeConfig config;
}

final class NoteJudgement {
  const NoteJudgement(
    this.mark, {
    this.reason,
    this.attackIndex,
    this.observedMidi,
    this.centsFromExpected,
  });
  final PracticeMark mark;
  final HearingReason? reason;
  final int? attackIndex;
  final int? observedMidi;
  final double? centsFromExpected;
}

/// Where the notes of a window begin. Pitch notes are guitar notes: the
/// trained [NeuralOnsetDetector] says which begin, also slurred and legato
/// ones. Where the [AttackLocator] hears the same start, its place is kept,
/// because the pitch check is tuned to it. Claps and voice are not what the
/// model learned: they keep the [AttackLocator] alone.
///
/// A [sustainedTone] pitch note is the [SustainedOnsetDetector]'s alone: the
/// two others miss most blown notes.
List<int> noteAttacks(
  List<double> samples,
  int sampleRate,
  PracticeEventKind kind, {
  bool sustainedTone = false,
}) {
  if (sustainedTone && kind == PracticeEventKind.pitch) {
    return const SustainedOnsetDetector().attacks(samples, sampleRate);
  }
  final rule = const AttackLocator().attacks(samples, sampleRate);
  if (kind != PracticeEventKind.pitch) return rule;
  final near = (sampleRate * _sameStartMs / 1000).round();
  final found = <int>{};
  for (final n in const NeuralOnsetDetector().attacks(samples, sampleRate)) {
    var best = n;
    var distance = near + 1;
    for (final r in rule) {
      if ((r - n).abs() < distance) {
        best = r;
        distance = (r - n).abs();
      }
    }
    found.add(best);
  }
  return found.toList()..sort();
}

/// Two detectors this close together mean one and the same start.
const int _sameStartMs = 50;

/// The pitch check listens from 60 Hz: B1 (62 Hz) is at that edge and the
/// notes under it are outside, while a bass reaches down to E1 (41 Hz).
///
/// A1 to B1 are searched from 50 Hz, which needs no longer pitch window, so a
/// short note stays as audible as before. (From 60 Hz an A#1 read as a B1.)
/// Under A1 the search starts at 38 Hz, with a window of just over two periods.
const int _edgeNoteMidi = 36, _lowNoteMidi = 33;
const double _edgeNoteMinHz = 50, _lowNoteMinHz = 38;

/// The highest blown note, the soprano recorder's D7, is 2350 Hz.
const double _sustainedMaxHz = 2500;

/// The judgement itself. Rules:
/// - no attack in the window → could not hear (silence is never "correct");
/// - app playback audible → could not hear (low confidence, no verdict);
/// - capture missing inside the window → could not hear (its edge is no attack);
/// - pitch notes go to [GuitarNoteVerifier]; doubt lands on "could not hear";
/// - onset notes (rhythm lines) are "correct" when an attack is in the window;
/// - degree notes (voice, relative pitch) have no engine here → could not hear.
NoteJudgement judgeNote(NoteJudgeRequest r) {
  final c = r.config;
  if (r.playback) {
    return const NoteJudgement(
      PracticeMark.couldNotHear,
      reason: HearingReason.appPlayback,
    );
  }
  if (r.incomplete) {
    // Not `noAttack`: nobody knows whether the learner played.
    return const NoteJudgement(
      PracticeMark.couldNotHear,
      reason: HearingReason.unclear,
    );
  }
  final rate = r.sampleRate;
  final skip = (c.skipAfterOnsetMs * rate / 1000).round();
  final minAnalysis = (math.min(c.minAnalysisMs, r.analysisMs) * rate / 1000)
      .round();
  final attacks = noteAttacks(
    r.samples,
    rate,
    r.kind,
    sustainedTone: c.sustainedTone,
  );
  int? best;
  for (final a in attacks) {
    if (a < r.searchFrom || a > r.searchTo) continue;
    if (r.samples.length - a < skip + minAnalysis) continue;
    if (best == null ||
        (a - r.expectedIndex).abs() < (best - r.expectedIndex).abs()) {
      best = a;
    }
  }
  if (best == null) {
    return const NoteJudgement(
      PracticeMark.couldNotHear,
      reason: HearingReason.noAttack,
    );
  }
  final attack = best;
  if (r.kind == PracticeEventKind.onset) {
    return NoteJudgement(PracticeMark.correct, attackIndex: attack);
  }
  final midi = r.expectedMidi;
  if (r.kind == PracticeEventKind.degree || midi == null) {
    return NoteJudgement(
      PracticeMark.couldNotHear,
      reason: HearingReason.unclear,
      attackIndex: attack,
    );
  }
  const usual = NoteVerifierConfig();
  NoteVerification verify(double minHz) =>
      GuitarNoteVerifier(
        config: NoteVerifierConfig(
          analysisMs: r.analysisMs,
          minAnalysisMs: math.min(c.minAnalysisMs, r.analysisMs),
          minHz: minHz,
          maxHz: c.sustainedTone ? _sustainedMaxHz : usual.maxHz,
        ),
      ).verify(
        r.samples,
        sampleRate: rate,
        expectedMidi: midi,
        onsetIndex: attack,
        roomFloorDb: r.roomFloorDb,
        tuningOffsetCents: c.tuningOffsetCents,
      );
  var v = verify(
    midi < _lowNoteMidi
        ? _lowNoteMinHz
        : midi < _edgeNoteMidi
        ? _edgeNoteMinHz
        : usual.minHz,
  );
  // A low string often sounds mostly in its octave. The search from 60 Hz
  // settles that by the partials of the note itself, and did so for some low
  // notes the longer search leaves open: that one answer still counts.
  if (midi < _edgeNoteMidi && v.verdict == NoteVerdict.couldNotHear) {
    final above = verify(usual.minHz);
    if (above.reason == NoteVerdictReason.octaveResolvedToExpected) v = above;
  }
  switch (v.verdict) {
    case NoteVerdict.correct:
      return NoteJudgement(
        PracticeMark.correct,
        attackIndex: attack,
        observedMidi: v.observedMidi,
        centsFromExpected: v.centsFromExpected,
      );
    case NoteVerdict.differentNote:
      return NoteJudgement(
        PracticeMark.differentNote,
        attackIndex: attack,
        observedMidi: v.observedMidi,
        centsFromExpected: v.centsFromExpected,
      );
    case NoteVerdict.couldNotHear:
      final end = math.min(
        r.samples.length,
        attack + skip + (r.analysisMs * rate / 1000).round(),
      );
      var peak = 0.0;
      for (var i = attack; i < end; i++) {
        peak = math.max(peak, r.samples[i].abs());
      }
      return NoteJudgement(
        PracticeMark.couldNotHear,
        reason: peak >= c.clipPeak
            ? HearingReason.tooLoud
            : v.reason == NoteVerdictReason.tooQuiet
            ? HearingReason.tooQuiet
            : HearingReason.unclear,
        attackIndex: attack,
        observedMidi: v.observedMidi,
      );
  }
}

/// The capture-clock windows of one expected note in flow mode.
final class NoteWindow {
  const NoteWindow({
    required this.expectedUs,
    required this.searchFromUs,
    required this.searchToUs,
    required this.analysisMs,
    required this.readyAtUs,
  });

  final int expectedUs, searchFromUs, searchToUs, analysisMs, readyAtUs;

  /// [prevGapUs]/[nextGapUs]: distance to the neighbouring notes (null = none).
  factory NoteWindow.forNote({
    required int expectedUs,
    required int durationUs,
    int? prevGapUs,
    int? nextGapUs,
    JudgeConfig config = const JudgeConfig(),
  }) {
    int capped(int ms, int? gapUs) {
      final us = ms * 1000;
      if (gapUs == null) return us;
      return math.min(us, (gapUs * config.maxShareOfGap).round());
    }

    final early = capped(config.earlyMs, prevGapUs);
    final late = capped(config.lateMs, nextGapUs);
    // Analysis must stay inside the note: duration minus the attack skip.
    final analysisMs = math.max(
      config.minAnalysisMs,
      math.min(config.analysisMs, durationUs ~/ 1000 - config.skipAfterOnsetMs),
    );
    final readyAt =
        expectedUs +
        late +
        (config.skipAfterOnsetMs + analysisMs + config.marginMs) * 1000;
    return NoteWindow(
      expectedUs: expectedUs,
      searchFromUs: expectedUs - early,
      searchToUs: expectedUs + late,
      analysisMs: analysisMs,
      readyAtUs: readyAt,
    );
  }
}

/// Live hearing state for the always-visible microphone strip and the setup
/// card (`4-rakip-arayuzleri` §6.6 "Duyamadım" rules 1–3).
enum MicStripState { silent, hearing, unclear }

final class HearingMonitor {
  HearingMonitor({
    this.unclearHoldUs = 1500000,
    this.setupCardSnoozeUs = 5 * 60 * 1000000,
  });

  /// O2-116 S14, the roadmap's rule: after two unclear results the app offers
  /// another way instead of asking for the same note again.
  static const int unclearForAnotherWay = 2;

  /// Notes in a row with no result at all, silence included. Silence alone is
  /// not unclear: the learner may simply not have started.
  static const int silentForSetupCard = 3;

  final int unclearHoldUs, setupCardSnoozeUs;
  double? roomFloorDb;
  double levelDb = -160;
  int? _unclearAtUs;
  int _consecutiveUnheard = 0;

  /// Unclear results since the last clear one. Silence ([HearingReason.noAttack])
  /// is neither: it does not count and does not start the count anew.
  int _unclearSinceClear = 0;
  int _judged = 0, _unheard = 0;
  int? _snoozedUntilUs;
  bool _cardDue = false;

  bool get setupCardDue => _cardDue;
  int get consecutiveUnheard => _consecutiveUnheard;

  /// Loudest filtered level since the room floor was known (OST-078); null
  /// before. Only the hint reads it (with [roomFloorDb]); it never changes a
  /// mark. A learner who has not started playing yet also keeps it low, so it is
  /// never read as "no sound" (O2-116 S14).
  double? peakLevelDb;

  /// Loudest block of the run, and of its lines without the count-ins (dBFS).
  /// The hint during the run and the result ([HeardCause]) read the same.
  double? loudestDb, loudestInLineDb;

  final List<HearingObservation> _recent = [];

  /// The last [kHintWindow] unheard notes with their reasons (never
  /// `skipped`), oldest first; emptied when the card is dismissed.
  List<HearingObservation> get recentUnheard => List.unmodifiable(_recent);

  /// Level of the filtered input in dBFS.
  void observeLevel(double db) {
    levelDb = db;
    final peak = peakLevelDb;
    if (roomFloorDb != null && (peak == null || db > peak)) peakLevelDb = db;
  }

  /// Floor from the count-in (median chunk level).
  static double floorOf(List<double> levels) {
    if (levels.isEmpty) return -70;
    final s = List<double>.of(levels)..sort();
    return s[s.length ~/ 2];
  }

  MicStripState state(int nowUs) {
    final floor = roomFloorDb ?? -60;
    if (levelDb < floor + 6) return MicStripState.silent;
    final u = _unclearAtUs;
    if (u != null && nowUs - u <= unclearHoldUs) return MicStripState.unclear;
    return MicStripState.hearing;
  }

  /// 0..1 bar height for the strip (−80 dBFS … −20 dBFS).
  double get meter => ((levelDb + 80) / 60).clamp(0.0, 1.0);

  /// [short]: the note is short or closely spaced (OST-078; only feeds the
  /// hint, never the card trigger).
  void observe(NoteJudgement j, int nowUs, {bool short = false}) {
    if (j.mark == PracticeMark.pending) return;
    if (j.mark == PracticeMark.couldNotHear) {
      if (j.reason == HearingReason.unclear ||
          j.reason == HearingReason.tooLoud) {
        _unclearAtUs = nowUs;
      }
      if (j.reason == HearingReason.skipped) return;
      _recent.add(
        HearingObservation(j.reason ?? HearingReason.unclear, short: short),
      );
      if (_recent.length > kHintWindow) _recent.removeAt(0);
      _consecutiveUnheard++;
      if (j.reason != HearingReason.noAttack) _unclearSinceClear++;
      _unheard++;
    } else {
      _consecutiveUnheard = _unclearSinceClear = 0;
    }
    _judged++;
    final snoozed = _snoozedUntilUs != null && nowUs < _snoozedUntilUs!;
    if (!snoozed &&
        (_unclearSinceClear >= unclearForAnotherWay ||
            _consecutiveUnheard >= silentForSetupCard ||
            (_judged >= 8 && _unheard / _judged > .25))) {
      _cardDue = true;
    }
  }

  void dismissSetupCard(int nowUs) {
    _cardDue = false;
    _recent.clear();
    _consecutiveUnheard = _unclearSinceClear = 0;
    _snoozedUntilUs = nowUs + setupCardSnoozeUs;
  }
}

/// "Wait for me" timers (§6.6 rule 2): hint after 4 s, Skip/Listen after 8 s.
enum WaitStage { listening, hint, actions }

WaitStage waitStageOf(int waitedUs) => waitedUs >= 8000000
    ? WaitStage.actions
    : waitedUs >= 4000000
    ? WaitStage.hint
    : WaitStage.listening;
