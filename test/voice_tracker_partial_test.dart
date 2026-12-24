import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/voice/voice_tracker.dart';
import 'package:ostinato_audio/ostinato_audio.dart';

/// O2-157: a vowel whose third partial is far stronger than its first was read
/// 19 semitones too high.
void main() {
  test('the voice line follows the note, not its third partial', () async {
    const rate = 44100, hz = 110.0;
    final source = FakeAudioSource();
    final tracker = VoiceTracker(source: source);
    addTearDown(tracker.dispose);
    await tracker.start(countIn: 1);
    await Future<void>.delayed(Duration.zero);
    for (var from = 0; from < 2 * rate; from += 4410) {
      source.pushChunk([
        for (var i = from; i < from + 4410; i++)
          i < rate
              ? 0.0
              : .05 * math.sin(2 * math.pi * hz * i / rate) +
                    .25 * math.sin(6 * math.pi * hz * i / rate),
      ]);
      await Future<void>.delayed(Duration.zero);
    }
    final sung = [
      for (final p in tracker.curve)
        if (p.at > .1) p.midi,
    ];
    expect(sung.length, greaterThan(30));
    for (final midi in sung) {
      expect(midi, closeTo(45, .1));
    }
  });
}
