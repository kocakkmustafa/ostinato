// OST-067 R5 (O2-139): when the bridge fails during a practice judgement, the
// learner gets the old Dart answer unchanged: same mark, same reason, same
// attack, note and cents, for every `judge` case of the shared vector file.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/practice/loop/practice_judge.dart';
import 'package:ostinato/app/practice/loop/practice_marks.dart';
import 'package:ostinato/src/dsp/audio_analyzer.dart';
import 'package:ostinato/src/dsp/rust_audio_analyzer.dart';

import '../support/listening_vectors.dart';
import '../support/practice_judge_eval.dart';

/// Answers [good] calls, then fails, each time in the next of three ways.
class _FailingBridge extends Fake implements AudioAnalyzer {
  _FailingBridge({this.good = 0});

  static const answer = NoteJudgement(PracticeMark.correct, attackIndex: -7);
  final int good;
  int calls = 0;

  @override
  Future<NoteJudgement> judgeNote(NoteJudgeRequest request) {
    final n = calls++;
    if (n < good) return Future.value(answer);
    return switch (n % 3) {
      0 => throw StateError('before the call'),
      1 => Future.error(const FormatException('unreadable answer')),
      _ => Future.delayed(
        const Duration(milliseconds: 1),
        () => throw StateError('late'),
      ),
    };
  }
}

void main() {
  final doc =
      jsonDecode(
            File(
              'rust/parity/fixtures/practice_judge.v1.json',
            ).readAsStringSync(),
          )
          as Json;
  final cases = [
    for (final c in (doc['cases'] as List).cast<Json>())
      // Where Dart itself throws there is no old answer to return to.
      if (c['kind'] == 'judge' && (c['expect'] as Json)['error'] != true) c,
  ];
  final dart = DartAudioAnalyzer(offMain: <T>(job) async => job());

  test('a failing bridge gives the old judgement, field by field', () async {
    final bridge = _FailingBridge();
    final a = RustAudioAnalyzer(
      fallback: dart,
      native: bridge,
      loader: () async {},
    );
    final marks = <Object?>{}, reasons = <Object?>{};
    for (final c in cases) {
      final got = judgementJson(
        await a.judgeNote(judgeRequest(c['input'] as Json)),
      );
      expect(
        firstDifference(c['expect'], got, 1e-9),
        isNull,
        reason: '${c['id']}',
      );
      marks.add(got['mark']);
      reasons.add(got['reason']);
    }
    expect(bridge.calls, cases.length, reason: 'the bridge is asked each time');
    expect(a.fallbackCount, cases.length);
    // Not an empty pass: marks and reasons of every kind went through.
    expect(marks, containsAll(['correct', 'differentNote', 'couldNotHear']));
    expect(
      reasons,
      containsAll([
        null,
        'noAttack',
        'tooQuiet',
        'tooLoud',
        'unclear',
        'appPlayback',
      ]),
    );
  }, timeout: const Timeout(Duration(minutes: 10)));

  test(
    'a bridge lost in mid-practice: only the lost notes fall back',
    () async {
      final a = RustAudioAnalyzer(
        fallback: dart,
        native: _FailingBridge(good: 2),
        loader: () async {},
      );
      final c = cases.first;
      final r = judgeRequest(c['input'] as Json);
      final got = [for (var i = 0; i < 4; i++) await a.judgeNote(r)];
      expect(got.take(2), everyElement(same(_FailingBridge.answer)));
      for (final j in got.skip(2)) {
        expect(firstDifference(c['expect'], judgementJson(j), 1e-9), isNull);
      }
      expect(a.fallbackCount, 2);
    },
  );

  test(
    'a bridge that never answers: one wait, then the old judge alone',
    () async {
      var asked = 0;
      final c = cases.first;
      final r = judgeRequest(c['input'] as Json);
      for (final loads in [true, false]) {
        final a = RustAudioAnalyzer(
          fallback: dart,
          native: _SilentBridge(() => asked++),
          loader: loads ? () async {} : () => Completer<void>().future,
          answerLimit: const Duration(milliseconds: 20),
        );
        for (var i = 0; i < 3; i++) {
          final j = await a.judgeNote(r);
          expect(firstDifference(c['expect'], judgementJson(j), 1e-9), isNull);
        }
        expect(a.fallbackCount, 3);
      }
      expect(asked, 1);
    },
  );
}

/// Takes the call and never answers.
class _SilentBridge extends Fake implements AudioAnalyzer {
  _SilentBridge(this.onCall);
  final void Function() onCall;

  @override
  Future<NoteJudgement> judgeNote(NoteJudgeRequest request) {
    onCall();
    return Completer<NoteJudgement>().future;
  }
}
