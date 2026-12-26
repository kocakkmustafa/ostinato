import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/voice/voice_judge.dart';
import 'package:ostinato/app/voice/voice_tracker.dart';
import 'package:ostinato_audio/ostinato_audio.dart';

const _rate = 44100;

/// Two seconds of [sound] (seconds from the first beat, which is at 0) after a
/// second of count-in, read by the voice line.
Future<List<VoicePoint>> _read(double Function(double at) sound) async {
  final source = FakeAudioSource();
  final tracker = VoiceTracker(source: source);
  addTearDown(tracker.dispose);
  await tracker.start(countIn: 1);
  await Future<void>.delayed(Duration.zero);
  for (var from = 0; from < 2 * _rate; from += 4410) {
    source.pushChunk([
      for (var i = from; i < from + 4410; i++) sound(i / _rate - 1),
    ]);
    await Future<void>.delayed(Duration.zero);
  }
  return [...tracker.curve];
}

/// A sung-like tone: the first three partials.
double _tone(double hz, double at, [double gain = .1]) {
  final w = 2 * math.pi * hz * at;
  return gain * (math.sin(w) + .6 * math.sin(2 * w) + .3 * math.sin(3 * w));
}

List<double> _heard(List<VoicePoint> curve, double from, double to) => [
  for (final p in curve)
    if (p.midi != null && p.at > from && p.at < to) p.midi!,
];

/// O2-157: what the voice line reads, and what it leaves alone.
void main() {
  test('the voice line follows the note, not its third partial', () async {
    // A vowel whose third partial is far stronger than its first was read 19
    // semitones too high.
    const w = 2 * math.pi * 110;
    final curve = await _read(
      (at) => at < 0 ? 0 : .05 * math.sin(w * at) + .25 * math.sin(3 * w * at),
    );
    final sung = [
      for (final p in curve)
        if (p.at > .1) p.midi,
    ];
    expect(sung.length, greaterThan(60));
    for (final midi in sung) {
      expect(midi, closeTo(45, .1));
    }
  });

  test('a short note after a slide is read often, and on the note', () async {
    // 80 ms from two semitones below, then 200 ms on G2.
    const g = 98.0;
    var turn = 0.0, last = 0.0;
    final curve = await _read((at) {
      if (at < .2 || at > .48) return 0;
      final below = at < .28 ? 2 * (.28 - at) / .08 : 0.0;
      turn +=
          g * math.pow(2, -below / 12).toDouble() * (last == 0 ? 0 : at - last);
      last = at;
      return _tone(1, turn);
    });
    final note = _heard(curve, .3, .46);
    expect(note.length, greaterThan(10));
    for (final midi in note) {
      expect(midi, closeTo(43, .15));
    }
  });

  test('a low note no louder than a hissing room is heard', () async {
    // The phone's own gain lifts the room while nobody sings and drops it
    // again under the voice.
    final chance = math.Random(3);
    final curve = await _read(
      (at) => at < 0 ? .04 * (2 * chance.nextDouble() - 1) : _tone(98, at, .03),
    );
    final note = _heard(curve, .1, .9);
    expect(note.length, greaterThan(60));
    for (final midi in note) {
      expect(midi, closeTo(43, .1));
    }
  });

  test('a tone of the room itself is not taken for the voice', () async {
    final curve = await _read((at) => _tone(98, at, .03));
    expect(curve, isNotEmpty);
    expect(_heard(curve, 0, 1), isEmpty);
  });

  test(
    'a faint tone in the hiss of a room is not taken for the voice',
    () async {
      // Some readings of the count-in have its pitch, most have none.
      for (var seed = 0; seed < 12; seed++) {
        final chance = math.Random(seed);
        final curve = await _read(
          (at) =>
              .02 * (2 * chance.nextDouble() - 1) +
              .023 * math.sin(2 * math.pi * 200 * at),
        );
        expect(
          _heard(curve, 0, 1).length,
          lessThan(5),
          reason: 'seed $seed, of 86',
        );
      }
    },
  );

  test('the hum of the mains is no voice, in any noise', () async {
    for (var seed = 0; seed < 12; seed++) {
      final chance = math.Random(seed);
      final curve = await _read(
        (at) =>
            .1 * math.sin(2 * math.pi * 60 * at) +
            .02 * (2 * chance.nextDouble() - 1),
      );
      expect(_heard(curve, 0, 1), isEmpty, reason: 'seed $seed');
    }
  });

  test('a voice that breaks in a slide is a crack', () async {
    // Three half steps a second, and a sudden step up on the way.
    for (final hz in [220.0, 330.0, 440.0]) {
      for (final up in [5, 7]) {
        for (var k = 0; k < 6; k++) {
          var turn = 0.0;
          final broken = .5 + k * .0043;
          final curve = await _read((at) {
            if (at < 0) return 0;
            final note = 3 * at + (at < broken ? 0 : up);
            turn += hz * math.pow(2, note / 12) / _rate;
            return _tone(1, turn);
          });
          expect(voiceCracks(curve), 1, reason: '$hz Hz +$up at $broken');
        }
      }
    }
  });
}
