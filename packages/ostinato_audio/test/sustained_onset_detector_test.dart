import 'dart:math' as math;

import 'package:test/test.dart';
import 'package:ostinato_audio/ostinato_audio.dart';

const _rate = 44100;

/// One breath over [hz]: a slow rise, then each pitch for half a second with no
/// new attack. [dipAt] seconds: the level falls and returns (a tongue).
List<double> _blown(List<double> hz, {List<double> dipAt = const []}) {
  const lead = _rate ~/ 2, each = _rate ~/ 2;
  final out = List<double>.filled(lead, 0, growable: true);
  var phase = 0.0;
  for (var n = 0; n < hz.length * each; n++) {
    phase += 2 * math.pi * hz[n ~/ each] / _rate;
    var gain = math.min(1.0, n / (.12 * _rate));
    for (final s in dipAt) {
      final off = (n / _rate - s).abs();
      if (off < .04) gain *= .1 + .9 * off / .04;
    }
    out.add(.4 * gain * (math.sin(phase) + .2 * math.sin(2 * phase)));
  }
  return out;
}

void main() {
  const detector = SustainedOnsetDetector();

  /// Beginnings in seconds after the first sound.
  List<double> found(List<double> x) => [
        for (final i in detector.attacks(x, _rate)) (i - _rate ~/ 2) / _rate,
      ];

  void expectAt(List<double> got, List<double> want) {
    expect(got.length, want.length, reason: '$got');
    for (var i = 0; i < want.length; i++) {
      expect(got[i], closeTo(want[i], .06), reason: '$got');
    }
  }

  test('a slowly rising note begins once, near its first sound', () {
    expectAt(found(_blown([523.25, 523.25, 523.25])), [0]);
  });

  test('a slur to another pitch is a new beginning', () {
    expectAt(found(_blown([523.25, 587.33, 523.25])), [0, .5, 1]);
  });

  test('the same note tongued again is a new beginning', () {
    expectAt(found(_blown([880, 880, 880], dipAt: [.5, 1])), [0, .5, 1]);
  });

  test('the top of a soprano recorder is heard', () {
    expectAt(found(_blown([2349.3])), [0]);
  });

  test('silence, noise and a knock give no beginning', () {
    final rng = math.Random(1);
    expect(detector.attacks(List.filled(_rate, 0), _rate), isEmpty);
    expect(
        detector.attacks(
            [for (var i = 0; i < _rate; i++) (rng.nextDouble() - .5) * .3],
            _rate),
        isEmpty);
    expect(
        detector.attacks([
          for (var i = 0; i < _rate; i++)
            i > 20000 && i < 20600 ? (rng.nextDouble() - .5) * .9 : 0
        ], _rate),
        isEmpty);
    expect(detector.attacks(List.filled(100, .5), _rate), isEmpty);
    expect(detector.attacks(List.filled(_rate, double.nan), _rate), isEmpty);
  });

  test('a rate without a time grid is a fault of the caller', () {
    expect(() => detector.attacks(const [0, 0], 10), throwsArgumentError);
  });
}
