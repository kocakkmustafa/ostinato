import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../audio/audio_input_controller.dart';
import '../audio/mic_permission_gate.dart';
import '../audio/practice_audio_root.dart';
import '../tuner/tuner_controller.dart';
import '../tuner/tunings.dart';
import 'debug/debug_fake_mic_channel.dart';
import 'loop/practice_score.dart';

/// `--dart-define=OSTINATO_FAKE_MIC=1` (or `mixed`) / `clean`.
const String _fakeMicDefine = String.fromEnvironment('OSTINATO_FAKE_MIC');

/// The simulated microphone (`debug/debug_fake_mic_channel.dart`) for the
/// simulator. Both operands are compile-time constants and `kDebugMode` is
/// false in profile and release, so there the branches below are dead code
/// and the fake is not compiled in. Never a setting the user can reach.
const bool kFakeMicEnabled =
    kDebugMode && _fakeMicDefine != '' && _fakeMicDefine != '0';

FakeMicMode get _fakeMicMode =>
    _fakeMicDefine == 'clean' ? FakeMicMode.clean : FakeMicMode.mixed;

/// What the practice screen is about to play: read by the debug fake only.
typedef PracticeLessonTimeline = ({
  PracticeScore score,
  int countInBeats,
  ({double start, double end})? loop,
  int? heldMidi,
});

/// Capture controller for the practice loop and the setup wizard.
/// [lesson] tells the debug fake what to play (ignored otherwise).
AudioInputController createPracticeAudioInput({
  PracticeLessonTimeline Function()? lesson,
}) {
  if (kFakeMicEnabled) {
    return debugFakeMicInput(
      mode: _fakeMicMode,
      performance: lesson == null
          ? null
          : () {
              final l = lesson();
              return FakeMicPerformance(
                score: l.score,
                countInBeats: l.countInBeats,
                loop: l.loop,
                heldMidi: l.heldMidi,
              );
            },
    );
  }
  return AudioInputController();
}

/// The capture action for this route, or null with the debug fake (it has
/// no native capture to claim; the unused action is retired).
PracticeAudioCaptureAction? practiceCaptureActionFor(BuildContext context) {
  final action = PracticeAudioCaptureScope.actionFor(context);
  if (kFakeMicEnabled) {
    action?.retire();
    return null;
  }
  return action;
}

/// Starts practice capture after the microphone permission settles
/// ([MicPermissionGate]); the debug fake asks nothing and gets no action.
/// A [host] hears of it when the gate ends the tap without a start.
Future<void> startPracticeCapture(
  BuildContext context,
  Future<void> Function(PracticeAudioCaptureAction? action) start, {
  bool Function()? wanted,
  PracticeStartHost? host,
}) async {
  var called = false;
  try {
    // O2-057: the clip before it is still closing and the root says so. No
    // system question on top of that page; the next tap asks.
    if (PracticeAudioCaptureScope.referenceOwnerOf(context)?.blocked ?? false) {
      return;
    }
    await MicPermissionGate.startAfterPermission(
      context,
      (action) {
        called = true;
        return start(action);
      },
      mint: practiceCaptureActionFor,
      wanted: wanted ?? host?.wanted,
      skip: kFakeMicEnabled,
    );
  } finally {
    if (!called && context.mounted) host?.dropped();
  }
}

/// O2-065: what the stage says to a start that waits for an answer.
class PracticeStartHost {
  const PracticeStartHost({required this.wanted, required this.dropped});

  /// False: the learner went on (a layer or a page), the start is over.
  final bool Function() wanted;

  /// Play was tapped, but nothing was started for it.
  final void Function() dropped;

  bool goOn() {
    final go = wanted();
    if (!go) dropped();
    return go;
  }
}

/// A tuner controller on the debug fake, or null (production tuner).
TunerController? debugFakeTunerController(TuningPreset preset) {
  if (kFakeMicEnabled) {
    return TunerController(
      preset: preset,
      source: debugFakeMicInput(mode: FakeMicMode.clean),
    );
  }
  return null;
}
