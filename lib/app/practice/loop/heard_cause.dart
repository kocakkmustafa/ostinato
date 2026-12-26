import 'dart:math' as math;

import 'practice_marks.dart';
import 'practice_outcome.dart';

/// O2-096: why a run got no result ([PracticeRunSummary.verdictWithheld]), as
/// far as the app knows it. It names what arrived, never what the player did,
/// and changes no judgement: the summary decides alone whether there is one.
enum HeardCause {
  /// The microphone was open and only digital silence arrived.
  silent(NextStep.checkSetup),

  /// Sound may be missing in the main part of what was not heard.
  cut(NextStep.tryAgain),

  /// Sound arrived in the line, no note began where one was due. Whether
  /// nobody played or the instrument was too far away cannot be told apart.
  noNote(NextStep.tryAgain),

  /// Anything else: too few notes were heard, and that is all that is known.
  tooFew(NextStep.checkSetup);

  const HeardCause(this.step);

  /// The one next step the result offers.
  final NextStep step;

  /// Below the smallest step of a 16-bit sample (about -90 dBFS) even when a
  /// block holds a single one: no working microphone in a room is this quiet.
  /// It only picks the sentence; no note is judged with it.
  static const double silenceDb = -100;

  /// The one rule for "no sound arrived", for the result and for the card
  /// during the run (`HearingHintInput.micSilent`): faint noise is a sound.
  /// Nobody measured ([db] null) is not silence.
  static bool isSilence(double? db) => db != null && db < silenceDb;

  /// Null when the run has a result.
  static HeardCause? of(PracticeRunSummary s) {
    if (!s.verdictWithheld) return null;
    final loudest = s.loudestDb;
    if (isSilence(loudest)) return silent;
    if (s.notJudged > 0 && s.notJudged >= s.unheard) return cut;
    final reasons = {
      for (final o in s.outcomes)
        if (o.mark == PracticeMark.couldNotHear) o.reason,
    };
    // A crack of the microphone as it opens, or a count-in it still heard, is
    // no sound of the line.
    final inLine = s.loudestInLineDb ?? loudest;
    if (inLine != null &&
        !isSilence(inLine) &&
        s.correct + s.different == 0 &&
        reasons.contains(HearingReason.noAttack) &&
        reasons.every(
          (r) => r == HearingReason.noAttack || r == HearingReason.skipped,
        )) {
      return noNote;
    }
    return tooFew;
  }

  /// The louder of the run so far and [level] (dBFS of one block).
  static double louder(double? soFar, double level) =>
      soFar == null ? level : math.max(soFar, level);
}
