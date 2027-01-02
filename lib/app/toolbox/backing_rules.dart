/// OS-43 — when a play-along backing may sound while the app checks the
/// player. The phone's microphone hears its own speaker, so a backing that
/// reaches it would be judged as if the player had played it.
library;

import '../practice/setup/audio_environment.dart';
import 'package:ostinato_audio/ostinato_audio.dart' show AudioRoute;

/// Why the player is not checked while the backing sounds.
enum BackingLimit {
  /// The player asked for no check.
  checkNotAsked,

  /// The sound may reach the microphone, or it cannot be ruled out: phone
  /// speaker, Bluetooth (a speaker and a headset look alike), USB, a line
  /// output, or nothing known about the output.
  needsWiredHeadphones,

  /// A Bluetooth microphone is the input.
  bluetoothMicrophone,
}

final class BackingDecision {
  const BackingDecision._(this.limit);

  /// Null when the player is checked over the backing.
  final BackingLimit? limit;

  bool get checksPlayer => limit == null;
}

/// Output ports that only a listener's ears hear. `LineOut` is left out: it
/// may feed a loudspeaker.
const _headphonePorts = {
  'ios': {'Headphones'},
  'android': {'TYPE_WIRED_HEADSET', 'TYPE_WIRED_HEADPHONES'},
};

/// The backing itself may always sound; this decides whether the app may
/// judge the player over it. Ask again whenever the audio route changes:
/// pulled headphones put the speaker back.
BackingDecision decideBacking(
  AudioEnvironment environment, {
  required bool wantsCheck,
}) {
  if (!wantsCheck) {
    return const BackingDecision._(BackingLimit.checkNotAsked);
  }
  final headphones = _headphonePorts[environment.platform] ?? const <String>{};
  final outputs = environment.outputPorts;
  if (outputs.isEmpty || !outputs.every(headphones.contains)) {
    return const BackingDecision._(BackingLimit.needsWiredHeadphones);
  }
  final bluetoothInput = environment.inputPorts.any(
    (p) => mapPlatformInput(environment.platform, p) == AudioRoute.bluetooth,
  );
  return BackingDecision._(
    bluetoothInput ? BackingLimit.bluetoothMicrophone : null,
  );
}
