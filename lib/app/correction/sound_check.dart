import '../practice/setup/latency_calibration.dart';
import '../practice/setup/setup_audio_controller.dart';

/// What the first-use sound check found.
enum SoundFinding {
  /// The microphone may not be used. Stops the check.
  microphoneNotAllowed,

  /// No test sound came through. Stops the check.
  nothingHeard,
  roomLoud,
  roomSomeNoise,

  /// Bluetooth adds delay.
  bluetoothAudio,

  /// The phone speaker: headphones are recommended, not required.
  noHeadphones,
}

const Set<SoundFinding> _stopping = {
  SoundFinding.microphoneNotAllowed,
  SoundFinding.nothingHeard,
};

/// The decisions of the sound check, without a screen.
final class SoundCheck {
  const SoundCheck._(this.findings, {required this.measured});

  /// [floorDb] and [heard] are null while not measured; [route] is null when
  /// the audio route is not known, and then nothing is said about it.
  factory SoundCheck.of({
    required bool microphoneAllowed,
    double? floorDb,
    bool? heard,
    CalibrationRoute? route,
  }) {
    if (!microphoneAllowed) {
      return const SoundCheck._([
        SoundFinding.microphoneNotAllowed,
      ], measured: false);
    }
    final room = floorDb == null ? null : roomNoiseFor(floorDb);
    return SoundCheck._(
      List.unmodifiable([
        if (heard == false) SoundFinding.nothingHeard,
        if (room == RoomNoise.loud) SoundFinding.roomLoud,
        if (room == RoomNoise.some) SoundFinding.roomSomeNoise,
        if (route == CalibrationRoute.bluetooth) SoundFinding.bluetoothAudio,
        if (route == CalibrationRoute.speaker) SoundFinding.noHeadphones,
      ]),
      measured: floorDb != null && heard != null,
    );
  }

  final List<SoundFinding> findings;

  /// Room and microphone were both measured.
  final bool measured;

  /// Nothing stops practising with the microphone. Hints do not stop it.
  bool get ready => measured && !findings.any(_stopping.contains);

  /// The check is offered until it was [ready] once.
  static bool due({required bool passedBefore}) => !passedBefore;
}
