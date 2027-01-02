// Hand claps, knocks and hand drum hits (recorded and made up), room noise.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import '../../tool/audio_fixture_io.dart';

const rate = 48000;

/// One hit: peak 1, [attack] = first sample that reaches a tenth of the peak.
final class Hit {
  Hit(List<double> x) : samples = _normalised(x), attack = _attackOf(x);
  final Float64List samples;
  final int attack;

  static Float64List _normalised(List<double> x) {
    final peak = x.fold<double>(0, (m, v) => math.max(m, v.abs()));
    return Float64List.fromList([for (final v in x) v / peak]);
  }

  static int _attackOf(List<double> x) {
    final peak = x.fold<double>(0, (m, v) => math.max(m, v.abs()));
    return x.indexWhere((v) => v.abs() >= peak / 10);
  }
}

double gain(num db) => math.pow(10, db / 20).toDouble();

/// Linear interpolation to [rate]. What it adds above the source band lies
/// above the 4.8 kHz low-pass the app puts in front of its onset search.
List<double> resample(List<double> x, int from) {
  final n = x.length * rate ~/ from;
  return List<double>.generate(n, (i) {
    final at = i * from / rate, a = at.floor();
    final b = math.min(a + 1, x.length - 1);
    return x[a] + (x[b] - x[a]) * (at - a);
  });
}

Hit readHit(String path) {
  final wav = PcmWav.readFile(path);
  return Hit(resample(wav.toMono(), wav.sampleRate));
}

List<Map<String, Object?>> soundRecord() => [
  for (final s
      in (jsonDecode(File('tools/clap_measure/sounds.json').readAsStringSync())
              as Map)['sounds']
          as List)
    (s as Map).cast<String, Object?>(),
];

List<Hit> recorded(String folder, String kind) => [
  for (final s in soundRecord())
    if (s['kind'] == kind) readHit('$folder/${s['id']}.wav'),
];

/// Made-up hits with an exact start: a noise burst (clap), a short knock and a
/// low hand drum stroke. Twelve of each.
List<Hit> madeUp(String kind) => [
  for (var seed = 0; seed < 12; seed++) _madeUp(kind, math.Random(seed + 1)),
];

Hit _madeUp(String kind, math.Random rng) {
  final (hz, decay, noise, seconds) = switch (kind) {
    'clap' => (0.0, .012 + rng.nextDouble() * .02, 1.0, .15),
    'table' => (300 + rng.nextDouble() * 900, .008, .25, .1),
    _ => (90 + rng.nextDouble() * 220, .06 + rng.nextDouble() * .1, .08, .4),
  };
  final rise = rate ~/ 500;
  return Hit(
    List<double>.generate((seconds * rate).round(), (i) {
      final env = i < rise ? i / rise : math.exp(-(i - rise) / (rate * decay));
      final tone = hz == 0 ? 0.0 : math.sin(2 * math.pi * hz * i / rate);
      return env * (tone + noise * (rng.nextDouble() * 2 - 1));
    }),
  );
}

/// Pink noise with an RMS level of [db] dBFS.
Float64List roomNoise(int length, num db, {int seed = 5}) {
  final rng = math.Random(seed);
  final out = Float64List(length);
  var b0 = 0.0, b1 = 0.0, b2 = 0.0, energy = 0.0;
  for (var i = 0; i < length; i++) {
    final white = rng.nextDouble() * 2 - 1;
    b0 = .99765 * b0 + white * .0990460;
    b1 = .96300 * b1 + white * .2965164;
    b2 = .57000 * b2 + white * 1.0526913;
    out[i] = b0 + b1 + b2 + white * .1848;
    energy += out[i] * out[i];
  }
  final scale = gain(db) / math.sqrt(energy / length);
  for (var i = 0; i < length; i++) {
    out[i] *= scale;
  }
  return out;
}
