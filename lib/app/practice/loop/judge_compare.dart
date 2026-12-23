// O2-145: the measuring mode of the practice judge. With
// `--dart-define=OSTINATO_JUDGE_COMPARE=true` every note is judged by the Dart
// judge, which decides, and then by the Rust judge, which only answers beside
// it into the device log. Without the define the live controller never gets
// this class. No store or release build sets it (test/judge_compare_test).
import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';

import 'practice_judge.dart';
import 'practice_session_controller.dart';
import 'rust_note_judge.dart';

/// Compile-time constant, off by default and always off in a release build:
/// a define left over in a local Xcode or Gradle file cannot switch it on.
const bool kJudgeCompare =
    !kReleaseMode && bool.fromEnvironment('OSTINATO_JUDGE_COMPARE');

/// Start of every log line of the measuring mode.
const String kJudgeCompareTag = 'OSTINATO_JUDGE';

/// What the live controller is given: null (its own judge) unless measuring.
NoteAnalyzer? liveJudgeAnalyzer({bool compare = kJudgeCompare}) =>
    compare ? JudgeCompare().analyze : null;

final class JudgeCompare {
  JudgeCompare({
    NoteAnalyzer decide = analyzeOffMain,
    Future<TimedRustJudgement> Function(NoteJudgeRequest) beside =
        judgeNoteInRustOffMain,
    void Function(String line)? log,
  }) : _decide = decide,
       _beside = beside,
       _log = log ?? debugPrint;

  final NoteAnalyzer _decide;
  final Future<TimedRustJudgement> Function(NoteJudgeRequest) _beside;
  final void Function(String line) _log;

  bool _asking = false;
  int _asked = 0, _failed = 0, _skipped = 0, _lines = 0;
  final int _run = DateTime.now().microsecondsSinceEpoch;

  /// Notes the Rust judge was asked for, failed on, and was not asked for
  /// because its last answer was still missing.
  ({int asked, int failed, int skipped}) get counts =>
      (asked: _asked, failed: _failed, skipped: _skipped);

  /// A [NoteAnalyzer]. The Dart answer is returned as soon as it is there; the
  /// Rust judge starts after it and nobody waits for it.
  Future<NoteJudgement> analyze(NoteJudgeRequest r) async {
    final watch = Stopwatch()..start();
    final decided = await _decide(r);
    final dartUs = watch.elapsedMicroseconds;
    if (_asking) {
      _skipped++;
      // Written down too: a Rust judge that hangs must not look like silence.
      _tryLine({'skipped': _skipped});
    } else {
      // Not even the start of the Rust isolate comes before the answer.
      _asking = true;
      _asked++;
      Timer.run(() => unawaited(_ask(r, decided, dartUs)));
    }
    return decided;
  }

  /// Never throws: whatever goes wrong beside the decision ends here.
  Future<void> _ask(NoteJudgeRequest r, NoteJudgement decided, int us) async {
    // Before the call: a hang on the last note of a lesson leaves this line.
    _tryLine({'asked': _asked});
    try {
      final watch = Stopwatch()..start();
      final rust = await _beside(r);
      final rustUs = watch.elapsedMicroseconds;
      _line({
        'n': r.samples.length,
        'kind': r.kind.name,
        'mark': decided.mark.name,
        'diff': judgementDifference(decided, rust.answer),
        'dartIsolate': us,
        'rustIsolate': rustUs,
        'rustLoad': rust.loadUs,
        'rustCall': rust.callUs,
      });
    } on Object catch (e) {
      _failed++;
      _tryLine({'failed': '${e.runtimeType}'});
    } finally {
      _asking = false;
    }
  }

  void _tryLine(Map<String, Object?> record) {
    try {
      _line(record);
    } on Object {
      // The log is the only thing left to fail.
    }
  }

  /// Every line says where it comes from and has its own number, so that no
  /// note is counted twice and none for the wrong system (`decide.py`).
  void _line(Map<String, Object?> record) => _log(
    '$kJudgeCompareTag ${jsonEncode({'k': 'live', 'os': Platform.operatingSystem, 'build': kProfileMode ? 'profile' : 'debug', 'run': _run, 'line': _lines++, ...record})}',
  );
}
