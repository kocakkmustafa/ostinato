import 'dart:math' as math;

import 'package:ostinato_audio/ostinato_audio.dart';

import '../tuner/tuner_analysis.dart';

/// O2-164: how far a whole piano is from A4 = 440 Hz, pure Dart.
///
/// The limits were written before the first measurement and stay as they are
/// (`docs/piano/TUNING-CHECK-LIMITS.md`).
const List<int> kPianoTuningKeys = [69, 60, 48]; // A4, C4, C3
const double kPianoSteadyCents = 3;
const double kPianoKeysAgreeCents = 20;
const double kPianoMaxOffsetCents = 40;

/// The tuner engine for the middle of a piano. Its strings are stiffer than a
/// guitar's, so the overtones start further from whole multiples.
const PreciseTunerProfile kPianoTunerProfile = PreciseTunerProfile(
  name: 'piano',
  minHz: 60,
  maxHz: 1400,
  readingWindowMs: 400,
  // To the end of the buffer: the second look has always heard more.
  maxSegmentMs: 2800,
  defaultB: 4e-4,
  maxB: 2e-3,
);

/// Three seconds of sound. A look counts only while the start of the key is in
/// here, and two are needed: a phone that manages one look in 0.7 s still gets
/// both.
final int kPianoTuningBufferMs = tunerBufferMs(
  kPianoTunerProfile,
  pluckRoomMs: 2000,
);

/// The one value kept on the phone, inside the setup profile.
final class PianoTuning {
  const PianoTuning({
    required this.cents,
    required this.keyCents,
    required this.measuredAt,
  });

  final double cents;

  /// The three keys it was made from, in the order of [kPianoTuningKeys].
  final List<double> keyCents;
  final DateTime measuredAt;

  /// Whole cents, the precision that is shown.
  int get shownCents => cents.round();

  Map<String, Object?> toJson() => {
    'cents': cents,
    'keyCents': keyCents,
    'measuredAt': measuredAt.toUtc().toIso8601String(),
  };

  /// Null for anything this app would not have kept: then the offset is
  /// unknown and lessons use standard pitch.
  static PianoTuning? tryParse(Object? json) {
    if (json case {
      'keyCents': final List<Object?> keys,
      'measuredAt': final String at,
    } when keys.every((k) => k is num && k.isFinite)) {
      final measuredAt = DateTime.tryParse(at);
      if (measuredAt == null) return null;
      final made = combinePianoTuning([
        for (final k in keys) (k! as num).toDouble(),
      ], at: measuredAt);
      if (made is PianoTuningKept) return made.tuning;
    }
    return null;
  }
}

sealed class PianoTuningResult {
  const PianoTuningResult();
}

final class PianoTuningKept extends PianoTuningResult {
  const PianoTuningKept(this.tuning);
  final PianoTuning tuning;
}

/// The keys differ too much from each other for one offset.
final class PianoTuningUneven extends PianoTuningResult {
  const PianoTuningUneven();
}

/// So far off that the nearest key is not certain.
final class PianoTuningTooFar extends PianoTuningResult {
  const PianoTuningTooFar();
}

PianoTuningResult? combinePianoTuning(
  List<double> keyCents, {
  required DateTime at,
}) {
  if (keyCents.length != kPianoTuningKeys.length) return null;
  final sorted = [...keyCents]..sort();
  if (sorted.last - sorted.first > kPianoKeysAgreeCents) {
    return const PianoTuningUneven();
  }
  final middle = sorted[sorted.length ~/ 2];
  if (middle.abs() > kPianoMaxOffsetCents) return const PianoTuningTooFar();
  return PianoTuningKept(
    PianoTuning(
      cents: middle,
      keyCents: List.unmodifiable(keyCents),
      measuredAt: at.toUtc(),
    ),
  );
}

/// What one look at the sound did to the check.
enum PianoTuningStep {
  /// No attack, or too little sound: keep waiting.
  waiting,

  /// Something sounds, but not steadily enough for a number.
  unsure,

  /// Another key than the asked one.
  otherKey,

  /// First steady reading of the asked key; one more is needed.
  steadying,
  accepted,
}

/// The three keys, one after the other.
final class PianoTuningRun {
  PianoTuningRun({this.keys = kPianoTuningKeys});

  final List<int> keys;
  final List<double> _kept = [];
  double? _last;

  List<double> get keyCents => List.unmodifiable(_kept);
  bool get complete => _kept.length == keys.length;

  /// The key asked for now; null when all were read.
  int? get key => complete ? null : keys[_kept.length];

  PianoTuningStep add(TunerAnalysis analysis) {
    final asked = key;
    if (asked == null) return PianoTuningStep.waiting;
    final reading = analysis.reading;
    if (reading == null) {
      _last = null;
      return switch (analysis.refusal) {
        TunerRefusal.insufficientSamples ||
        TunerRefusal.tooQuiet => PianoTuningStep.waiting,
        _ => PianoTuningStep.unsure,
      };
    }
    final midi = 69 + 12 * math.log(reading.f0Hz / 440) / math.ln2;
    if (!reading.confident || midi.round() != asked) {
      _last = null;
      // The key just read may still be ringing, its attack long gone.
      if (_kept.isNotEmpty && midi.round() == keys[_kept.length - 1]) {
        return PianoTuningStep.waiting;
      }
      return reading.confident
          ? PianoTuningStep.otherKey
          : PianoTuningStep.unsure;
    }
    final cents = (midi - asked) * 100;
    final before = _last;
    if (before == null || (cents - before).abs() > kPianoSteadyCents) {
      _last = cents;
      return PianoTuningStep.steadying;
    }
    _kept.add((cents + before) / 2);
    _last = null;
    return PianoTuningStep.accepted;
  }
}
