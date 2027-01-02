import '../practice/loop/listen_try_fix.dart';
import '../practice/loop/practice_marks.dart';
import '../practice/loop/practice_outcome.dart';

/// The one confidence rule of the correction. Below it a take is only "could
/// not hear": no note is shown as a different one and nothing is spoken.
///
/// It adds no threshold of its own: a take is clear only when the result screen
/// gives a verdict at all ([PracticeRunSummary.verdictWithheld], nothing
/// missing from the capture) and the limits of the listen-try-fix card
/// ([FixThresholds]) are met.
bool takeIsClear(PracticeRunSummary summary) {
  if (summary.verdictWithheld ||
      summary.gate.ineligible.contains(GateIneligible.notMeasured)) {
    return false;
  }
  var decided = 0, all = 0;
  for (final o in summary.lastMarks.values) {
    if (o.mark == PracticeMark.pending) continue;
    all++;
    if (o.mark != PracticeMark.couldNotHear) decided++;
  }
  all += summary.notJudgedEvents
      .where((e) => !summary.lastMarks.containsKey(e))
      .length;
  return decided >= FixThresholds.minDecided &&
      decided / all >= FixThresholds.minHeard;
}
