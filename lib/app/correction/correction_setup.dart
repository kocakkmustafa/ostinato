import '../audio/audio_input_controller.dart';
import '../ostinato_release_policy.dart';
import 'channel_speech_output.dart';
import 'speech_output.dart';

/// What the practice screen needs for the correction (OS-38). The defaults
/// are what ships; tests replace them.
final class CorrectionSetup {
  const CorrectionSetup({
    this.enabled = ostinatoCorrectionAvailable,
    this.speech = const ChannelSpeechOutput(),
    this.soundCheckAudio,
  });

  /// The spoken correction and the notes beside each other on the result,
  /// and the first-use sound check (release policy flag).
  final bool enabled;

  /// The voice of the phone.
  final SpeechOutput speech;

  /// A made-up microphone for the sound check.
  final AudioInputController Function()? soundCheckAudio;
}
