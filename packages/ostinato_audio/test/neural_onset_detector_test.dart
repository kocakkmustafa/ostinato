import 'dart:math' as math;

import 'package:ostinato_audio/ostinato_audio.dart';
import 'package:test/test.dart';

/// Plucked-string-like notes: six falling harmonics with a quick decay.
List<double> _plucks(int rate, List<(double, double)> notes, double seconds) {
  final x = List<double>.filled((seconds * rate).round(), 0);
  for (final (start, hz) in notes) {
    final from = (start * rate).round();
    for (var i = from; i < x.length; i++) {
      final t = (i - from) / rate;
      var v = 0.0;
      for (var h = 1; h <= 6; h++) {
        v += math.sin(2 * math.pi * hz * h * t) * math.exp(-t * (1.5 + h)) / h;
      }
      x[i] += 0.25 * v * math.min(1, t / 0.004);
    }
  }
  return x;
}

void main() {
  const detector = NeuralOnsetDetector();
  const notes = [(0.5, 196.0), (1.1, 246.9), (1.7, 329.6), (2.3, 220.0)];

  for (final rate in [44100, 48000]) {
    test('finds each plucked note within 50 ms at $rate Hz', () {
      final found = detector.attacks(_plucks(rate, notes, 3), rate);
      expect(found, hasLength(notes.length));
      for (var i = 0; i < notes.length; i++) {
        expect(found[i] / rate, closeTo(notes[i].$1, 0.05));
      }
    });
  }

  test('hears nothing in silence, in an empty buffer or in broken audio', () {
    expect(detector.attacks(List<double>.filled(44100, 0), 44100), isEmpty);
    expect(detector.attacks(const [], 44100), isEmpty);
    expect(detector.attacks(List<double>.filled(4410, double.nan), 44100),
        isEmpty);
    expect(() => detector.attacks(List<double>.filled(100, 0.5), 0),
        throwsArgumentError);
  });

  test('a note that is cut off is one beginning, not two', () {
    for (final rate in [44100, 48000]) {
      final x = List<double>.filled(2 * rate, 0);
      for (var i = rate ~/ 2; i < rate * 6 ~/ 5; i++) {
        final t = (i - rate ~/ 2) / rate;
        x[i] = 0.25 * math.sin(2 * math.pi * 196 * t) * math.exp(-t);
      }
      final found = detector.attacks(x, rate);
      expect(found, hasLength(1));
      expect(found.single / rate, closeTo(0.5, 0.05));
    }
  });

  test('every index stands inside the buffer', () {
    for (final length in [1, 100, 2029, 4410, 44101]) {
      final x = _plucks(44100, const [(0.0, 196)], length / 44100);
      for (final i in detector.attacks(x, 44100)) {
        expect(i, inInclusiveRange(0, x.length - 1));
      }
    }
  });
}
