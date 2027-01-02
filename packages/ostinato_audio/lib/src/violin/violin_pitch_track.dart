import 'dart:math' as math;

import '../pitch/yin.dart';

/// Equal-tempered frequency of [midi] for the tuning note [a4Hz].
double violinHz(int midi, {double a4Hz = 440}) =>
    a4Hz * math.pow(2, (midi - 69) / 12).toDouble();

/// Pitch of [hz] as a fractional MIDI number (69 = A4 at [a4Hz]).
double violinMidi(double hz, {double a4Hz = 440}) =>
    69 + 12 * math.log(hz / a4Hz) / math.ln2;

/// One analysis step of a recording.
final class ViolinFrame {
  const ViolinFrame({
    required this.tUs,
    required this.hz,
    required this.periodicity,
    required this.rmsDb,
  });

  /// Middle of the analysed window, on the clock of the recording.
  final int tUs;

  /// `null` when no period was found.
  final double? hz;

  /// 0..1, the estimator's own certainty.
  final double periodicity;

  /// Level of the window in dBFS.
  final double rmsDb;
}

/// Pitch over time, one violin alone.
///
/// The window is short (32 ms, six periods of the open G string) so that a
/// finger change is not smeared into a slide.
final class ViolinPitchTracker {
  const ViolinPitchTracker({
    this.windowMs = 32,
    this.hopMs = 8,
    this.minHz = 180,
    this.maxHz = 2800,
    this.threshold = 0.15,
  });

  final double windowMs;
  final double hopMs;

  /// The open G string is 196 Hz; the margin keeps a low tuned string.
  final double minHz;
  final double maxHz;
  final double threshold;

  List<ViolinFrame> track(List<double> samples,
      {required int sampleRate, int tStartUs = 0}) {
    if (sampleRate <= 0) {
      throw ArgumentError.value(sampleRate, 'sampleRate', 'must be positive');
    }
    final size = (windowMs * sampleRate / 1000).round();
    final hop = math.max(1, (hopMs * sampleRate / 1000).round());
    final yin = YinPitchSource(
        minHz: minHz, maxHz: maxHz, threshold: threshold, deeperMultiple: true);
    final frames = <ViolinFrame>[];
    for (var start = 0; start + size <= samples.length; start += hop) {
      final reading = yin.analyze(samples.sublist(start, start + size),
          sampleRate: sampleRate, tStartUs: 0);
      frames.add(ViolinFrame(
        tUs: tStartUs + ((start + size / 2) * 1000000 / sampleRate).round(),
        hz: reading.f0Hz,
        periodicity: reading.periodicity,
        rmsDb: reading.rmsDb,
      ));
    }
    return frames;
  }
}
