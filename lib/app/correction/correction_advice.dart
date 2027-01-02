import '../curriculum/v1_lesson.dart';
import '../practice/loop/listen_try_fix.dart';
import '../practice/loop/listen_try_fix_copy.dart';
import '../practice/loop/practice_marks.dart';
import '../practice/loop/practice_outcome.dart';
import '../practice/loop/practice_score.dart';
import '../ui_copy.dart';
import 'correction_copy.dart';
import 'note_comparison.dart';
import 'take_confidence.dart';

/// The one thing to say: which note differed and what to try.
final class CorrectionAdvice {
  const CorrectionAdvice(this.copy, this.values);
  final UiCopy copy;

  /// Values of the placeholders of [copy].
  final Map<String, Object> values;
}

const List<String> _noteNames = [
  'C', 'C♯', 'D', 'D♯', 'E', 'F', 'F♯', 'G', 'G♯', 'A', 'A♯', 'B', //
];

/// What to say after [summary]; null = say nothing, always so for a take that
/// is not clear ([takeIsClear]) and for one with nothing that differed.
///
/// A pitch line names the first note that differed. A rhythm line says what
/// the listen-try-fix card says, because one beat alone is no finding.
CorrectionAdvice? adviceFor(
  PracticeRunSummary summary, {
  required PracticeScore score,
  required V1Lesson lesson,
  required bool freeTempo,
}) {
  if (!takeIsClear(summary)) return null;
  if (summary.gate.criteria.rhythm) {
    final result = ListenTryFix.of(
      summary,
      lesson: lesson,
      freeTempo: freeTempo,
    );
    if (result is! FixCorrection) return null;
    final copy = switch (result.kind) {
      FixKind.early => ListenTryFixCopy.early,
      FixKind.late => ListenTryFixCopy.late,
      FixKind.missed => ListenTryFixCopy.missed,
      FixKind.pitchOff => null,
    };
    return copy == null
        ? null
        : CorrectionAdvice(copy, {'v0': score.barNumber(result.bar)});
  }
  for (final note in compareTake(summary, score)) {
    final expected = note.expectedMidi, played = note.playedMidi;
    if (note.mark != PracticeMark.differentNote ||
        expected == null ||
        played == null) {
      continue;
    }
    final name = _noteNames[expected % 12];
    final apart = played - expected;
    final copy = apart == 0
        ? CorrectionCopy.offPitch
        : apart % 12 != 0
        ? CorrectionCopy.otherNote
        : apart > 0
        ? CorrectionCopy.octaveHigher
        : CorrectionCopy.octaveLower;
    return CorrectionAdvice(copy, {
      'v0': note.bar,
      'v1': name,
      if (copy == CorrectionCopy.otherNote) 'v2': _noteNames[played % 12],
    });
  }
  return null;
}
