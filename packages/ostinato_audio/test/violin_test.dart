// Made-up signals only: ground truth is exact by construction. Measurements on
// recordings are in docs/research/violin-listening-engine.md (tool/violin_eval).
import 'dart:math' as math;

import 'package:ostinato_audio/violin.dart';
import 'package:test/test.dart';

const _rate = 44100;

/// A bowed-like tone whose pitch and level follow curves over time.
List<double> _play(
  double seconds,
  double Function(double t) midi, {
  double Function(double t)? level,
}) {
  const partials = [1.0, 0.7, 0.5, 0.35, 0.25, 0.18];
  final rng = math.Random(3);
  var phase = 0.0;
  return List<double>.generate((seconds * _rate).round(), (i) {
    final t = i / _rate;
    phase += 2 * math.pi * violinHz(0) * math.pow(2, midi(t) / 12) / _rate;
    var s = 0.0;
    for (var k = 0; k < partials.length; k++) {
      s += partials[k] * math.sin((k + 1) * phase);
    }
    return 0.25 * s * (level?.call(t) ?? 1) + 0.002 * (rng.nextDouble() - 0.5);
  });
}

double Function(double) _held(double midi) => (_) => midi;

List<double> _rest(double seconds) =>
    _play(seconds, _held(69), level: (_) => 0);

/// Full level, falling to nothing and back around [at] (a bow turning).
double Function(double) _turnAt(double at) =>
    (t) => math.min(1, math.max(0.02, (t - at).abs() / 0.04));

ViolinIntonation _measure(List<double> x, int target, {double a4Hz = 440}) {
  final frames = const ViolinPitchTracker().track(x, sampleRate: _rate);
  return const ViolinIntonationMeter().measure(frames,
      targetMidi: target,
      fromUs: 0,
      toUs: x.length * 1000000 ~/ _rate,
      a4Hz: a4Hz);
}

List<ViolinStart> _starts(List<double> x) =>
    const ViolinStartDetector().detect(x, sampleRate: _rate);

void main() {
  group('pitch and intonation', () {
    for (final midi in [55, 62, 69, 76, 83, 86]) {
      for (final offset in [-30, 0, 18]) {
        test('midi $midi at $offset cents is read within 3 cents', () {
          final r = _measure(_play(0.8, _held(midi + offset / 100)), midi);
          expect(r.reason, ViolinIntonationReason.heard);
          expect(r.cents, closeTo(offset, 3));
        });
      }
    }

    test('vibrato reads as its centre', () {
      final x =
          _play(1.2, (t) => 69 + 0.1 + 0.3 * math.sin(2 * math.pi * 6 * t));
      final r = _measure(x, 69);
      expect(r.reason, ViolinIntonationReason.heard);
      expect(r.cents, closeTo(10, 5));
      expect(r.spreadCents, greaterThan(20));
    });

    test('the tuning note moves the reading', () {
      final r = _measure(_play(0.8, _held(69)), 69, a4Hz: 442);
      expect(r.cents, closeTo(-7.9, 2));
    });

    test('another note is not given as intonation', () {
      final r = _measure(_play(0.8, _held(71)), 69);
      expect(r.reason, ViolinIntonationReason.otherNote);
      expect(r.cents, closeTo(200, 5));
    });

    test('a long slide is unsteady', () {
      final r = _measure(_play(0.8, (t) => 67 + t * 5), 69);
      expect(r.reason, ViolinIntonationReason.unsteady);
      expect(r.cents, isNull);
    });

    test('silence is too quiet', () {
      expect(_measure(_rest(0.8), 69).reason, ViolinIntonationReason.tooQuiet);
    });

    test('noise is unclear', () {
      final rng = math.Random(5);
      final x =
          List<double>.generate(_rate, (_) => 0.4 * (rng.nextDouble() - 0.5));
      expect(_measure(x, 69).reason, ViolinIntonationReason.unclear);
    });

    test('a very short sound is unclear', () {
      expect(_measure(_play(0.2, _held(69)), 69).reason,
          ViolinIntonationReason.unclear);
    });

    test('an empty stretch is unclear', () {
      expect(_measure(const [], 69).reason, ViolinIntonationReason.unclear);
    });

    test('a sample rate of zero is refused', () {
      expect(() => const ViolinPitchTracker().track(const [], sampleRate: 0),
          throwsArgumentError);
    });

    test('48 kHz gives the same pitch', () {
      final x = List<double>.generate(
          48000, (i) => 0.4 * math.sin(2 * math.pi * 440 * i / 48000));
      final frames = const ViolinPitchTracker().track(x, sampleRate: 48000);
      expect(violinMidi(frames[20].hz!), closeTo(69, 0.02));
    });
  });

  group('starts', () {
    test('a stroke out of silence is one start', () {
      final s =
          _starts([..._rest(0.3), ..._play(0.8, _held(69)), ..._rest(0.2)]);
      expect(s.map((e) => e.kind), [ViolinStartKind.fromSilence]);
      expect(s.single.tUs, closeTo(300000, 20000));
      expect(s.single.midi, 69);
    });

    test('silence and noise give nothing', () {
      expect(_starts(_rest(0.5)), isEmpty);
      expect(_starts(const []), isEmpty);
    });

    test('a bow change on the same note is found', () {
      final s = _starts(_play(1.2, _held(69), level: _turnAt(0.6)));
      expect(s.map((e) => e.kind),
          [ViolinStartKind.fromSilence, ViolinStartKind.bowChange]);
      expect(s.last.tUs, closeTo(620000, 25000));
      expect(s.last.midi, 69);
    });

    test('a slurred new note is a note change', () {
      final s = _starts(_play(1.2, (t) => t < 0.6 ? 69 : 71));
      expect(s.map((e) => e.kind),
          [ViolinStartKind.fromSilence, ViolinStartKind.noteChange]);
      expect(s.last.tUs, closeTo(600000, 40000));
      expect(s.last.midi, 71);
    });

    test('a finger slide is told from a finger change', () {
      double glide(double t) =>
          t < 0.5 ? 69 : (t < 0.75 ? 69 + (t - 0.5) * 16 : 73);
      final s = _starts(_play(1.3, glide));
      expect(s.map((e) => e.kind),
          [ViolinStartKind.fromSilence, ViolinStartKind.slide]);
      expect(s.last.tUs, closeTo(565000, 60000));
      expect(s.last.midi, 73);
    });

    test('a new note with a new stroke is a bow change, once', () {
      final s =
          _starts(_play(1.2, (t) => t < 0.6 ? 69 : 71, level: _turnAt(0.6)));
      expect(s.map((e) => e.kind),
          [ViolinStartKind.fromSilence, ViolinStartKind.bowChange]);
      expect(s.last.midi, 71);
    });

    test('vibrato on a held note starts nothing new', () {
      final x = _play(1.5, (t) => 69 + 0.4 * math.sin(2 * math.pi * 6 * t),
          level: (t) => 1 + 0.25 * math.sin(2 * math.pi * 6 * t));
      expect(_starts(x).map((e) => e.kind), [ViolinStartKind.fromSilence]);
    });

    test('a swell that keeps its period is not a bow change', () {
      // 12 dB down and back on a clean tone: as strong vibrato can do.
      final x = _play(1.2, _held(69),
          level: (t) =>
              math.min(1, 0.25 + 0.75 * math.min(1, (t - 0.6).abs() / 0.08)));
      expect(_starts(x).map((e) => e.kind), [ViolinStartKind.fromSilence]);
    });

    test('a room floor near the playing level leaves nothing', () {
      expect(
          const ViolinStartDetector().detect(_play(0.5, _held(69)),
              sampleRate: _rate, roomFloorDb: -10),
          isEmpty);
    });

    for (final (to, seconds) in [
      (71, 0.3),
      (71, 0.5),
      (73, 0.5),
      (73, 0.8),
      (74, 1.2),
    ]) {
      test('a slide to $to over $seconds s is one slide to where it lands', () {
        double glide(double t) =>
            69 + (to - 69) * ((t - 0.5) / seconds).clamp(0.0, 1.0);
        final s = _starts(_play(seconds + 1.1, glide));
        expect(s.map((e) => e.kind),
            [ViolinStartKind.fromSilence, ViolinStartKind.slide]);
        expect(s.first.midi, 69);
        expect(s.last.midi, to);
      });
    }

    for (final ms in [50, 70]) {
      test('a stroke of $ms ms does not borrow the next note', () {
        final s = _starts([
          ..._rest(0.3),
          ..._play(ms / 1000, _held(69)),
          ..._rest(0.4),
          ..._play(0.8, _held(74)),
        ]);
        expect(s.map((e) => e.midi), [null, 74]);
      });
    }

    test('a slurred run of short notes keeps each note', () {
      final s = _starts(_play(
          1.2, (t) => t < 0.5 ? 69 : (t < 0.62 ? 71 : (t < 0.74 ? 73 : 74))));
      expect(s.map((e) => e.midi), [69, 71, 73, 74]);
    });

    test('a start says what it is', () {
      expect(
          const ViolinStart(tUs: 1500000, kind: ViolinStartKind.slide, midi: 69)
              .toString(),
          'slide@1500ms midi=69');
    });
  });
}
