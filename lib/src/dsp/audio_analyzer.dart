// OST-063 R1 (b): the single seam between product code and the DSP engines.
// R1 ships only the interface, the Dart implementation and the flag-agnostic
// selector; no product caller is wired to it yet (H-13: wiring is R2, with the
// Audio track). Layering is pinned by `test/dsp/dsp_layer_guard_test.dart`:
// this folder imports only the three pure `lib/app` type files listed there,
// never the release policy or any controller, and the selector does NOT read
// the build flag; the composition root passes it in.
import 'dart:async';
import 'dart:isolate';

import 'package:ostinato/app/practice/loop/practice_judge.dart';
import 'package:ostinato/app/practice/setup/latency_calibration.dart';
import 'package:ostinato/app/tuner/tuner_analysis.dart';
import 'package:ostinato/src/dsp/rust_audio_analyzer.dart';
import 'package:ostinato_audio/ostinato_audio.dart';

/// Five analysis jobs the product runs off the UI isolate today. Signatures
/// follow the existing typedefs (`TunerAnalyzer`, the guitar observation
/// controller's `NoteAnalyzer`/`TuningAnalyzer`, the practice `NoteAnalyzer`,
/// `LatencyEstimator`) so a later wiring is one line per call site.
abstract interface class AudioAnalyzer {
  /// Pitch of one tuner buffer (`analyzeTunerBuffer`).
  Future<TunerAnalysis> analyzeTuner(
    List<double> samples,
    int sampleRate,
    double roomFloorDb,
    PreciseTunerProfile profile,
  );

  /// Single-note observation (`GuitarPitchObserver.observe`). Takes the two
  /// package config types, not the controller's `GuitarObservationConfig`,
  /// so this folder never imports the controller file.
  Future<GuitarNoteObservationResult> observeNote(
    List<double> samples,
    int sampleRate,
    int tStartUs,
    double roomFloorDb, {
    required GuitarSingleNoteConfig pitch,
    required GuitarObservationGuardConfig guard,
  });

  /// Precise session tuning over the tuning buffer; null when it declines.
  Future<TuningMeasurement?> measureTuning(
    List<double> samples,
    int sampleRate,
    int tStartUs,
    double roomFloorDb,
  );

  /// Practice verdict for one expected note (`judgeNote`).
  Future<NoteJudgement> judgeNote(NoteJudgeRequest request);

  /// Route latency from a click-loopback recording (`estimateRouteLatency`).
  Future<LatencyCalibrationResult> estimateLatency(
    CalibrationRecording recording,
  );
}

/// Runs a computation away from the UI isolate. Production uses
/// [Isolate.run]; tests may pass an inline runner (code that only runs inside
/// a spawned isolate is invisible to coverage).
typedef OffMain = Future<R> Function<R>(FutureOr<R> Function() computation);

/// Today's behaviour behind the interface: the same pure functions, each in a
/// short-lived isolate so the UI isolate is not blocked.
final class DartAudioAnalyzer implements AudioAnalyzer {
  const DartAudioAnalyzer({OffMain offMain = Isolate.run}) : _offMain = offMain;

  final OffMain _offMain;

  @override
  Future<TunerAnalysis> analyzeTuner(
    List<double> samples,
    int sampleRate,
    double roomFloorDb,
    PreciseTunerProfile profile,
  ) => _offMain(
    () => analyzeTunerBuffer(
      samples,
      sampleRate: sampleRate,
      profile: profile,
      roomFloorDb: roomFloorDb,
    ),
  );

  @override
  Future<GuitarNoteObservationResult> observeNote(
    List<double> samples,
    int sampleRate,
    int tStartUs,
    double roomFloorDb, {
    required GuitarSingleNoteConfig pitch,
    required GuitarObservationGuardConfig guard,
  }) => _offMain(
    () => GuitarPitchObserver(config: pitch, guard: guard).observe(
      samples,
      sampleRate: sampleRate,
      tStartUs: tStartUs,
      roomFloorDb: roomFloorDb,
    ),
  );

  @override
  Future<TuningMeasurement?> measureTuning(
    List<double> samples,
    int sampleRate,
    int tStartUs,
    double roomFloorDb,
  ) => _offMain(() => _measureTuning(samples, sampleRate, roomFloorDb));

  @override
  Future<NoteJudgement> judgeNote(NoteJudgeRequest request) =>
      _offMain(() => _judge(request));

  @override
  Future<LatencyCalibrationResult> estimateLatency(
    CalibrationRecording recording,
  ) => _offMain(() => estimateRouteLatency(recording));
}

// The method `judgeNote` would shadow the top-level function of the same name
// inside the class, so the call goes through this wrapper.
NoteJudgement _judge(NoteJudgeRequest request) => judgeNote(request);

/// Same three lines as `measureSessionTuning` (guitar profile); pinned to it
/// by `audio_analyzer_dart_test.dart`, which compares against the original.
TuningMeasurement? _measureTuning(
  List<double> samples,
  int sampleRate,
  double roomFloorDb,
) {
  if (samples.isEmpty) return null;
  return PreciseTuner(profile: PreciseTunerProfile.guitar)
      .measure(samples, sampleRate: sampleRate, roomFloorDb: roomFloorDb)
      .measurement;
}

/// Builds the Rust-backed analyzer around the Dart one (its fallback).
typedef RustAnalyzerFactory = AudioAnalyzer Function(AudioAnalyzer dart);

/// Picks the engine. Does NOT read any flag: the caller (the composition
/// root) passes the flag's value. Default is closed: the Dart engine, and no
/// Rust object or loader is ever created. The caller keeps the result
/// (the Rust one holds load state).
AudioAnalyzer selectAudioAnalyzer({
  bool rustEnabled = false,
  RustAnalyzerFactory? rustFactory,
}) {
  const dart = DartAudioAnalyzer();
  if (!rustEnabled) return dart;
  return rustFactory?.call(dart) ?? RustAudioAnalyzer(fallback: dart);
}
