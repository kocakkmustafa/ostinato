import 'dart:math' as math;
import 'dart:typed_data';

/// The sample sound of the voice course (O2-155): a soft, voice-like tone made
/// by this code. No recording of a person is used, copied or imitated.
typedef VoiceTone = ({double at, double midi, double seconds});

/// Mono PCM, peak at most .6, the same for the same input. Harmonics are
/// shaped by two broad "oo"/"ah" resonances; the pitch sways a little, and
/// neighbouring notes do not click.
Float32List renderVoiceTones(List<VoiceTone> tones, {required int sampleRate}) {
  if (sampleRate != 44100 && sampleRate != 48000) {
    throw ArgumentError.value(sampleRate, 'sampleRate');
  }
  if (tones.isEmpty) throw ArgumentError('A sound needs notes');
  var end = 0.0;
  for (final t in tones) {
    if (t.at < 0 || t.seconds <= 0 || t.midi < 24 || t.midi > 96) {
      throw ArgumentError('Not a sung note');
    }
    end = math.max(end, t.at + t.seconds);
  }
  final out = Float32List(((end + .25) * sampleRate).ceil());
  for (final t in tones) {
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
  return out;
}

double _resonance(double hz) {
  double near(double centre, double width) =>
      math.exp(-math.pow((hz - centre) / width, 2).toDouble());
  return .25 + near(450, 260) + .5 * near(950, 320) + .12 * near(2600, 500);
}

void _add(Float32List out, VoiceTone t, int rate) {
  final n = (t.seconds * rate).round();
  final start = (t.at * rate).round();
  final f0 = 440 * math.pow(2, (t.midi - 69) / 12).toDouble();
  final attack = math.min(n ~/ 3, (.06 * rate).round());
  final release = math.min(n ~/ 3, (.09 * rate).round());
  final amps = <double>[];
  for (var k = 1; k <= 14 && k * f0 < 5000; k++) {
    amps.add(_resonance(k * f0) / math.pow(k, 1.1));
  }
  var phase = 0.0;
  for (var i = 0; i < n && start + i < out.length; i++) {
    final s = i / rate;
    // About 12 cents, coming in after a third of a second.
    final sway = .007 * math.sin(2 * math.pi * 5.2 * s) * (s / .35).clamp(0, 1);
    phase += 2 * math.pi * f0 * (1 + sway) / rate;
    var v = 0.0;
    for (var k = 0; k < amps.length; k++) {
      v += amps[k] * math.sin((k + 1) * phase);
    }
    final env = math
        .min(1, math.min((i + 1) / attack, (n - i) / release))
        .toDouble();
    out[start + i] += v * env * env * (3 - 2 * env);
  }
}
