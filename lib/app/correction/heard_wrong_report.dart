import '../practice/loop/practice_outcome.dart';
import '../practice/loop/practice_score.dart';
import 'note_comparison.dart';

/// What the "it heard wrong" button copies: numbers of one take, no sound, no
/// name and no account. It is made on the phone and only put on the clipboard;
/// the app neither keeps nor sends it.
String heardWrongReport(
  PracticeRunSummary summary, {
  required PracticeScore score,
  required String lessonId,
}) {
  final lines = [
    'Ostinato: heard wrong',
    'lesson: $lessonId',
    'tempo: ${summary.bpm}/${summary.targetBpm}',
    'heard: ${summary.correct} same, ${summary.different} different, '
        '${summary.unheard} not heard',
    'bar | written (MIDI) | heard (MIDI) | mark',
    for (final n in compareTake(summary, score))
      '${n.bar} | ${n.expectedMidi ?? 'beat'} | ${n.playedMidi ?? '-'} | '
          '${n.mark.name}${n.timing == null ? '' : ' ${n.timing!.name}'}',
  ];
  return lines.join('\n');
}
