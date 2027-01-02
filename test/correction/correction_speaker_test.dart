import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/correction/correction_speaker.dart';
import 'package:ostinato/app/correction/speech_output.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';

import 'take_builder.dart';

Future<SpeechResult> say(CorrectionSpeaker speaker, PracticeRunSummary s) =>
    speaker.afterTake(
      s,
      score: pitchScore,
      lesson: lesson,
      freeTempo: false,
      languageTag: 'tr',
      render: (a) => 'bar ${a.values['bar']}',
    );

final differed = take([d, c, c, c, c, c, c, c]);

/// Answers only when told to, or throws.
final class _Slow implements SpeechOutput {
  final available = Completer<bool>();
  final spoken = <String>[];
  bool broken = false;

  @override
  Future<bool> isAvailable(String languageTag) => available.future;

  @override
  Future<void> speak(String text, {required String languageTag}) async {
    if (broken) throw const FormatException('no engine');
    spoken.add(text);
  }

  @override
  Future<void> stop() async {
    if (broken) throw const FormatException('no engine');
  }
}

void main() {
  test('says the advice in the asked language', () async {
    final out = SilentSpeechOutput();
    expect(await say(CorrectionSpeaker(out), differed), SpeechResult.spoken);
    expect(out.spoken, [(text: 'bar 1', languageTag: 'tr')]);
  });

  test('below the limit the port is not even asked', () async {
    final out = _Slow();
    expect(
      await say(CorrectionSpeaker(out), take([d, c, c, u, u, u, u, u])),
      SpeechResult.nothingToSay,
    );
    expect(out.spoken, isEmpty);
  });

  test('no voice for the language: silence', () async {
    final out = SilentSpeechOutput(languages: {'en'});
    expect(await say(CorrectionSpeaker(out), differed), SpeechResult.noVoice);
    expect(out.spoken, isEmpty);
  });

  test('a new take drops advice that is still on its way', () async {
    final out = _Slow();
    final speaker = CorrectionSpeaker(out);
    final result = say(speaker, differed);
    await speaker.stop();
    out.available.complete(true);
    expect(await result, SpeechResult.cancelled);
    expect(out.spoken, isEmpty);
  });

  test('a failing voice is reported, never thrown', () async {
    final out = _Slow()..broken = true;
    final errors = <Object>[];
    final speaker = CorrectionSpeaker(out, onError: (e, _) => errors.add(e));
    out.available.complete(true);
    expect(await say(speaker, differed), SpeechResult.failed);
    await speaker.stop();
    expect(errors, hasLength(2));
  });

  test('stop reaches the port', () async {
    final out = SilentSpeechOutput();
    await CorrectionSpeaker(out).stop();
    expect(out.stops, 1);
  });
}
