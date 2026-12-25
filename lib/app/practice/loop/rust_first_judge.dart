// O2-168: the Rust judge first, the Dart judge behind it. Whatever goes wrong
// at the bridge (missing library, error, panic, no answer) the learner gets
// the Dart answer for that note. Closed by `ostinatoRustNoteJudge`.
// Nothing here stores or sends anything. Only a trial build logs which judge
// answered (never a release build), so that the trial can be believed.
import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../ostinato_release_policy.dart';
import 'practice_judge.dart';
import 'practice_session_controller.dart';
import 'rust_note_judge.dart';

/// For our own debug and profile builds; a release build ignores the define.
const bool kRustJudgeTrial =
    !kReleaseMode && bool.fromEnvironment('OSTINATO_RUST_JUDGE');

/// One for the whole app: a bridge that failed is not asked again in the next
/// practice either. Made only when the choice is open.
final RustFirstJudge _shared = RustFirstJudge(
  log: kRustJudgeTrial ? debugPrint : null,
);

/// The judge for the live controller: null means its own Dart judge.
NoteAnalyzer? rustFirstAnalyzer({
  bool open = ostinatoRustNoteJudge || kRustJudgeTrial,
}) => open ? _shared.analyze : null;

final class RustFirstJudge {
  RustFirstJudge({
    Future<TimedRustJudgement> Function(NoteJudgeRequest) rust =
        judgeNoteInRustOffMain,
    NoteAnalyzer dart = analyzeOffMain,
    this.answerLimit = const Duration(seconds: 1),
    this.log,
  }) : _rust = rust,
       _dart = dart;

  /// So many failures one after another close the bridge until the app starts
  /// again; a single one may come from one unusual request.
  static const int maxFailures = 3;

  final Future<TimedRustJudgement> Function(NoteJudgeRequest) _rust;
  final NoteAnalyzer _dart;

  /// "Wait for me" looks back 1.5 s, less the 0.2 s a verdict needs; a wait
  /// longer than this could lose a note that was played meanwhile.
  final Duration answerLimit;

  /// Trial builds only: one line per note, which judge answered it.
  final void Function(String line)? log;

  int _failuresInARow = 0;
  int _fallbacks = 0;
  bool _closed = false;

  /// Notes the Dart judge had to answer.
  int get fallbacks => _fallbacks;

  /// True once the bridge is not asked any more.
  bool get closed => _closed;

  /// A [NoteAnalyzer]. An error of the Dart judge itself is not hidden.
  Future<NoteJudgement> analyze(NoteJudgeRequest r) async {
    if (!_closed) {
      try {
        final a = await _rust(
          r,
        ).timeout(answerLimit, onTimeout: () => throw const _NoAnswer());
        _failuresInARow = 0;
        log?.call('OSTINATO_RUST_JUDGE rust');
        return a.answer;
      } on _NoAnswer {
        // One stuck call must not make every later note wait. Also after a
        // pause of the whole app: Dart then judges until the next start.
        _closed = true;
      } on Object {
        if (++_failuresInARow >= maxFailures) _closed = true;
      }
    }
    _fallbacks++;
    log?.call(
      'OSTINATO_RUST_JUDGE dart, $_fallbacks so far'
      '${_closed ? ', bridge closed' : ''}',
    );
    return _dart(r);
  }
}

final class _NoAnswer implements Exception {
  const _NoAnswer();
}
