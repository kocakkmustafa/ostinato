// A slurred note has no new attack: only the trained detector hears where it
// begins. The judge the learner gets, in Dart and in Rust, must hear it.
import 'dart:typed_data';

import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart'
    show ExternalLibrary;
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/practice/loop/practice_judge.dart';
import 'package:ostinato/app/practice/loop/practice_marks.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';
import 'package:ostinato/app/practice/loop/rust_note_judge.dart';
import 'package:ostinato/src/rust/frb_generated.dart';
import 'package:ostinato_audio/ostinato_audio.dart';

import 'support/practice_judge_cases.dart';
import 'support/practice_judge_eval.dart';
import 'support/rust_host_library.dart';

void main() {
  final request = judgeRequest(slurredNote());

  void hearsTheSlur(NoteJudgement j) {
    expect(j.mark, PracticeMark.correct);
    expect(
      j.attackIndex,
      closeTo(request.expectedIndex, request.sampleRate ~/ 20),
    );
  }

  test('the Dart judge hears a slurred note where it begins', () {
    hearsTheSlur(judgeNote(request));
  });

  test('claps keep the fixed rule: a slur is no clap', () {
    expect(
      noteAttacks(request.samples, request.sampleRate, PracticeEventKind.onset),
      const AttackLocator().attacks(request.samples, request.sampleRate),
    );
  });

  test('the click filter rings out to zero, not into subnormals', () {
    final x = Float64List(96000)..fillRange(0, 4800, 0.5);
    ClickBandReject(48000).process(x);
    expect(x.where((v) => v != 0 && v.abs() < 1e-30), isEmpty);
    expect(x.last, 0);
  });

  test('the Rust judge hears it too', () async {
    await RustLib.init(
      externalLibrary: ExternalLibrary.open(
        rustHostLibraryPath('ostinato_native'),
      ),
    );
    addTearDown(RustLib.dispose);
    hearsTheSlur(judgeNoteInRust(request));
  });
}
