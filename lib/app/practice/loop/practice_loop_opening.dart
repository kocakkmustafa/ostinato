import '../../curriculum/v1_lesson.dart';
import 'practice_outcome.dart';
import 'practice_score.dart';
import 'practice_tempo_ladder.dart';
import 'practice_transport.dart';

/// What a practice session opens with: its tempo, its measured gate and a
/// tempo ladder of its own.
final class PracticeOpening {
  PracticeOpening._(this.freeTempo, this.tempo, this.criteria)
    : ladder = TempoLadder.forLesson(freeTempo: freeTempo, tempo: tempo);

  /// [testTry], O2-166: a part of a piano test. It starts at the target tempo,
  /// the only one it can pass at, and the pass share counts over every note.
  factory PracticeOpening.of(
    V1Lesson lesson,
    PracticeScore score, {
    bool testTry = false,
  }) {
    final written = lesson.practice.practiceTempo;
    final level = PassCriteria.forLesson(lesson, score: score);
    return PracticeOpening._(
      written == null,
      written == null
          ? PracticeTempo(openBpm: 60, targetBpm: 60)
          : PracticeTempo(
              openBpm: testTry ? written.target : written.open,
              targetBpm: written.target,
            ),
      testTry ? level.ofAll(score.events.length) : level,
    );
  }

  /// The lesson names no tempo: the player sets it.
  final bool freeTempo;
  final PracticeTempo tempo;
  final PassCriteria criteria;

  /// FK6: per lesson session, never stored; starts at [tempo].
  final TempoLadder ladder;
}
