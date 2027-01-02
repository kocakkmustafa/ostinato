// Made-up sound with exact truth, and the phone path it is sent through.
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ostinato_audio/ostinato_audio.dart';

const sampleRate = 44100;

/// Quiet before a note, so that the judge has a room floor and an attack.
const preRollSeconds = 0.5;

double midiHz(num midi) => 440 * math.pow(2, (midi - 69) / 12).toDouble();

enum Instrument {
  // Written as sounding pitch. Ukulele: re-entrant g4 c4 e4 a4 up to fret 12.
  ukulele('ukulele', 60, 81),
  bass('electric bass', 28, 55),
  flute('flute', 60, 96),
  recorder('soprano recorder', 72, 98);

  const Instrument(this.label, this.lowMidi, this.highMidi);

  final String label;
  final int lowMidi, highMidi;

  bool get plucked => this == ukulele || this == bass;

  List<int> get notes => [for (var m = lowMidi; m <= highMidi; m++) m];
}

/// One note of [seconds], peak 0.5, starting at sample 0.
List<double> madeUpNote(
  Instrument instrument,
  int midi,
  double seconds, {
  int seed = 1,
}) {
  final hz = midiHz(midi);
  switch (instrument) {
    case Instrument.ukulele:
    case Instrument.bass:
      final low = instrument == Instrument.bass;
      return _fadeOut(
        SyntheticString.pluck(
          f0Hz: hz,
          sampleRate: sampleRate,
          seconds: seconds,
          inharmonicityB: low ? 1e-4 : 5e-5,
          pluckPosition: low ? .2 : .27,
          fundamentalDecaySeconds: low ? 2.5 : .8,
          maxPartialHz: low ? 4000 : 8000,
          seed: seed,
        ),
      );
    case Instrument.flute:
    case Instrument.recorder:
      final flute = instrument == Instrument.flute;
      final tone = SyntheticTone.harmonic(
        f0Hz: hz,
        sampleRate: sampleRate,
        seconds: seconds,
        partials: flute
            ? const [1.0, .35, .15, .08, .03]
            : const [1.0, .08, .12, .03],
        attackSeconds: flute ? .06 : .03,
        vibratoHz: flute ? 5 : 0,
        vibratoCents: flute ? 12 : 0,
        noiseAmplitude: flute ? .02 : .01,
        seed: seed,
      );
      return _fadeOut([for (final v in tone) v * .5]);
  }
}

List<double> _fadeOut(List<double> x) {
  final n = math.min(x.length, (sampleRate * .03).round());
  final out = List<double>.of(x);
  for (var i = 0; i < n; i++) {
    out[out.length - 1 - i] *= i / n;
  }
  return out;
}

/// Wind notes joined without a new attack: one unbroken breath.
List<double> slurred(Instrument instrument, List<int> midis, double each) {
  final weights = instrument == Instrument.flute
      ? const [1.0, .35, .15, .08, .03]
      : const [1.0, .08, .12, .03];
  final total = weights.reduce((a, b) => a + b);
  final n = (each * sampleRate).round();
  final out = <double>[];
  var phase = 0.0;
  for (final midi in midis) {
    final step = 2 * math.pi * midiHz(midi) / sampleRate;
    for (var i = 0; i < n; i++) {
      phase += step;
      var s = 0.0;
      for (var k = 0; k < weights.length; k++) {
        s += weights[k] * math.sin((k + 1) * phase);
      }
      final rise = math.min(1.0, out.length / (.04 * sampleRate));
      out.add(.5 * rise * s / total);
    }
  }
  return _fadeOut(out);
}

enum Condition { clean, phone }

/// `clean` is close to a studio take. `phone` adds a low cut and pink noise.
/// Both are made up here; neither is a model of a real device.
Float64List hear(List<double> x, Condition condition, {int seed = 1}) =>
    PhoneChannel.apply(
      x,
      sampleRate,
      condition == Condition.clean
          ? const PhoneChannelConfig(noise: ChannelNoise.white, snrDb: 55)
          : const PhoneChannelConfig(
              name: 'phone',
              noise: ChannelNoise.pink,
              snrDb: 25,
              lowCutHz: 100,
            ),
      seed: seed,
    );

double rmsDbOf(List<double> x, int start, int end) {
  var e = 0.0;
  for (var i = start; i < end; i++) {
    e += x[i] * x[i];
  }
  final rms = math.sqrt(e / math.max(1, end - start));
  return 20 * math.log(math.max(rms, 1e-9)) / math.ln10;
}
