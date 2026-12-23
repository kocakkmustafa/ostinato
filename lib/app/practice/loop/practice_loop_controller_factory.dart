import 'package:flutter/widgets.dart';

import '../../audio/audio_input_controller.dart';
import '../../curriculum/v1_lesson.dart';
import '../../drill/rust_drills.dart';
import '../own_recording/own_recording.dart';
import '../own_recording/own_recording_preference.dart';
import '../practice_audio_input.dart';
import '../setup/setup_profile_store.dart';
import 'judge_compare.dart';
import 'practice_outcome.dart';
import 'practice_score.dart';
import 'practice_session_controller.dart';
import 'practice_transport.dart';
import 'rust_first_judge.dart';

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
      // Null, except in a measuring build (O2-145) and while the Rust judge
      // is chosen (O2-168, closed). Measuring wins: there Dart decides.
      analyzer: liveJudgeAnalyzer() ?? rustFirstAnalyzer(),
    ),
    audio: audio,
    recorder: recorder,
  );
}

/// FK2: sweep the takes a crash may have left, then read the setting.
Future<bool> ownRecordingOn(
  OwnRecorder recorder,
  OwnRecordingPreference? preference,
) async {
  await recorder.sweep();
  return (preference ?? const FileOwnRecordingPreference()).read();
}

/// The stored setup profile; null when none is stored or the read fails.
Future<SetupProfile?> loadSetupProfileOrNull(SetupProfileStore store) async {
  try {
    return await store.load();
  } on Object {
    return null;
  }
}

/// The lesson's drill, when this build can generate it on the screen.
V1Drill? supportedDrillOf(V1Lesson lesson) =>
    switch (lesson.practice.anyDrill) {
      final d? when canRunDrill(d) => d,
      _ => null,
    };

/// The answer of the guard in front of a start; a guard that fails says no.
Future<bool> startAllowed(Future<bool> Function() guard) async {
  try {
    return await guard();
  } on Object {
    return false;
  }
}

/// True while the app is in front (no state reported yet counts as in front).
bool appInForeground() {
  final life = WidgetsBinding.instance.lifecycleState;
  return life == null || life == AppLifecycleState.resumed;
}
