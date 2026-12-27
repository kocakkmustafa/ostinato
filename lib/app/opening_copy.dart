import 'ostinato_release_policy.dart';
import 'piano/piano_copy.dart';
import 'screens/settings_copy.dart';
import 'screens/v1_home_copy.dart';
import 'sync/progress_sync_copy.dart';
import 'ui_copy.dart';
import 'voice/voice_copy.dart';

/// Which of two texts the screens show: the one for the closed course or the
/// one that waits for its opening (`docs/openings/README.md`). The screens ask
/// here; the texts themselves stay in their copy files.
abstract final class OpeningCopy {
  static UiCopy welcome({List<String> opened = ostinatoOpenedCourses}) {
    return opened.isEmpty ? V1HomeCopy.welcomeBody : V1HomeCopy.welcomeBodyMore;
  }

  static UiCopy homeIntro({List<String> opened = ostinatoOpenedCourses}) {
    return opened.isEmpty ? V1HomeCopy.homeIntro : V1HomeCopy.homeIntroMore;
  }

  static UiCopy startMicrophone({bool voice = ostinatoVoiceAvailable}) {
    return voice ? V1HomeCopy.micBodyVoice : V1HomeCopy.micBody;
  }

  static UiCopy settingsMicrophone({bool voice = ostinatoVoiceAvailable}) {
    return voice ? SettingsCopy.micBodyVoice : SettingsCopy.micBody;
  }

  static UiCopy progressReset({bool voice = ostinatoVoiceAvailable}) {
    return voice
        ? SettingsCopy.progressResetBodyVoice
        : SettingsCopy.progressResetBody;
  }

  /// O2-164: a line of its own under the reset text, so that the texts above
  /// need no edition for each pair of open courses.
  static UiCopy? resetPianoToo({bool piano = ostinatoPianoAvailable}) {
    return piano ? PianoTuningCopy.resetToo : null;
  }

  /// O2-155: the texts of the open voice course name the age answer themselves.
  static UiCopy? resetAgeToo({bool voice = ostinatoVoiceAvailable}) {
    return voice ? null : VoiceCopy.resetAgeToo;
  }

  static UiCopy? copyPianoToo({bool piano = ostinatoPianoAvailable}) {
    return piano ? PianoTuningCopy.copyToo : null;
  }

  static UiCopy resetEverywhere({bool voice = ostinatoVoiceAvailable}) {
    return voice
        ? ProgressSyncCopy.resetEverywhereBodyVoice
        : ProgressSyncCopy.resetEverywhereBody;
  }
}
