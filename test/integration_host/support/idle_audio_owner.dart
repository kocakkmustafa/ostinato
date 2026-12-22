import 'package:flutter/services.dart';

/// The native audio owner of a phone on which nothing listens or plays
/// (`com.yulalab.ostinato/practice_audio_v1`). It answers the bind, the state
/// read and the context fence of a route change, as the Android and iOS owners
/// do when idle. Any request to open audio is an error: the device-free
/// suites never start the microphone or a sound.
final class IdleAudioOwner {
  static const channel = MethodChannel(
    'com.yulalab.ostinato/practice_audio_v1',
  );
  static final _token = 'a' * 32;

  int _context = 0;
  int _revision = 0;

  Map<String, Object?> get _binding => {
    'schemaVersion': 1,
    'ownerToken': _token,
    'engineGeneration': 1,
    'contextGeneration': _context,
    'stateRevision': _revision,
  };

  Map<String, Object?> get _snapshot => {
    ..._binding,
    'activeSide': null,
    'activeLeaseGeneration': null,
    'inputPhase': 'clear',
    'outputPhase': 'clear',
    'videoPhase': 'clear',
    'inputReleased': true,
    'outputReleased': true,
    'videoReleased': true,
    'sessionReleased': true,
    'nativeOperationInFlight': false,
    'requiresExplicitRetry': false,
    'allClear': true,
  };

  Future<Object?> answer(MethodCall call) async {
    switch (call.method) {
      case 'bind':
        return _binding;
      case 'readAllAudioState':
        return _snapshot;
      case 'fenceContext':
        _context++;
        _revision++;
        return {
          'contextGeneration': _context,
          'stateRevision': _revision,
          'status': 'closed',
          'snapshot': _snapshot,
        };
    }
    throw StateError('The device-free run must not open audio: ${call.method}');
  }
}
