import '../curriculum/v1_lesson.dart';
import '../practice/loop/practice_outcome.dart';
import '../practice/loop/practice_score.dart';
import 'correction_advice.dart';
import 'speech_output.dart';

enum SpeechResult { spoken, nothingToSay, noVoice, cancelled, failed }

/// Says the advice of a finished take. It takes a [PracticeRunSummary], which
/// exists only when a run is over; whoever starts the next run calls [stop]
/// first, which also drops advice that is still on its way.
final class CorrectionSpeaker {
  CorrectionSpeaker(this.output, {this.onError});

  final SpeechOutput output;
  final void Function(Object error, StackTrace stack)? onError;
  int _turn = 0;

  Future<SpeechResult> afterTake(
    PracticeRunSummary summary, {
    required PracticeScore score,
    required V1Lesson lesson,
    required bool freeTempo,
    required String languageTag,
    required String Function(CorrectionAdvice advice) render,
  }) async {
    final turn = ++_turn;
    final advice = adviceFor(
      summary,
      score: score,
      lesson: lesson,
      freeTempo: freeTempo,
    );
    if (advice == null) return SpeechResult.nothingToSay;
    try {
      final available = await output.isAvailable(languageTag);
      if (turn != _turn) return SpeechResult.cancelled;
      if (!available) return SpeechResult.noVoice;
      await output.speak(render(advice), languageTag: languageTag);
      return turn == _turn ? SpeechResult.spoken : SpeechResult.cancelled;
    } on Exception catch (error, stack) {
      onError?.call(error, stack);
      return SpeechResult.failed;
    }
  }

  Future<void> stop() async {
    _turn++;
    try {
      await output.stop();
    } on Exception catch (error, stack) {
      onError?.call(error, stack);
    }
  }
}
