import '../practice/loop/practice_marks.dart';
import '../practice/loop/practice_outcome.dart';
import '../practice/loop/practice_score.dart';
import 'take_confidence.dart';

enum NoteTiming { early, late }

/// One expected note beside what was heard for it.
final class ComparedNote {
  const ComparedNote({
    required this.eventIndex,
    required this.bar,
    required this.mark,
    this.expectedMidi,
    this.playedMidi,
    this.timing,
  });

  final int eventIndex;

  /// The number the lesson gives the bar ([PracticeScore.barNumber]).
  final int bar;

  /// Never [PracticeMark.pending].
  final PracticeMark mark;

  /// Null on a rhythm line.
  final int? expectedMidi;

  /// Null whenever [mark] is "could not hear".
  final int? playedMidi;

  /// Only for a different note on a rhythm line.
  final NoteTiming? timing;
}

/// The notes of the take that were reached, in the order of the line, each with
/// its latest pass. In a take that is not clear ([takeIsClear]) every one is
/// "could not hear".
List<ComparedNote> compareTake(
  PracticeRunSummary summary,
  PracticeScore score,
) {
  final clear = takeIsClear(summary);
  final rhythm = summary.gate.criteria.rhythm;
  final notes = <ComparedNote>[];
  for (final event in score.events) {
    final outcome = summary.lastMarks[event.index];
    final reached =
        outcome != null && outcome.mark != PracticeMark.pending ||
        summary.notJudgedEvents.contains(event.index);
    if (!reached) continue;
    var mark = clear && outcome != null
        ? outcome.mark
        : PracticeMark.couldNotHear;
    NoteTiming? timing;
    if (mark == PracticeMark.differentNote) {
      if (rhythm) {
        final ms = outcome!.timingMs;
        if (ms != null && ms != 0) {
          timing = ms < 0 ? NoteTiming.early : NoteTiming.late;
        }
      } else if (outcome!.observedMidi == null) {
        // A different note that cannot be named is not a finding.
        mark = PracticeMark.couldNotHear;
      }
    }
    notes.add(
      ComparedNote(
        eventIndex: event.index,
        bar: score.barNumber(event.bar),
        mark: mark,
        expectedMidi: event.midi,
        playedMidi: mark == PracticeMark.couldNotHear
            ? null
            : outcome!.observedMidi,
        timing: timing,
      ),
    );
  }
  return notes;
}
