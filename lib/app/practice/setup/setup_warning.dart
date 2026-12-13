// Pure Dart (no platform channel): the hint logic reads it too.

/// One-line setup warnings (`parcalar/ses.md` §7: rivals found these traps
/// late). Only what was actually detected is reported.
enum SetupWarning {
  /// iOS Mic Mode is Voice Isolation: the instrument is filtered as noise.
  voiceIsolation,

  /// iOS Mic Mode is Wide Spectrum: room sound is boosted.
  wideSpectrum,

  /// A wired headset microphone is the input, not the phone's.
  headsetMic,

  /// A Bluetooth headset microphone is the input (narrow band, processed).
  bluetoothMic,
}
