// Blown notes (flute, recorder) and the lowest bass notes. The made-up sound
// rises slowly and changes pitch without a new attack, as breath does.
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/practice/loop/practice_judge.dart';
import 'package:ostinato/app/practice/loop/practice_marks.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';
import 'package:ostinato_audio/ostinato_audio.dart';

const _rate = 44100;
const _expected = _rate ~/ 2;

double _hz(int midi) => 440 * math.pow(2, (midi - 69) / 12).toDouble();

Float64List _pluck(int midi) {
  final note = SyntheticString.pluck(
    f0Hz: _hz(midi),
    sampleRate: _rate,
    seconds: 1,
    inharmonicityB: 1e-4,
    pluckPosition: .2,
    fundamentalDecaySeconds: 2.5,
    maxPartialHz: 4000,
  );
  return Float64List(_expected + note.length)..setAll(_expected, note);
}

Float64List _note(int midi, {required double rise}) {
  final out = Float64List(_rate * 3 ~/ 2);
  for (var i = _expected; i < out.length; i++) {
    final t = (i - _expected) / _rate;
    final w = 2 * math.pi * _hz(midi) * t;
    out[i] =
        .3 *
        math.min(1, t / rise) *
        (math.sin(w) + .35 * math.sin(2 * w) + .15 * math.sin(3 * w));
  }
  return out;
}

NoteJudgement _judge(
  Float64List samples,
  int midi, {
  bool sustainedTone = false,
}) => judgeNote(
  NoteJudgeRequest(
    samples: samples,
    sampleRate: _rate,
    kind: PracticeEventKind.pitch,
    expectedMidi: midi,
    expectedIndex: _expected,
    searchFrom: _expected - _rate * 160 ~/ 1000,
    searchTo: _expected + _rate * 260 ~/ 1000,
    analysisMs: 320,
    config: JudgeConfig(sustainedTone: sustainedTone),
  ),
);

void main() {
  // Rises over 150 ms, as a soft breath does.
  final soft = _note(72, rise: .15);

  test('a softly blown note is heard when the task is a blown one', () {
    expect(_judge(soft, 72, sustainedTone: true).mark, PracticeMark.correct);
  });

  test('and no other note is accepted for it', () {
    for (final off in const [-12, -2, -1, 1, 2, 12]) {
      expect(
        _judge(soft, 72 + off, sustainedTone: true).mark,
        isNot(PracticeMark.correct),
        reason: '$off',
      );
    }
  });

  test('the other instruments keep their own beginning finder', () {
    expect(
      noteAttacks(soft, _rate, PracticeEventKind.pitch),
      isNot(
        noteAttacks(soft, _rate, PracticeEventKind.pitch, sustainedTone: true),
      ),
    );
    expect(
      noteAttacks(soft, _rate, PracticeEventKind.onset, sustainedTone: true),
      const AttackLocator().attacks(soft, _rate),
    );
  });

  test('the top of the recorder is inside the pitch range', () {
    final high = _note(98, rise: .05);
    expect(_judge(high, 98, sustainedTone: true).mark, PracticeMark.correct);
  });

  test('the lowest bass notes are heard: E1 to A#1', () {
    for (var midi = 28; midi <= 34; midi++) {
      final low = _pluck(midi);
      expect(_judge(low, midi).mark, PracticeMark.correct, reason: '$midi');
      expect(
        _judge(low, midi + 1).mark,
        isNot(PracticeMark.correct),
        reason: '$midi + 1',
      );
    }
  });
}
