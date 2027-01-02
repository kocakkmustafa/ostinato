import '../curriculum/v1_lesson.dart';
import '../practice/loop/listen_try_fix.dart';
import '../practice/loop/listen_try_fix_copy.dart';
import '../practice/loop/practice_marks.dart';
import '../practice/loop/practice_outcome.dart';
import '../practice/loop/practice_score.dart';
import '../ui_copy.dart';
import 'note_comparison.dart';
import 'take_confidence.dart';

/// Sentences spoken after a take that names a note. NOT APPROVED: listed in
/// `NOT_APPROVED.md` beside this file; no screen uses them yet.
abstract final class CorrectionCopy {
  static const UiCopy otherNote = (
    'Bar {v0}: I expected {v1} and heard {v2}. Play that bar slowly and let each note ring.',
    'Ölçü {v0}: {v1} bekliyordum, {v2} duydum. O ölçüyü yavaş çal ve her notanın tınlamasına izin ver.',
  );
  static const UiCopy octaveHigher = (
    'Bar {v0}: {v1} sounded an octave higher. Check which string and fret you used.',
    'Ölçü {v0}: {v1} bir oktav tiz duyuldu. Hangi teli ve perdeyi kullandığına bak.',
  );
  static const UiCopy octaveLower = (
    'Bar {v0}: {v1} sounded an octave lower. Check which string and fret you used.',
    'Ölçü {v0}: {v1} bir oktav pes duyuldu. Hangi teli ve perdeyi kullandığına bak.',
  );
  static const UiCopy offPitch = (
    'Bar {v0}: {v1} sounded a little off. Check the tuning, then try again.',
    'Ölçü {v0}: {v1} biraz kaymış duyuldu. Akordu kontrol edip tekrar dene.',
  );

  static const List<UiCopy> all = [
    otherNote,
    octaveHigher,
    octaveLower,
    offPitch,
  ];
}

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
