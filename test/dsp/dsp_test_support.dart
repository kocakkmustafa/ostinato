// OST-063 R1 (b): `test/dsp` ortak girdi kurucuları, alan-alan karşılaştırıcılar
// ve sahte analizörler. Test dosyası DEĞİLDİR (`_test.dart` soneki yok).
//
// Sonuç türlerinde (`TunerAnalysis`, `NoteJudgement`, `TuningMeasurement`, ...)
// `operator ==` YOK; bu türler Ses alanındadır, `==` eklenemez (SINIR dışı).
// Karşılaştırma bu yüzden ALAN ALAN yapılır.
//
// Girdi kurucuları mevcut testlerden uyarlandı:
// - test/tuner_guidance_test.dart (SyntheticString.pluck ile akort çekimi),
// - packages/ostinato_audio/test/guitar_pitch_observer_test.dart (config + ton),
// - test/guitar_note_observation_test.dart (measureSessionTuning girdisi),
// - test/practice_judge_test.dart (take/request),
// - test/ost_p0_02_sample_rate_test.dart (loopback tıklamalı kayıt).
import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/practice/loop/practice_judge.dart';
import 'package:ostinato/app/practice/loop/practice_marks.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';
import 'package:ostinato/app/practice/setup/latency_calibration.dart';
import 'package:ostinato/app/tuner/tuner_analysis.dart';
import 'package:ostinato/src/dsp/audio_analyzer.dart';
import 'package:ostinato_audio/ostinato_audio.dart';

const int kRate = 44100;

// --- Akort / gözlem / akort ölçümü girdileri ------------------------------

/// Gitar teli çekimi (inharmonisiteli, tohumlu; belirlenimci).
List<double> pluck(double f0, {double pre = .25, double seconds = 1.4}) =>
    SyntheticString.pluck(
      f0Hz: f0,
      sampleRate: kRate,
      seconds: seconds,
      preRollSeconds: pre,
      inharmonicityB: 1e-4,
      seed: 7,
    );

/// Saf sinüs (nota gözlemi için).
List<double> tone(double hz, {double amplitude = .3, int n = 8192}) =>
    List<double>.generate(
      n,
      (i) => amplitude * math.sin(2 * math.pi * hz * i / kRate),
    );

const GuitarSingleNoteConfig kPitchConfig = GuitarSingleNoteConfig(
  windowSize: 4096,
  hopSize: 2048,
  minReliableWindows: 2,
  minHz: 70,
  maxHz: 1200,
  yinThreshold: 0.15,
  minPeriodicity: 0.55,
  minLevelAboveFloorDb: 6,
  attackWindowUs: 100000,
  maxSpreadCents: 35,
  maxCenterErrorCents: 35,
);

const GuitarObservationGuardConfig kGuardConfig = GuitarObservationGuardConfig(
  maxResidualPowerRatio: .15,
  minFundamentalPowerRatio: .08,
  clippingPeak: .995,
  maxClippedFraction: .001,
  harmonicToleranceCents: 20,
  minAnalysisHz: 50,
  maxAnalysisHz: 4000,
  minFftSamples: 4096,
);

// --- Pratik yargısı girdileri (test/practice_judge_test.dart) -------------

const int kJudgeRate = 48000;

double midiHz(int midi) => 440 * math.pow(2, (midi - 69) / 12).toDouble();

/// 1,4 sn oda gürültüsü; `midi` verilirse `atMs`de bir çekim eklenir.
Float64List take({
  int? midi,
  int atMs = 400,
  double noise = .002,
  int seed = 3,
}) {
  final out = Float64List((1.4 * kJudgeRate).round());
  final rng = math.Random(seed);
  for (var i = 0; i < out.length; i++) {
    out[i] = (rng.nextDouble() * 2 - 1) * noise;
  }
  if (midi != null) {
    final p = SyntheticString.pluck(
      f0Hz: midiHz(midi),
      sampleRate: kJudgeRate,
      seconds: .9,
      seed: seed,
    );
    final at = atMs * kJudgeRate ~/ 1000;
    for (var i = 0; i < p.length && at + i < out.length; i++) {
      out[at + i] += p[i];
    }
  }
  return out;
}

NoteJudgeRequest request(
  Float64List x, {
  int? midi = 40,
  PracticeEventKind kind = PracticeEventKind.pitch,
  bool playback = false,
}) => NoteJudgeRequest(
  samples: x,
  sampleRate: kJudgeRate,
  kind: kind,
  expectedMidi: midi,
  expectedIndex: 400 * kJudgeRate ~/ 1000,
  searchFrom: 240 * kJudgeRate ~/ 1000,
  searchTo: 660 * kJudgeRate ~/ 1000,
  analysisMs: 320,
  roomFloorDb: -54,
  playback: playback,
);

// --- Gecikme kalibrasyonu girdileri (test/ost_p0_02_sample_rate_test.dart) -

Float64List noiseBuffer(int n, {int seed = 3, double level = .002}) {
  final r = math.Random(seed);
  return Float64List.fromList(<double>[
    for (var i = 0; i < n; i++) (r.nextDouble() * 2 - 1) * level,
  ]);
}

/// 8 tıklık döngü kaydı; `jitterSamples` ardışık tıklara örnek kayması ekler.
Float64List loopback(
  int rate,
  int lagMs, {
  int anchorUs = 500000,
  List<int>? jitterSamples,
}) {
  final fpb = calibrationFramesPerBeat(rate);
  final click = calibrationClick(rate);
  final s = noiseBuffer(7 * rate);
  final anchor = anchorUs * rate ~/ 1000000;
  for (var k = 0; k < 8; k++) {
    final jitter = jitterSamples == null ? 0 : jitterSamples[k];
    final at = anchor + k * fpb + lagMs * rate ~/ 1000 + jitter;
    for (var i = 0; i < click.length && at + i < s.length; i++) {
      s[at + i] += .3 * click[i];
    }
  }
  return s;
}

CalibrationRecording recording(Float64List s, int rate) => CalibrationRecording(
  samples: s,
  sampleRate: rate,
  startUs: 0,
  anchorUs: 500000,
  framesPerBeat: calibrationFramesPerBeat(rate),
);

/// `DartAudioAnalyzer(offMain:)` için satır içi çalıştırıcı: kapsama ölçümü yalnız
/// ana isolate'ı görür, bu yüzden saf işlev gövdeleri testte burada da koşar.
Future<R> inlineRun<R>(FutureOr<R> Function() computation) async =>
    computation();

// --- Alan-alan karşılaştırıcılar ------------------------------------------

void expectSameTuner(TunerAnalysis actual, TunerAnalysis expected) {
  expect(actual.refusal, expected.refusal);
  expect(actual.reading == null, expected.reading == null);
  expect(actual.reading?.f0Hz, expected.reading?.f0Hz);
  expect(actual.reading?.confident, expected.reading?.confident);
}

void expectSameObservation(
  GuitarNoteObservationResult actual,
  GuitarNoteObservationResult expected,
) {
  expect(actual.reason, expected.reason);
  expect(actual.totalWindows, expected.totalWindows);
  expect(actual.reliableWindows, expected.reliableWindows);
  expect(actual.observation == null, expected.observation == null);
  expect(actual.observation?.hz, expected.observation?.hz);
  expect(actual.observation?.midi, expected.observation?.midi);
  expect(
    actual.observation?.centsFromCenter,
    expected.observation?.centsFromCenter,
  );
}

void expectSameTuning(TuningMeasurement? actual, TuningMeasurement? expected) {
  expect(actual == null, expected == null);
  if (actual == null || expected == null) return;
  expect(actual.f0Hz, expected.f0Hz);
  expect(actual.inharmonicityB, expected.inharmonicityB);
  expect(actual.midi, expected.midi);
  expect(actual.centsFromNearest, expected.centsFromNearest);
  expect(actual.spreadCents, expected.spreadCents);
  expect(actual.centsFromTarget, expected.centsFromTarget);
  expect(actual.fromLateReadings, expected.fromLateReadings);
  expect(actual.attackIndex, expected.attackIndex);
  expect(actual.readings.length, expected.readings.length);
  for (var i = 0; i < actual.readings.length; i++) {
    expect(actual.readings[i].f0Hz, expected.readings[i].f0Hz);
    expect(
      actual.readings[i].inharmonicityB,
      expected.readings[i].inharmonicityB,
    );
    expect(actual.readings[i].partials, expected.readings[i].partials);
    expect(
      actual.readings[i].fundamentalFound,
      expected.readings[i].fundamentalFound,
    );
  }
}

void expectSameJudgement(NoteJudgement actual, NoteJudgement expected) {
  expect(actual.mark, expected.mark);
  expect(actual.reason, expected.reason);
  expect(actual.attackIndex, expected.attackIndex);
  expect(actual.observedMidi, expected.observedMidi);
  expect(actual.centsFromExpected, expected.centsFromExpected);
}

/// `measuredAt` saat damgasıdır (iki çağrıda farklıdır); geri kalan alanlar eşit.
void expectSameLatency(
  LatencyCalibrationResult actual,
  LatencyCalibrationResult expected,
) {
  expect(actual.runtimeType, expected.runtimeType);
  if (actual is LatencyMeasured && expected is LatencyMeasured) {
    expect(actual.latency.roundTripUs, expected.latency.roundTripUs);
    expect(actual.latency.spreadUs, expected.latency.spreadUs);
    expect(actual.latency.heardClicks, expected.latency.heardClicks);
    expect(actual.latency.totalClicks, expected.latency.totalClicks);
  } else if (actual is LatencyNotHeard && expected is LatencyNotHeard) {
    expect(actual.heardClicks, expected.heardClicks);
  } else if (actual is LatencyUnsteady && expected is LatencyUnsteady) {
    expect(actual.spreadUs, expected.spreadUs);
  }
}

// --- Sahte analizörler -----------------------------------------------------

/// Beş yöntem de verilen hatayı fırlatır (Rust sınırından çıkan hata/panik taklidi).
class ThrowingAnalyzer implements AudioAnalyzer {
  ThrowingAnalyzer(this.error);
  final Object error;
  int calls = 0;

  Never _boom() {
    calls++;
    throw error;
  }

  @override
  Future<TunerAnalysis> analyzeTuner(
    List<double> samples,
    int sampleRate,
    double roomFloorDb,
    PreciseTunerProfile profile,
  ) async => _boom();

  @override
  Future<GuitarNoteObservationResult> observeNote(
    List<double> samples,
    int sampleRate,
    int tStartUs,
    double roomFloorDb, {
    required GuitarSingleNoteConfig pitch,
    required GuitarObservationGuardConfig guard,
  }) async => _boom();

  @override
  Future<TuningMeasurement?> measureTuning(
    List<double> samples,
    int sampleRate,
    int tStartUs,
    double roomFloorDb,
  ) async => _boom();

  @override
  Future<NoteJudgement> judgeNote(NoteJudgeRequest request) async => _boom();

  @override
  Future<LatencyCalibrationResult> estimateLatency(
    CalibrationRecording recording,
  ) async => _boom();
}

/// Her yöntem sabit, Dart sonucundan FARKLI bir değer döndürür (Rust başarı yolu).
class SentinelAnalyzer implements AudioAnalyzer {
  static const TunerAnalysis tuner = TunerAnalysis.refused(
    TunerRefusal.tooQuiet,
  );
  static const GuitarNoteObservationResult note = GuitarNoteObservationResult(
    reason: GuitarSingleNoteReason.tooQuiet,
    totalWindows: 0,
    reliableWindows: 0,
  );
  static const TuningMeasurement tuning = TuningMeasurement(
    f0Hz: 110,
    inharmonicityB: 1e-4,
    midi: 45,
    centsFromNearest: 0,
    spreadCents: 1,
    readings: <TunerReading>[],
  );
  static const NoteJudgement judgement = NoteJudgement(PracticeMark.correct);
  static const LatencyNotHeard latency = LatencyNotHeard(99);
  int calls = 0;

  @override
  Future<TunerAnalysis> analyzeTuner(
    List<double> samples,
    int sampleRate,
    double roomFloorDb,
    PreciseTunerProfile profile,
  ) async {
    calls++;
    return tuner;
  }

  @override
  Future<GuitarNoteObservationResult> observeNote(
    List<double> samples,
    int sampleRate,
    int tStartUs,
    double roomFloorDb, {
    required GuitarSingleNoteConfig pitch,
    required GuitarObservationGuardConfig guard,
  }) async {
    calls++;
    return note;
  }

  @override
  Future<TuningMeasurement?> measureTuning(
    List<double> samples,
    int sampleRate,
    int tStartUs,
    double roomFloorDb,
  ) async {
    calls++;
    return tuning;
  }

  @override
  Future<NoteJudgement> judgeNote(NoteJudgeRequest request) async {
    calls++;
    return judgement;
  }

  @override
  Future<LatencyCalibrationResult> estimateLatency(
    CalibrationRecording recording,
  ) async {
    calls++;
    return latency;
  }
}

/// Beş yöntemi küçük, hızlı girdilerle çağırır (yan etkisiz; sonuç atılır).
Future<void> exerciseAll(AudioAnalyzer a) async {
  await a.analyzeTuner(
    List<double>.filled(100, 0),
    kRate,
    -90,
    PreciseTunerProfile.guitar,
  );
  await a.observeNote(
    List<double>.filled(100, 0),
    kRate,
    0,
    -90,
    pitch: kPitchConfig,
    guard: kGuardConfig,
  );
  await a.measureTuning(const <double>[], kRate, 0, -90);
  await a.judgeNote(request(take(), playback: true));
  await a.estimateLatency(recording(noiseBuffer(7 * kRate), kRate));
}
