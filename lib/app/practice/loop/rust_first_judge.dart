// O2-168: the Rust judge first, the Dart judge behind it. Whatever goes wrong
// at the bridge (missing library, error, panic, no answer) the learner gets
// the Dart answer for that note. Closed by `ostinatoRustNoteJudge`.
// Nothing here logs, stores or sends anything.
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
final RustFirstJudge _shared = RustFirstJudge();

/// Notes the Dart judge had to answer since the app started. Read by the trial
/// of the new way (`tool/judge_compare/lesson.dart`): a picture of a good run
/// says nothing if the bridge was closed behind it.
@visibleForTesting
int get rustFirstFallbacks => _shared.fallbacks;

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

  int _failuresInARow = 0;
  int _fallbacks = 0;
  bool _closed = false;

  /// Notes the Dart judge had to answer.
  int get fallbacks => _fallbacks;

  /// True once the bridge is not asked any more.
  bool get closed => _closed;

  /// A [NoteAnalyzer]. An error of the Dart judge itself is not hidden.
  Future<NoteJudgement> analyze(NoteJudgeRequest r) async {
    // O2-164: the Rust judge knows standard pitch only. A piano with an offset
    // of its own is Dart's, and that is no failure of the bridge.
    if (r.config.tuningOffsetCents != 0) return _dart(r);
    // Nor does it know blown instruments or the lowest bass notes.
    if (r.config.sustainedTone || (r.expectedMidi ?? 127) <= 35) {
      return _dart(r);
    }
    if (!_closed) {
      try {
        final a = await _rust(
          r,
        ).timeout(answerLimit, onTimeout: () => throw const _NoAnswer());
        _failuresInARow = 0;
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
    return _dart(r);
  }
}

final class _NoAnswer implements Exception {
  const _NoAnswer();
}
