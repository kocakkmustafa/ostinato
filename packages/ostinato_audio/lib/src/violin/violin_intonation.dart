import 'dart:math' as math;

import 'violin_pitch_track.dart';

/// Why a note has, or has not, a reading in cents.
enum ViolinIntonationReason {
  heard,

  /// Quieter than the floor: nothing to judge.
  tooQuiet,

  /// Too few frames with a clear period.
  unclear,

  /// A clear pitch, but not near the asked note.
  otherNote,

  /// The pitch did not settle (a slide, or very wide movement).
  unsteady,
}

/// How far a note sat from the asked pitch. It is a measurement, not a verdict:
/// how many cents count as in tune is the lesson's decision.
final class ViolinIntonation {
  const ViolinIntonation._(this.reason, this.cents, this.spreadCents);

  final ViolinIntonationReason reason;

  /// Positive is sharp. `null` unless [reason] is `heard` or `otherNote`
  /// (then it is the distance to the asked note).
  final double? cents;

  /// Width of the middle half of the readings; vibrato widens it.
  final double? spreadCents;
}

/// Reads the intonation of one held note from its frames.
final class ViolinIntonationMeter {
  const ViolinIntonationMeter({
    this.minPeriodicity = 0.85,
    this.aboveRoomDb = 8,
    this.minSteadyUs = 150000,
    this.edgeSkipUs = 60000,
    this.maxOffNoteCents = 70,
    this.maxSpreadCents = 60,
  });

  final double minPeriodicity;

  /// How far over the room a frame has to be to count.
  final double aboveRoomDb;

  /// Shortest usable sound. A vibrato cycle is about 170 ms; below that the
  /// centre of the vibrato is not known.
  final int minSteadyUs;

  /// Left out after the start and before the end: bow attack and release.
  final int edgeSkipUs;
  final double maxOffNoteCents;
  final double maxSpreadCents;

  ViolinIntonation measure(
    List<ViolinFrame> frames, {
    required int targetMidi,
    required int fromUs,
    required int toUs,
    double a4Hz = 440,
    double roomFloorDb = -70,
  }) {
    final window = [
      for (final f in frames)
        if (f.tUs >= fromUs + edgeSkipUs && f.tUs <= toUs - edgeSkipUs) f
    ];
    if (window.length < 2) {
      return const ViolinIntonation._(
          ViolinIntonationReason.unclear, null, null);
    }
    final loud = [
      for (final f in window)
        if (f.rmsDb >= roomFloorDb + aboveRoomDb) f
    ];
    if (loud.length * 2 < window.length) {
      return const ViolinIntonation._(
          ViolinIntonationReason.tooQuiet, null, null);
    }
    final cents = [
      for (final f in loud)
        if (f.hz != null && f.periodicity >= minPeriodicity)
          100 * (violinMidi(f.hz!, a4Hz: a4Hz) - targetMidi)
    ]..sort();
    final stepUs = window[1].tUs - window[0].tUs;
    // Half of the loud frames have to agree that there is a pitch.
    if (cents.length * stepUs < minSteadyUs || cents.length * 2 < loud.length) {
      return const ViolinIntonation._(
          ViolinIntonationReason.unclear, null, null);
    }
    final spread = cents[cents.length * 3 ~/ 4] - cents[cents.length ~/ 4];
    // Mean without the outer tenths: over whole vibrato cycles it is the centre
    // of the vibrato, which a median of a sine is not sure to be.
    final cut = cents.length ~/ 10;
    var sum = 0.0;
    for (var i = cut; i < cents.length - cut; i++) {
      sum += cents[i];
    }
    final mean = sum / math.max(1, cents.length - 2 * cut);
    if (spread > maxSpreadCents) {
      return ViolinIntonation._(ViolinIntonationReason.unsteady, null, spread);
    }
    if (mean.abs() > maxOffNoteCents) {
      return ViolinIntonation._(ViolinIntonationReason.otherNote, mean, spread);
    }
    return ViolinIntonation._(ViolinIntonationReason.heard, mean, spread);
  }
}
