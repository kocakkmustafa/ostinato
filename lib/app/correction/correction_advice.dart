import '../curriculum/v1_lesson.dart';
import '../practice/loop/listen_try_fix.dart';
import '../practice/loop/practice_marks.dart';
import '../practice/loop/practice_outcome.dart';
import '../practice/loop/practice_score.dart';
import 'note_comparison.dart';
import 'take_confidence.dart';

/// What there is to say. The sentences are `correction_text.dart`: timing kinds
/// are those of the listen-try-fix card, the others are the drafts listed in
/// `NOT_APPROVED.md` beside this file.
enum CorrectionKind {
  /// Values: `bar`.
  early,
  late,
  missedBeat,

  /// Values: `bar`, `expected`, `heard`.
  otherNote,

  /// Values: `bar`, `expected`.
  octaveHigher,
  octaveLower,
  offPitch,
}

/// The one thing to say: which note differed and what to try.
final class CorrectionAdvice {
  const CorrectionAdvice(this.kind, this.values);
  final CorrectionKind kind;

  /// The values [kind] names.
  final Map<String, Object> values;
}

const List<String> _sharpNames = [
  'C', 'C♯', 'D', 'D♯', 'E', 'F', 'F♯', 'G', 'G♯', 'A', 'A♯', 'B', //
];
const List<String> _flatNames = [
  'C', 'D♭', 'D', 'E♭', 'E', 'F', 'G♭', 'G', 'A♭', 'A', 'B♭', 'B', //
];

/// [pitchName] of the lesson (`Bb2`) without its octave, with music signs.
String writtenNoteName(String pitchName) {
  final name = pitchName.replaceFirst(RegExp(r'-?\d+$'), '');
  return name.substring(0, 1) +
      name.substring(1).replaceAll('b', '♭').replaceAll('#', '♯');
}

/// A heard note, spelled as the line writes that note; one the line does not
/// have gets a flat where the line uses flats, else a sharp.
String heardNoteName(int midi, PracticeScore score) {
  var flats = false;
  for (final event in score.events) {
    final pitchName = event.pitchName;
    if (pitchName == null) continue;
    final name = writtenNoteName(pitchName);
    if (event.midi! % 12 == midi % 12) return name;
    flats = flats || name.contains('♭');
  }
  return (flats ? _flatNames : _sharpNames)[midi % 12];
}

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
    final kind = switch (result.kind) {
      FixKind.early => CorrectionKind.early,
      FixKind.late => CorrectionKind.late,
      FixKind.missed => CorrectionKind.missedBeat,
      FixKind.pitchOff => null,
    };
    return kind == null
        ? null
        : CorrectionAdvice(kind, {'bar': score.barNumber(result.bar)});
  }
  for (final note in compareTake(summary, score)) {
    final expected = note.expectedMidi, played = note.playedMidi;
    if (note.mark != PracticeMark.differentNote ||
        expected == null ||
        played == null) {
      continue;
    }
    final apart = played - expected;
    final kind = apart == 0
        ? CorrectionKind.offPitch
        : apart % 12 != 0
        ? CorrectionKind.otherNote
        : apart > 0
        ? CorrectionKind.octaveHigher
        : CorrectionKind.octaveLower;
    return CorrectionAdvice(kind, {
      'bar': note.bar,
      'expected': writtenNoteName(score.events[note.eventIndex].pitchName!),
      if (kind == CorrectionKind.otherNote)
        'heard': heardNoteName(played, score),
    });
  }
  return null;
}
