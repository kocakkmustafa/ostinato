// OST-063 R1 (b): Rust-backed analyzer shell. R1 contains NO DSP in Rust: this
// file only loads the bridge once, treats anything that comes out of the Rust
// boundary (error, panic, load failure) as "use the Dart engine", and counts
// those fallbacks. R2 replaces the default `native` with real bridge calls.
// Nothing here logs, stores or sends anything (privacy: audio stays in RAM).
import 'dart:async';

import 'package:ostinato/app/practice/loop/practice_judge.dart';
import 'package:ostinato/app/practice/setup/latency_calibration.dart';
import 'package:ostinato/app/tuner/tuner_analysis.dart';
import 'package:ostinato/src/dsp/audio_analyzer.dart';
import 'package:ostinato/src/rust/frb_generated.dart';
import 'package:ostinato_audio/ostinato_audio.dart';

/// Loads the Rust bridge. Throws when it cannot (missing library, ABI skew).
typedef RustLoader = Future<void> Function();

/// `RustLib` is process-global and refuses a second `init`. Another instance
/// (or other startup code) may already have initialised it, which is a
/// success for this one, not a load failure.
Future<void> _defaultLoader() async {
  // ignore: invalid_use_of_internal_member
  if (RustLib.instance.initialized) return;
  await RustLib.init();
}

/// Decorator: Rust first, Dart on any failure at the boundary.
///
/// * The loader runs once, on the first call; a failed load is remembered
///   (no retry storm) and every call goes to [fallback].
/// * Any thrown object from [native] (including a Rust panic surfaced by the
///   bridge as `PanicException`) is answered by [fallback].
/// * No answer within [answerLimit] counts as a failure, and the bridge is not
///   asked again: one stuck call must not make every later one wait (O2-145).
///   This needs a [native] that works in another isolate; a call that blocks
///   this isolate blocks the timer too.
/// * [fallback]'s own errors are NOT masked: they propagate to the caller.
final class RustAudioAnalyzer implements AudioAnalyzer {
  RustAudioAnalyzer({
    required AudioAnalyzer fallback,
    AudioAnalyzer? native,
    RustLoader? loader,
    this.answerLimit = const Duration(seconds: 2),
  }) : _fallback = fallback,
       _native = native ?? const _NotPortedAnalyzer(),
       _loader = loader ?? _defaultLoader;

  final AudioAnalyzer _fallback;
  final AudioAnalyzer _native;
  final RustLoader _loader;
  final Duration answerLimit;
  Future<bool>? _loaded;
  int _fallbackCount = 0;

  /// Calls answered by the fallback so far (tests and the R7 A/B record).
  int get fallbackCount => _fallbackCount;

  Future<bool> _ensureLoaded() => _loaded ??= _load();

  Future<bool> _load() async {
    try {
      await _loader().timeout(answerLimit);
      return true;
    } on Object {
      return false;
    }
  }

  Future<T> _run<T>(Future<T> Function(AudioAnalyzer analyzer) call) async {
    if (await _ensureLoaded()) {
      try {
        return await call(
          _native,
        ).timeout(answerLimit, onTimeout: () => throw const _NoAnswer());
      } on _NoAnswer {
        _loaded = Future.value(false);
        return _viaFallback(call);
      } on Object {
        return _viaFallback(call);
      }
    }
    return _viaFallback(call);
  }

  Future<T> _viaFallback<T>(Future<T> Function(AudioAnalyzer analyzer) call) {
    _fallbackCount++;
    return call(_fallback);
  }

  @override
  Future<TunerAnalysis> analyzeTuner(
    List<double> samples,
    int sampleRate,
    double roomFloorDb,
    PreciseTunerProfile profile,
  ) => _run((a) => a.analyzeTuner(samples, sampleRate, roomFloorDb, profile));

  @override
  Future<GuitarNoteObservationResult> observeNote(
    List<double> samples,
    int sampleRate,
    int tStartUs,
    double roomFloorDb, {
    required GuitarSingleNoteConfig pitch,
    required GuitarObservationGuardConfig guard,
  }) => _run(
    (a) => a.observeNote(
      samples,
      sampleRate,
      tStartUs,
      roomFloorDb,
      pitch: pitch,
      guard: guard,
    ),
  );

  @override
  Future<TuningMeasurement?> measureTuning(
    List<double> samples,
    int sampleRate,
    int tStartUs,
    double roomFloorDb,
  ) => _run((a) => a.measureTuning(samples, sampleRate, tStartUs, roomFloorDb));

  @override
  Future<NoteJudgement> judgeNote(NoteJudgeRequest request) =>
      _run((a) => a.judgeNote(request));

  @override
  Future<LatencyCalibrationResult> estimateLatency(
    CalibrationRecording recording,
  ) => _run((a) => a.estimateLatency(recording));
}

/// The bridge took the call and did not answer within the limit.
final class _NoAnswer implements Exception {
  const _NoAnswer();
}

/// R1 default `native`: nothing is ported yet, so every call is answered by
/// the Dart fallback. R2 replaces this with the generated bridge calls.
final class _NotPortedAnalyzer implements AudioAnalyzer {
  const _NotPortedAnalyzer();

  static const String _message = 'OST-063 R1: Rust DSP is not ported';

  @override
  Future<TunerAnalysis> analyzeTuner(
    List<double> samples,
    int sampleRate,
    double roomFloorDb,
    PreciseTunerProfile profile,
  ) => throw UnimplementedError(_message);

  @override
  Future<GuitarNoteObservationResult> observeNote(
    List<double> samples,
    int sampleRate,
    int tStartUs,
    double roomFloorDb, {
    required GuitarSingleNoteConfig pitch,
    required GuitarObservationGuardConfig guard,
  }) => throw UnimplementedError(_message);

  @override
  Future<TuningMeasurement?> measureTuning(
    List<double> samples,
    int sampleRate,
    int tStartUs,
    double roomFloorDb,
  ) => throw UnimplementedError(_message);

  @override
  Future<NoteJudgement> judgeNote(NoteJudgeRequest request) =>
      throw UnimplementedError(_message);

  @override
  Future<LatencyCalibrationResult> estimateLatency(
    CalibrationRecording recording,
  ) => throw UnimplementedError(_message);
}
