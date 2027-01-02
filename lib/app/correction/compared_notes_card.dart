import 'package:flutter/material.dart';

import '../design/ostinato_theme.dart';
import '../bidi_notation.dart';
import '../design/ostinato_tokens.dart';
import '../design/widgets.dart';
import '../practice/loop/practice_marks.dart';
import '../practice/loop/practice_outcome.dart';
import '../practice/loop/practice_score.dart';
import '../ui_copy.dart';
import 'correction_advice.dart';
import 'correction_copy.dart';
import 'note_comparison.dart';
import 'take_confidence.dart';

/// The written notes of a take, each above what was heard for it. A screen
/// reader gets one sentence per note. A take that is not clear shows no note
/// as different: only that it could not be heard well enough.
class ComparedNotesCard extends StatelessWidget {
  const ComparedNotesCard({
    super.key,
    required this.summary,
    required this.score,
  });

  final PracticeRunSummary summary;
  final PracticeScore score;

  @override
  Widget build(BuildContext context) {
    if (!takeIsClear(summary)) {
      return GlassCard(
        child: Text(
          uiText(context, CorrectionCopy.compareUnclear),
          key: const Key('correction-unclear'),
        ),
      );
    }
    return GlassCard(
      child: Column(
        key: const Key('correction-compare'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              uiText(context, CorrectionCopy.compareTitle),
              style: hankenText(weight: FontWeight.w600),
            ),
          ),
          Text(uiText(context, CorrectionCopy.compareLegend)),
          const SizedBox(height: OstinatoSpace.smPlus),
          Wrap(
            spacing: OstinatoSpace.md,
            runSpacing: OstinatoSpace.smPlus,
            children: [
              for (final note in compareTake(summary, score))
                _cell(context, note),
            ],
          ),
        ],
      ),
    );
  }

  Widget _cell(BuildContext context, ComparedNote note) {
    final rhythm = note.expectedMidi == null;
    final written = rhythm
        ? uiText(context, CorrectionCopy.beat)
        : writtenNoteName(score.events[note.eventIndex].pitchName!);
    final mark = switch (note.mark) {
      PracticeMark.correct => '✓',
      PracticeMark.differentNote => '◆',
      _ => '◯',
    };
    final heard = switch (note.mark) {
      PracticeMark.correct when !rhythm => written,
      PracticeMark.differentNote when !rhythm => heardNoteName(
        note.playedMidi!,
        score,
      ),
      PracticeMark.differentNote when note.timing != null => uiText(
        context,
        note.timing == NoteTiming.early
            ? CorrectionCopy.early
            : CorrectionCopy.late,
      ),
      _ => '',
    };
    final copy = switch (note.mark) {
      PracticeMark.correct =>
        rhythm ? CorrectionCopy.beatOnTime : CorrectionCopy.noteSame,
      PracticeMark.differentNote when !rhythm => CorrectionCopy.noteDifferent,
      PracticeMark.differentNote when note.timing == NoteTiming.early =>
        CorrectionCopy.beatEarly,
      PracticeMark.differentNote when note.timing == NoteTiming.late =>
        CorrectionCopy.beatLate,
      _ => rhythm ? CorrectionCopy.beatUnheard : CorrectionCopy.noteUnheard,
    };
    return Semantics(
      key: Key('correction-note-${note.eventIndex}'),
      container: true,
      label: uiText(
        context,
        copy,
        values: {'v0': note.bar, 'v1': written, 'v2': heard},
      ),
      child: ExcludeSemantics(
        child: Column(
          children: [
            Text(ltrNotation(context, written)),
            Text(ltrNotation(context, heard.isEmpty ? mark : '$mark $heard')),
          ],
        ),
      ),
    );
  }
}
