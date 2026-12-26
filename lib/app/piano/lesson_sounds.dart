import '../curriculum/v1_lesson.dart';
import '../drill/drill_sound.dart';
import '../practice/loop/practice_score.dart';
import '../practice/loop/v1_practice_catalog.dart';

/// The lesson that measures the piano.
const String kPianoTuningLesson = 'pno-s1-m01-06';

/// The guitar lesson that tunes the open strings.
const String kGuitarTuningLesson = 'gtr-s1-m01-04';

/// O2-164: notes one after the other, with a short rest between them.
DrillSound noteRowSound(
  List<int> midis, {
  required double seconds,
  DrillTimbre timbre = DrillTimbre.piano,
}) => DrillSound([
  for (final (i, midi) in midis.indexed)
    DrillNote(
      at: i * (seconds + .3),
      midi: midi.toDouble(),
      seconds: seconds,
      gain: .5,
      timbre: timbre,
    ),
]);

/// The notes a lesson page plays to compare with, and their sound; null where
/// the lesson has a page of its own that plays, or nothing written to sound.
({List<int> midis, DrillSound sound})? lessonNoteRow(V1Lesson lesson) {
  final guitar = lesson.id == kGuitarTuningLesson;
  if (!guitar &&
      (lesson.course != 'pno' ||
          lesson.id == kPianoTuningLesson ||
          lesson.practice.hands != null)) {
    return null;
  }
  // Its keys stand in the text only.
  if (lesson.id == 'pno-s1-m01-04') {
    const midis = [48, 60, 72];
    return (midis: midis, sound: noteRowSound(midis, seconds: 2));
  }
  final score = lesson.practice.sequence == null
      ? null
      : V1PracticeCatalog.scoreOf(lesson);
  final midis = [
    for (final e in score?.events ?? const <PracticeEvent>[]) ?e.midi,
  ];
  if (midis.isEmpty) return null;
  return (
    midis: midis,
    sound: noteRowSound(
      midis,
      seconds: guitar ? 2 : 1,
      timbre: guitar ? DrillTimbre.string : DrillTimbre.piano,
    ),
  );
}
