import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:ostinato_audio/ostinato_audio.dart';

import '../audio/audio_capture_channel.dart';
import '../audio/audio_continuity.dart';
import '../audio/audio_input_controller.dart';
import '../audio/practice_audio_root.dart';
import '../practice/loop/metronome.dart';
import 'voice_judge.dart';

enum VoicePhase {
  idle,
  starting,

  /// Silent beats before the first note; the room level is read meanwhile.
  countIn,
  singing,

  /// The line has ended by itself.
  finished,
  permissionDenied,
  permissionDeniedPermanent,

  /// This device or input cannot be followed: the screen offers its fallback.
  unsupportedInput,
  unavailable,
}

/// Beats per minute, and beats in a bar.
typedef VoiceTrackerClick = ({double bpm, int perBar});

/// The pitch line of a singing voice, on the microphone path of the tuner
/// (`lib/app/audio/`). Sound lives only in a small buffer in memory and is
/// zeroed when dropped; nothing is recorded, stored or sent. The clock of the
/// line is the clock of the sound, so what is seen and what is compared agree.
final class VoiceTracker extends ChangeNotifier {
  VoiceTracker({AudioSource? source})
    : _source = source ?? AudioInputController(),
      _ownsSource = source == null {
    if (_source case final AudioInputController own) {
      unawaited(own.refreshCloseState().then((_) => _notify()));
    }
  }

  static const int sampleRate = 44100;
  static const int routeResolveMs = 2000;

  /// Without an answer of the click by then the line goes on in silence.
  static const Duration clickTimeout = Duration(seconds: 2);

  /// Readings are taken at half the rate, over 46 ms every 12 ms. Twice as
  /// long, a reading mixed the slide into a note with the note, and a short
  /// note had too few of them (O2-157).
  static const int _window = 1024;
  static const int _hop = 256;

  /// From C2 to C6. The lower end stays above 60 Hz: the hum of the mains is
  /// no voice. A sung vowel can hide its note behind a strong second or third
  /// partial, so its multiples are looked at (O2-157).
  static final YinPitchSource _yin = YinPitchSource(
    minHz: 63,
    maxHz: 1100,
    deeperMultiple: true,
  );

  final AudioSource _source;
  final bool _ownsSource;
  final _continuity = AudioContinuity();
  StreamSubscription<AudioChunk>? _chunks;
  StreamSubscription<AudioSurfaceState>? _status;

  VoicePhase phase = VoicePhase.idle;

  /// Seconds from the first beat; negative while counting in.
  double now = 0;
  final List<VoicePoint> _curve = [];
  List<VoicePoint> get curve => List.unmodifiable(_curve);

  double _countIn = 0;
  double? _length;
  final List<double> _half = [];
  final List<double> _room = [];

  /// Readings of the count-in that had a pitch.
  int _roomPitched = 0;
  double? _carry;
  int? _firstUs;
  int _halfStart = 0;
  VoiceTrackerClick? _click;

  /// When the first click is heard, on the clock of the sound; the line starts
  /// there, not at the first chunk.
  int? _clickUs;
  bool _clickAsked = false;
  int _run = 0;
  bool _active = false, _routeKnown = false, _disposed = false;

  bool get isActive => _active;
  bool get canStart {
    final source = _source;
    return !_disposed &&
        !_active &&
        (source is! AudioInputController || source.captureGateReady);
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _clear() {
    _half
      ..fillRange(0, _half.length, 0)
      ..clear();
    _room.clear();
    _roomPitched = 0;
    _carry = null;
    _firstUs = null;
    _halfStart = 0;
    _continuity.reset();
  }

  /// [length]: seconds of the line; null runs until [stop].
  Future<void> start({
    required double countIn,
    double? length,
    VoiceTrackerClick? click,
    PracticeAudioCaptureAction? captureAction,
  }) async {
    if (!canStart) {
      captureAction?.retire();
      return;
    }
    _clear();
    _curve.clear();
    _countIn = countIn;
    _length = length;
    // Only the app's own microphone can play a click while it listens.
    _click = _source is AudioInputController ? click : null;
    _clickAsked = false;
    _clickUs = null;
    _run++;
    now = -countIn;
    _routeKnown = false;
    _active = true;
    phase = VoicePhase.starting;
    _notify();
    _status ??= _source.status.listen(_onStatus);
    _chunks ??= _source.chunks.listen(_onChunk);
    if (_source case final AudioInputController own) {
      await own.start(
        sampleRate: sampleRate,
        captureAction: captureAction,
        sessionMode: _click == null
            ? AudioSessionMode.recordOnly
            : AudioSessionMode.playAndRecord,
      );
    } else {
      captureAction?.retire();
      await _source.start(sampleRate: sampleRate);
    }
  }

  /// The stop button, leaving the screen, or the end of a free task. The curve
  /// stays for the comparison.
  Future<void> stop() async {
    if (!_active) return;
    _close(VoicePhase.idle);
    _notify();
  }

  void _close(VoicePhase end) {
    _active = false;
    _clear();
    phase = end;
    unawaited(_source.stop().catchError((Object _) {}).whenComplete(_notify));
  }

  void _onStatus(AudioSurfaceState status) {
    if (_disposed || !_active) return;
    switch (status) {
      case AudioCalibrating(:final route):
        if (route == AudioRoute.unknown) {
          _routeKnown = false;
        } else if (route == AudioRoute.speaker) {
          _routeKnown = true;
        } else {
          _close(VoicePhase.unsupportedInput);
        }
      case AudioPermissionDeniedPermanent():
        _close(VoicePhase.permissionDeniedPermanent);
      case AudioPermissionDeniedRetriable():
        _close(VoicePhase.permissionDenied);
      case AudioUnavailable() || AudioSetupFailed():
        _close(VoicePhase.unavailable);
      case AudioStopped():
        // Somebody else took the sound away: the line is not whole.
        _curve.clear();
        _close(VoicePhase.unavailable);
      case AudioStarting() || AudioStreaming():
        return;
    }
    _notify();
  }

  void _onChunk(AudioChunk chunk) {
    if (!_active || _disposed) return;
    final rate = chunk.sampleRate;
    if ((rate != 44100 && rate != 48000) ||
        chunk.samples.isEmpty ||
        chunk.clockDomain != AudioClockDomain.monotonic ||
        chunk.samples.any((v) => !v.isFinite || v.abs() > 1) ||
        _continuity.observe(
              startUs: chunk.tStartUs,
              sampleRate: rate,
              sampleCount: chunk.samples.length,
            ) ==
            AudioContinuityResult.invalid) {
      _close(VoicePhase.unavailable);
      _notify();
      return;
    }
    if (!_routeKnown) {
      // The route comes a moment after the start; the count-in waits for it.
      _firstUs ??= chunk.tStartUs;
      if (chunk.tStartUs - _firstUs! > routeResolveMs * 1000) {
        _close(VoicePhase.unsupportedInput);
        _notify();
      }
      return;
    }
    if (_click case final click?) {
      if (!_clickAsked) {
        _clickAsked = true;
        unawaited(_startClick(click, rate));
      }
      // The line starts with the first click.
      if (phase == VoicePhase.starting && _clickUs == null) return;
    }
    if (phase == VoicePhase.starting) {
      phase = VoicePhase.countIn;
      _firstUs = _clickUs;
    }
    final first = _firstUs ??= chunk.tStartUs;
    final half = rate / 2;
    // A gap in the sound: what was before it belongs to another moment.
    final at = ((chunk.tStartUs - first) * half / 1000000).round();
    if ((at - _halfStart - _half.length).abs() > half * .05) {
      _half.clear();
      _carry = null;
      _halfStart = at;
    }
    for (final v in chunk.samples) {
      if (_carry case final c?) {
        _half.add((c + v) / 2);
        _carry = null;
      } else {
        _carry = v;
      }
    }
    while (_half.length >= _window) {
      _read(_half.sublist(0, _window), half.round());
      _half
        ..fillRange(0, _hop, 0)
        ..removeRange(0, _hop);
      _halfStart += _hop;
    }
    now =
        (chunk.tStartUs - first) / 1000000 +
        chunk.samples.length / rate -
        _countIn;
    final length = _length;
    if (length != null && now >= length + .5) {
      _close(VoicePhase.finished);
    } else if (now >= 0) {
      phase = VoicePhase.singing;
    }
    _notify();
  }

  Future<void> _startClick(VoiceTrackerClick click, int rate) async {
    final run = _run;
    final own = _source as AudioInputController;
    final plan = MetronomePlan(
      bpm: click.bpm,
      sampleRate: rate,
      beatsPerBar: click.perBar,
    );
    final clicks = MetronomeClicks.forSampleRate(rate);
    MetronomeAnchor? anchor;
    try {
      // Not waited for when the click cannot start: no error of its own.
      final first = own.metronomeAnchors.first..ignore();
      await own.startMetronome(
        MetronomeStreamRequest(
          sampleRate: rate,
          framesPerBeat: plan.framesPerBeat,
          beatsPerBar: plan.beatsPerBar,
          accent: clicks.accent,
          beat: clicks.beat,
        ),
      );
      anchor = await first.timeout(clickTimeout);
    } on Object {
      // No click: the line and the count-in go on without it.
    }
    if (_disposed || !_active || run != _run) return;
    if (anchor == null) {
      _click = null;
      // One that did start, but told no time, would tick beside the line.
      try {
        await own.stopMetronome();
      } on Object {
        // It was not running.
      }
    } else {
      _clickUs = anchor.anchorUs + anchor.outputLatencyUs;
    }
  }

  void _read(List<double> samples, int rate) {
    final r = _yin.analyze(samples, sampleRate: rate, tStartUs: 0);
    samples.fillRange(0, samples.length, 0);
    final at = (_halfStart + _window / 2) / rate - _countIn;
    if (at < 0) {
      _room.add(r.rmsDb);
      if (r.f0Hz != null) _roomPitched++;
    }
    if (at < -.2) return;
    // Clear, and over the quieter half of the count-in: by 6 dB, so that a tone
    // of the room is not taken for the voice. A room without a tone needs no
    // such distance, a pitch cannot come from it; the phone's own gain makes
    // that room as loud as a low voice (O2-157).
    final quiet = _room.isEmpty
        ? -60.0
        : ([..._room]..sort())[_room.length ~/ 4];
    final over = _room.isNotEmpty && _roomPitched * 4 < _room.length ? 0 : 6;
    final hz = r.f0Hz;
    final heard =
        hz != null && r.rmsDb > math.max(quiet.clamp(-90, -30) + over, -55);
    _curve.add((
      at: at,
      midi: heard ? 69 + 12 * math.log(hz / 440) / math.ln2 : null,
    ));
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _active = false;
    _clear();
    unawaited(_chunks?.cancel());
    unawaited(_status?.cancel());
    unawaited(_source.stop().catchError((Object _) {}));
    if (_source case final AudioInputController own when _ownsSource) {
      unawaited(own.dispose());
    }
    super.dispose();
  }
}
