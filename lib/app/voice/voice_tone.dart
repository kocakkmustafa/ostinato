import 'dart:math' as math;
import 'dart:typed_data';

import '../practice/loop/metronome.dart';

/// The sample sound of the voice course (O2-155): a soft, voice-like tone made
/// by this code. No recording of a person is used, copied or imitated.
typedef VoiceTone = ({double at, double midi, double seconds});

enum VoiceTimbre {
  /// The soft, voice-like tone of the sample.
  voice,

  /// A plain, even tone without sway: the second sound and half of the drills.
  plain,
}

/// One tone of a mix: [gain] is relative to the others (O2-158).
typedef VoicePart = ({
  double at,
  double midi,
  double seconds,
  double gain,
  VoiceTimbre timbre,
});

/// Mono PCM, peak at most .6, the same for the same input. Harmonics are
/// shaped by two broad "oo"/"ah" resonances; the pitch sways a little, and
/// neighbouring notes do not click.
Float32List renderVoiceTones(
  List<VoiceTone> tones, {
  required int sampleRate,
}) => renderVoiceMix(voiceParts(tones), sampleRate: sampleRate);

List<VoicePart> voiceParts(List<VoiceTone> tones) => [
  for (final t in tones)
    (
      at: t.at,
      midi: t.midi,
      seconds: t.seconds,
      gain: 1,
      timbre: VoiceTimbre.voice,
    ),
];

/// A click every [beat] seconds from the first sample until [until]; the first
/// of [perBar] is louder.
typedef VoiceClicks = ({double beat, int perBar, double until});

/// The same for tones of different loudness and timbre.
Float32List renderVoiceMix(
  List<VoicePart> parts, {
  required int sampleRate,
  VoiceClicks? clicks,
}) {
  if (sampleRate != 44100 && sampleRate != 48000) {
    throw ArgumentError.value(sampleRate, 'sampleRate');
  }
  if (parts.isEmpty) throw ArgumentError('A sound needs notes');
  var end = 0.0;
  for (final t in parts) {
    if (t.at < 0 ||
        t.seconds <= 0 ||
        t.midi < 24 ||
        t.midi > 96 ||
        t.gain <= 0 ||
        t.gain > 1) {
      throw ArgumentError('Not a sung note');
    }
    end = math.max(end, t.at + t.seconds);
  }
  final out = Float32List(((end + .25) * sampleRate).ceil());
  for (final t in parts) {
    _add(out, t, sampleRate);
  }
  var peak = 0.0;
  for (final v in out) {
    peak = math.max(peak, v.abs());
  }
  final scale = peak == 0 ? 0.0 : .6 / peak;
  for (var i = 0; i < out.length; i++) {
    out[i] *= scale;
  }
  if (clicks != null) {
    final shapes = MetronomeClicks.forSampleRate(sampleRate);
    for (var n = 0; n * clicks.beat < clicks.until - 1e-6; n++) {
      final shape = n % clicks.perBar == 0 ? shapes.accent : shapes.beat;
      final at = (n * clicks.beat * sampleRate).round();
      for (var i = 0; i < shape.length && at + i < out.length; i++) {
        // Under the tones: a quarter of full scale at most.
        out[at + i] += .3 * shape[i];
      }
    }
  }
  return out;
}

double _resonance(double hz) {
  double near(double centre, double width) =>
      math.exp(-math.pow((hz - centre) / width, 2).toDouble());
  return .25 + near(450, 260) + .5 * near(950, 320) + .12 * near(2600, 500);
}

void _add(Float32List out, VoicePart t, int rate) {
  final n = (t.seconds * rate).round();
  final start = (t.at * rate).round();
  final f0 = 440 * math.pow(2, (t.midi - 69) / 12).toDouble();
  final attack = math.min(n ~/ 3, (.06 * rate).round());
  final release = math.min(n ~/ 3, (.09 * rate).round());
  final voice = t.timbre == VoiceTimbre.voice;
  final amps = <double>[
    if (voice)
      for (var k = 1; k <= 14 && k * f0 < 5000; k++)
        _resonance(k * f0) / math.pow(k, 1.1)
    else ...[1, .25, .08],
  ];
  // Every tone has the same energy before its gain: only the gain says which
  // one is louder, not its timbre or its height.
  final level =
      t.gain / math.sqrt(amps.fold<double>(0, (sum, a) => sum + a * a));
  var phase = 0.0;
  for (var i = 0; i < n && start + i < out.length; i++) {
    final s = i / rate;
    // About 12 cents, coming in after a third of a second.
    final sway = voice
        ? .007 * math.sin(2 * math.pi * 5.2 * s) * (s / .35).clamp(0, 1)
        : 0.0;
    phase += 2 * math.pi * f0 * (1 + sway) / rate;
    var v = 0.0;
    for (var k = 0; k < amps.length; k++) {
      v += amps[k] * math.sin((k + 1) * phase);
    }
    final env = math
        .min(1, math.min((i + 1) / attack, (n - i) / release))
        .toDouble();
    out[start + i] += level * v * env * env * (3 - 2 * env);
  }
}
