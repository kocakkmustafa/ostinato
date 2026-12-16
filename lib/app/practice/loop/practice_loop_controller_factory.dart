import '../../audio/audio_input_controller.dart';
import '../own_recording/own_recording.dart';
import '../practice_audio_input.dart';
import '../setup/setup_profile_store.dart';
import 'practice_outcome.dart';
import 'practice_score.dart';
import 'practice_session_controller.dart';
import 'practice_transport.dart';

/// The real controller with its own audio input and recorder (tests inject a
/// controller through `controllerFactory` instead).
({
  PracticeSessionController controller,
  AudioInputController audio,
  OwnRecorder recorder,
})
createLivePracticeController({
  required PracticeScore score,
  required PracticeTempo tempo,
  required bool freeTempo,
  required PassCriteria criteria,
  required SetupProfileStore setup,
  required PracticeSessionController Function() current,
}) {
  final audio = createPracticeAudioInput(
    // Debug fake microphone only (`--dart-define=OSTINATO_FAKE_MIC`).
    lesson: () {
      final c = current();
      return (
        score: score,
        countInBeats: c.plan?.countInBeats ?? score.beatsPerBar,
        loop: c.loopRange,
        heldMidi: c.heldEvent == null ? null : score.events[c.heldEvent!].midi,
      );
    },
  );
  final recorder = OwnRecorder();
  return (
    controller: PracticeSessionController(
      score: score,
      tempo: tempo,
      audio: audio,
      freeTempo: freeTempo,
      criteria: criteria,
      setup: setup,
      ownRecorder: recorder,
    ),
    audio: audio,
    recorder: recorder,
  );
}
