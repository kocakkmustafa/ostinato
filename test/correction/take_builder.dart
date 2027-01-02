import 'dart:convert';
import 'dart:io';

import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/practice/loop/practice_marks.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';

const c = PracticeMark.correct, d = PracticeMark.differentNote;
const u = PracticeMark.couldNotHear;

final V1Lesson lesson = V1Lesson.fromJson(
  jsonDecode(File('content/v1/gtr/gtr-s1-m01-02.json').readAsStringSync())
      as Map<String, dynamic>,
);

/// Eight notes, two bars.
final pitchScore = PracticeScore.parse('E2 F2 G2 F2 | E2 F2 G2 F2');

/// Eight beats, two bars.
final rhythmScore = PracticeScore.parse('4/4: q q q q | q q q q');

/// A run of [marks] per event. [played] is the heard note of a different one
/// (a semitone up when absent, none when null); [timing] in ms.
PracticeRunSummary take(
  List<PracticeMark> marks, {
  PracticeScore? score,
  bool rhythm = false,
  Map<int, int?> played = const {},
  Map<int, double> timing = const {},
  List<int> notJudged = const [],
  bool everyNoteCounts = false,
}) {
  final line = score ?? (rhythm ? rhythmScore : pitchScore);
  return PracticeRunSummary.of(
    score: line,
    outcomes: [
      for (var i = 0; i < marks.length; i++)
        if (!notJudged.contains(i))
          NoteOutcome(
            eventIndex: i,
            bar: line.events[i].bar,
            pass: 0,
            mark: marks[i],
            reason: marks[i] == u ? HearingReason.noAttack : null,
            expectedMidi: line.events[i].midi,
            observedMidi: marks[i] == d && !rhythm
                ? (played.containsKey(i) ? played[i] : line.events[i].midi! + 1)
                : marks[i] == c
                ? line.events[i].midi
                : null,
            timingMs: timing[i],
          ),
    ],
    bpm: 60,
    openBpm: 60,
    targetBpm: 80,
    completed: true,
    loopUsed: false,
    waitUsed: false,
    notJudged: notJudged,
    criteria: _criteria(rhythm, everyNoteCounts ? marks.length : null),
  );
}

/// [notes]: the rule where a note nobody heard counts as missed
/// ([PassCriteria.ofAll]); it asks for less to be heard.
PassCriteria _criteria(bool rhythm, int? notes) {
  final base = rhythm
      ? const PassCriteria(minAccuracy: .75, onTimeMs: 90)
      : const PassCriteria(minAccuracy: .8);
  return notes == null ? base : base.ofAll(notes);
}
