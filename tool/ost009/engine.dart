// OST-009 düzeneği — ürün motorunu çağıran TEK işlev.
//
// Düzeneğin geri kalanı (değerlendirici, metrikler, çalıştırıcı) motoru YALNIZ
// [EngineFn] üzerinden çağırır. Üretim yolu [productEngine]'dir ve ürün
// kodunu BİREBİR çağırır (kopya mantık yok):
//   • akort ekranı   → `analyzeTunerBuffer` + `guideTuner`
//     (lib/app/tuner/tuner_analysis.dart:29, tuner_guidance.dart:96)
//   • pratik yargısı → `judgeNote` (lib/app/practice/loop/practice_judge.dart:243)
//   • nota gözlemi   → `GuitarPitchObserver.observe` (v2 yapılandırmasıyla)
//   • onset          → `noteAttacks` (judgeNote'un perdeli notada kullandığı işlev)
//
// Rust kolu R1'de `AudioAnalyzer` arayüzünü getirince bu işlevin gövdesine
// bağlanır; bu dosya arayüz TANIMLAMAZ. Körlük denetimi için test, [EngineFn]
// yerine sabit yanıtlı bir sahte verir.
import 'dart:typed_data';

import 'package:ostinato/app/audio/guitar_note_observation_controller.dart'
    show GuitarObservationConfig;
import 'package:ostinato/app/practice/loop/practice_judge.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart'
    show PracticeEventKind;
import 'package:ostinato/app/tuner/tuner_analysis.dart';
import 'package:ostinato/app/tuner/tuner_guidance.dart';
import 'package:ostinato/app/tuner/tunings.dart';
import 'package:ostinato_audio/ostinato_audio.dart';

export 'package:ostinato/app/audio/guitar_note_observation_controller.dart'
    show GuitarObservationConfig;
export 'package:ostinato/app/practice/loop/practice_judge.dart'
    show
        ClickBandReject,
        JudgeConfig,
        NoteJudgement,
        NoteJudgeRequest,
        NoteWindow;
export 'package:ostinato/app/practice/loop/practice_marks.dart'
    show PracticeMark;
export 'package:ostinato/app/practice/loop/practice_score.dart'
    show PracticeEventKind;
export 'package:ostinato/app/tuner/tuner_guidance.dart'
    show TuneDirection, TunerMode, TunerReadout, TunerReadoutKind;
export 'package:ostinato/app/tuner/tunings.dart'
    show TuningPreset, TuningPresets, midiToHz, hzToMidi;
export 'package:ostinato_audio/ostinato_audio.dart'
    show
        GuitarNoteObservationResult,
        GuitarSingleNoteConfig,
        GuitarSingleNoteResult,
        GuitarSingleNoteVerdict,
        PreciseTunerProfile;

sealed class EngineQuery {
  const EngineQuery();
}

/// Akort ekranının bir analiz adımı: yuvarlanan tamponun son hâli.
final class TunerQuery extends EngineQuery {
  const TunerQuery({
    required this.samples,
    required this.sampleRate,
    required this.roomFloorDb,
    required this.preset,
    required this.mode,
    this.selectedString,
    this.toleranceCents = kDefaultTunerToleranceCents,
  });
  final List<double> samples;
  final int sampleRate;
  final double roomFloorDb;
  final TuningPreset preset;
  final TunerMode mode;
  final int? selectedString;
  final double toleranceCents;
}

/// Pratik yargısı: bir beklenen nota için tek `judgeNote` isteği.
final class NoteJudgeQuery extends EngineQuery {
  const NoteJudgeQuery(this.request);
  final NoteJudgeRequest request;
}

/// Gitar nota gözleminin bir analiz adımı (v2 yapılandırması).
final class ObserveQuery extends EngineQuery {
  const ObserveQuery({
    required this.samples,
    required this.sampleRate,
    required this.tStartUs,
    required this.roomFloorDb,
    required this.config,
  });
  final List<double> samples;
  final int sampleRate;
  final int tStartUs;
  final double roomFloorDb;
  final GuitarObservationConfig config;
}

/// Pratik yolunun atak bulucusu (tüm kayıt üzerinde).
final class AttackQuery extends EngineQuery {
  const AttackQuery({required this.samples, required this.sampleRate});
  final Float64List samples;
  final int sampleRate;
}

/// Eski tek-pencere kapısı (guitar-single-note-gate.v1) tekrarı: yalnız
/// OST-009 K6 "47/49 · 1,869 c" yeniden üretimi içindir.
final class GateReplayQuery extends EngineQuery {
  const GateReplayQuery({
    required this.segment,
    required this.sampleRate,
    required this.tStartUs,
    required this.expectedMidi,
    required this.roomFloorDb,
    required this.lastOnsetTUs,
    required this.config,
  });
  final List<double> segment;
  final int sampleRate;
  final int tStartUs;
  final int expectedMidi;
  final double roomFloorDb;
  final int lastOnsetTUs;
  final GuitarSingleNoteConfig config;
}

sealed class EngineAnswer {
  const EngineAnswer();
}

final class TunerAnswer extends EngineAnswer {
  const TunerAnswer(this.readout);
  final TunerReadout readout;
}

final class NoteJudgeAnswer extends EngineAnswer {
  const NoteJudgeAnswer(this.judgement);
  final NoteJudgement judgement;
}

final class ObserveAnswer extends EngineAnswer {
  const ObserveAnswer(this.result);
  final GuitarNoteObservationResult result;
}

final class AttackAnswer extends EngineAnswer {
  const AttackAnswer(this.attacks);
  final List<int> attacks;
}

final class GateReplayAnswer extends EngineAnswer {
  const GateReplayAnswer(this.result);
  final GuitarSingleNoteResult result;
}

/// Motoru çağıran TEK işlevin türü.
typedef EngineFn = EngineAnswer Function(EngineQuery query);

/// Üretim motoru: ürün kodunu birebir çağırır.
EngineAnswer productEngine(EngineQuery q) {
  switch (q) {
    case TunerQuery():
      final a = analyzeTunerBuffer(
        q.samples,
        sampleRate: q.sampleRate,
        profile: q.preset.instrument.profile,
        roomFloorDb: q.roomFloorDb,
      );
      return TunerAnswer(
        guideTuner(
          mode: q.mode,
          preset: q.preset,
          reading: a.reading,
          refusal: a.refusal,
          selectedString: q.selectedString,
          toleranceCents: q.toleranceCents,
        ),
      );
    case NoteJudgeQuery():
      return NoteJudgeAnswer(judgeNote(q.request));
    case ObserveQuery():
      return ObserveAnswer(
        GuitarPitchObserver(
          config: q.config.pitch,
          guard: q.config.guard,
        ).observe(
          q.samples,
          sampleRate: q.sampleRate,
          tStartUs: q.tStartUs,
          roomFloorDb: q.roomFloorDb,
        ),
      );
    case AttackQuery():
      return AttackAnswer(
        noteAttacks(q.samples, q.sampleRate, PracticeEventKind.pitch),
      );
    case GateReplayQuery():
      return GateReplayAnswer(
        GuitarSingleNoteEvaluator(config: q.config).evaluate(
          q.segment,
          sampleRate: q.sampleRate,
          tStartUs: q.tStartUs,
          expectedMidi: q.expectedMidi,
          roomFloorDb: q.roomFloorDb,
          lastOnsetTUs: q.lastOnsetTUs,
        ),
      );
  }
}
