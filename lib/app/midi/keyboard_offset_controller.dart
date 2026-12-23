import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:ostinato_audio/ostinato_audio.dart';

import '../audio/audio_capture_channel.dart';
import '../audio/audio_input_controller.dart';
import '../audio/practice_audio_root.dart';
import '../practice/setup/audio_environment.dart';
import '../practice/setup/latency_calibration.dart';
import '../practice/setup/setup_profile_store.dart';
import 'keyboard_offset.dart';
import 'midi_event.dart';
import 'midi_keyboard.dart';

enum KeyboardOffsetPhase { idle, starting, clicking, done, failed }

/// Why no measurement came about, other than the taps themselves.
enum KeyboardOffsetFailure { microphone, keyboardLost, other }

/// O2-162: the short tapping step. The clicks are the metronome of the lessons,
/// because only that stream tells when it sounded, on the clock of the keys; it
/// runs together with the microphone, whose sound is thrown away here.
final class KeyboardOffsetController extends ChangeNotifier {
  KeyboardOffsetController({
    required this.audio,
    required this.keyboard,
    required this.store,
    this.environment = const AudioEnvironmentProbe(),
    this.anchorTimeout = const Duration(milliseconds: 1500),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final AudioInputController audio;
  final MidiKeyboard keyboard;
  final SetupProfileStore store;
  final AudioEnvironmentProbe environment;
  final Duration anchorTimeout;
  final DateTime Function() _now;

  KeyboardOffsetPhase phase = KeyboardOffsetPhase.idle;
  KeyboardOffsetFailure? failure;
  KeyboardOffsetResult? result;

  /// The keyboard that is or was measured.
  MidiSource? source;
  int get keysHeard => _keys.length;

  bool get busy =>
      phase == KeyboardOffsetPhase.starting ||
      phase == KeyboardOffsetPhase.clicking;

  final _subscriptions = <StreamSubscription<Object?>>[];
  final _keys = <int>[];
  CalibrationRoute? _output;
  bool _finishing = false;
  int? _rate;
  int? _anchorUs;
  Completer<int>? _anchor;
  int _run = 0;
  bool _disposed = false;

  /// The sound of the step before is still being closed; a start now would be
  /// refused.
  bool get closing => _closing > 0;
  int _closing = 0;

  Future<void> start(
    MidiSource source, {
    PracticeAudioCaptureAction? captureAction,
  }) async {
    if (busy ||
        closing ||
        _disposed ||
        !keyboard.sources.value.any(source.isSameKeyboard)) {
      captureAction?.retire();
      return;
    }
    ++_run;
    this.source = source;
    failure = null;
    result = null;
    _keys.clear();
    _rate = null;
    _anchorUs = null;
    _anchor = null;
    _output = null;
    _finishing = false;
    _set(KeyboardOffsetPhase.starting);
    keyboard.sources.addListener(_sourcesChanged);
    _subscriptions.addAll([
      audio.chunks.listen(_onChunk),
      audio.status.listen(_onStatus),
      audio.metronomeAnchors.listen((a) {
        final wait = _anchor;
        if (wait != null && !wait.isCompleted) wait.complete(a.anchorUs);
      }),
      keyboard.events.listen((e) {
        if (e is MidiNoteOn &&
            _anchorUs != null &&
            keyboard.sources.value.any((s) => s.id == e.sourceId && _same(s))) {
          _keys.add(e.timeUs);
          notifyListeners();
        }
      }),
    ]);
    await audio.start(
      sampleRate: 48000,
      captureAction: captureAction,
      sessionMode: AudioSessionMode.playAndRecord,
    );
  }

  bool _same(MidiSource s) => source!.isSameKeyboard(s);

  void _sourcesChanged() {
    if (!keyboard.sources.value.any(_same)) {
      _fail(KeyboardOffsetFailure.keyboardLost);
    }
  }

  void _onStatus(AudioSurfaceState s) {
    if (!busy) return;
    switch (s) {
      case AudioPermissionDenied():
        _fail(KeyboardOffsetFailure.microphone);
      case AudioCalibrating():
        // Another output is another offset, and a hole in the sound may be one.
        if (_anchorUs != null) _fail(KeyboardOffsetFailure.other);
      case AudioStarting() || AudioStreaming():
        break;
      case AudioUnavailable() || AudioSetupFailed() || AudioStopped():
        _fail(KeyboardOffsetFailure.other);
    }
  }

  void _onChunk(AudioChunk c) {
    if (!busy || _finishing) return;
    if (_rate == null) {
      _rate = c.sampleRate;
      unawaited(_startClicks(c.sampleRate));
      return;
    }
    final anchor = _anchorUs;
    if (anchor == null) return;
    final chunkEndUs = c.tStartUs + c.samples.length * 1000000 ~/ c.sampleRate;
    final endUs = _clickUs(anchor, kOffsetListenClicks + kOffsetTapClicks - 1);
    // 100 ms more: the last key may still be on its way to Dart.
    if (chunkEndUs > endUs + kOffsetMaxUs + 100000) unawaited(_finish(anchor));
  }

  int _clickUs(int anchorUs, int click) =>
      anchorUs +
      (click * calibrationFramesPerBeat(_rate!) * 1e6 / _rate!).round();

  /// What the clicks sound from, never guessed from the microphone.
  Future<CalibrationRoute?> _readOutput() async =>
      calibrationRouteOf(AudioRoute.unknown, await environment.read());

  Future<void> _startClicks(int rate) async {
    final run = _run;
    final output = await _readOutput();
    if (run != _run || !busy) return;
    if (output == null) return _fail(KeyboardOffsetFailure.other);
    _output = output;
    final click = calibrationClick(rate);
    final wait = _anchor = Completer<int>();
    int? anchor;
    try {
      await audio.startMetronome(
        MetronomeStreamRequest(
          sampleRate: rate,
          framesPerBeat: calibrationFramesPerBeat(rate),
          beatsPerBar: 4,
          accent: click,
          beat: click,
          leadInMs: 300,
        ),
      );
      anchor = await wait.future.timeout(anchorTimeout);
    } on Object {
      anchor = null;
    }
    if (run != _run || !busy) return;
    if (anchor == null) return _fail(KeyboardOffsetFailure.other);
    _anchorUs = anchor;
    _set(KeyboardOffsetPhase.clicking);
  }

  Future<void> _finish(int anchorUs) async {
    _finishing = true;
    final measured = measureKeyboardOffset(
      clicksUs: [
        for (var i = 0; i < kOffsetTapClicks; i++)
          _clickUs(anchorUs, kOffsetListenClicks + i),
      ],
      keysUs: _keys,
      at: _now(),
    );
    var run = _run;
    // Android tells of another microphone, not of another output: look again.
    final output = await _readOutput();
    if (run != _run || _disposed) return;
    final key = keyboardOffsetKey(source!, output);
    if (key == null || output != _output) {
      return _fail(KeyboardOffsetFailure.other);
    }
    run = ++_run;
    _close();
    if (measured is KeyboardOffsetMeasured) {
      try {
        await store.update((p) => p.withKeyboardOffset(key, measured.offset));
      } on Object {
        // An offset that is not kept is an unknown offset.
        if (run == _run) _fail(KeyboardOffsetFailure.other);
        return;
      }
      if (run != _run) return;
    }
    result = measured;
    _set(KeyboardOffsetPhase.done);
  }

  void _fail(KeyboardOffsetFailure why) {
    ++_run;
    failure = why;
    _close();
    _set(KeyboardOffsetPhase.failed);
  }

  /// The person stops the step or leaves the page.
  void cancel() {
    if (!busy) return;
    ++_run;
    _close();
    _set(KeyboardOffsetPhase.idle);
  }

  void _close() {
    keyboard.sources.removeListener(_sourcesChanged);
    for (final s in _subscriptions) {
      unawaited(s.cancel());
    }
    _subscriptions.clear();
    unawaited(_stopAudio());
  }

  Future<void> _stopAudio() async {
    _closing++;
    try {
      await audio.stopMetronome();
      await audio.stop();
    } on Object {
      // The capture close latch reports itself on the next start.
    }
    _closing--;
    if (!_disposed) notifyListeners();
  }

  void _set(KeyboardOffsetPhase next) {
    phase = next;
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    cancel();
    ++_run;
    super.dispose();
  }
}
