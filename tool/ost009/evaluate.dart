// OST-009 düzeneği — bir kaydın olaylarını ürün yolundan geçirip olay başına
// sonuç üretir. Motor YALNIZ [EngineFn] ile çağrılır (engine.dart).
//
// Tanımlar (rapora ve protokole aynen geçer):
//  • AKORT: ürünün akort ekranı gibi 250 ms'de bir, yuvarlanan `tunerBufferMs`
//    uzunluğundaki tampon (pluck anından sonraki ticker'lar). İlk "sayı
//    gösteren" okuma (measured | inTune) = ilk güvenli okuma. Olay başına
//    TEK sayı (ilk güvenli okuma) esas alınır: olaylar bağımsız gözlemdir.
//  • NOTA (pratik yargısı): `judgeNote`, ürünün pencere kuruluşuyla
//    (`NoteWindow.forNote`), yakalama süzgeci `ClickBandReject` ile.
//    Yanlış hedef denemesi: AYNI ses, beklenen nota ±1 ve ±12 yarım ton.
//  • NOTA (gözlem): `GuitarPitchObserver` v2, 8192 örnek, 350 ms ticker.
//  • ONSET: `noteAttacks` perdeli nota (süzülmüş sinyalde), ±50 ms eşleşme.
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ostinato/app/tuner/tuner_analysis.dart' show tunerBufferMs;

import 'engine.dart';
import 'manifest.dart';
import 'metrics.dart';

/// Tek kanallı, [-1, 1] aralığında ses.
final class Audio {
  const Audio(this.samples, this.sampleRate);
  final Float64List samples;
  final int sampleRate;

  int msToIndex(double ms) => (ms * sampleRate / 1000).round();
  double indexToMs(int i) => i * 1000 / sampleRate;
}

/// Oda tabanı (dBFS) ve yöntem etiketi.
typedef RoomFloor = ({double db, String method});

/// Ürünün canlı kalibrasyonunu taklit eder: S bölümü varsa o aralığın ilk
/// 1000 ms'inde ≈23 ms'lik parçaların RMS dB medyanı (tuner_controller.dart
/// :279-296); yoksa tüm kaydın 50 ms'lik parça RMS dB'sinin %10 yüzdeliği
/// (eski tekrar aracı, tool/guitar_single_note_replay.dart:24-31).
RoomFloor roomFloorFor(
  Audio a, {
  double? silenceStartMs,
  double? silenceEndMs,
}) {
  double chunkDb(int from, int len) {
    var e = 0.0;
    for (var i = from; i < from + len; i++) {
      e += a.samples[i] * a.samples[i];
    }
    final rms = math.sqrt(e / len);
    return 20 * math.log(math.max(rms, 1e-9)) / math.ln10;
  }

  if (silenceStartMs != null && silenceEndMs != null) {
    final from = a.msToIndex(silenceStartMs);
    final to = math.min(
      a.msToIndex(math.min(silenceEndMs, silenceStartMs + 1000)),
      a.samples.length,
    );
    const chunk = 1024;
    final levels = <double>[];
    for (var i = from; i + chunk <= to; i += chunk) {
      levels.add(chunkDb(i, chunk));
    }
    if (levels.isNotEmpty) {
      // Ürünle aynı medyan: HearingMonitor.floorOf → sıralı[len ~/ 2].
      levels.sort();
      return (db: levels[levels.length ~/ 2], method: 'S bölümü medyanı');
    }
  }
  final chunk = (a.sampleRate * 0.05).round();
  final levels = <double>[];
  for (var i = 0; i + chunk <= a.samples.length; i += chunk) {
    levels.add(chunkDb(i, chunk));
  }
  levels.sort();
  return (
    db: levels.isEmpty ? -160 : levels[(0.10 * (levels.length - 1)).round()],
    method: 'tüm kayıt p10 (yedek)',
  );
}

/// Pratik yolunun yakalama süzgeci (CaptureBuffer.push ile aynı sınıf).
Float64List practiceFiltered(Audio a) {
  final x = Float64List.fromList(a.samples);
  ClickBandReject(a.sampleRate).process(x);
  return x;
}

// ---------------------------------------------------------------- AKORT

/// Akort sonucunun hedefe göre sınıfı (referans centten).
enum BandClass { tuned, mid, off }

const double kBandTunedMaxCents = 2;
const double kBandOffMinCents = 8;

BandClass bandClassOf(double refCents) => refCents.abs() <= kBandTunedMaxCents
    ? BandClass.tuned
    : refCents.abs() >= kBandOffMinCents
    ? BandClass.off
    : BandClass.mid;

final class TuningResult {
  const TuningResult({
    required this.recordingId,
    required this.eventId,
    required this.type,
    required this.refCents,
    required this.bandClass,
    required this.safe,
    required this.ticks,
    this.firstSafeMs,
    this.readoutKind,
    this.readoutCents,
    this.stringRight,
    this.direction,
    this.endKind,
  });

  final String recordingId, eventId;
  final EventType type;

  /// Güvenli okuma çıkmadıysa son tick'teki okuma türü (ret nedeni); aksi null.
  final String? endKind;
  final double refCents;
  final BandClass bandClass;

  /// En az bir güvenli okuma (sayı gösteren) üretildi mi.
  final bool safe;
  final int ticks;
  final double? firstSafeMs;
  final TunerReadoutKind? readoutKind;
  final double? readoutCents;
  final bool? stringRight;
  final TuneDirection? direction;

  /// |okunan cent − referans cent| (yalnız güvenli okumada). Otomatik kipte
  /// ürün BAŞKA teli seçtiyse (stringRight == false) cent o telin sapmasıdır,
  /// hedefin değil: hata dağılımına girmez (tel doğruluğu ayrı oranda).
  double? get absErrorCents => readoutCents == null || stringRight == false
      ? null
      : (readoutCents! - refCents).abs();

  /// Ürün (otomatik kipte) hedefin DEĞİL başka bir telin okumasını gösterdi.
  bool get wrongString => safe && stringRight == false;

  /// Bant kararının paydasına girer mi: güvenli okuma VE doğru tel. Yanlış
  /// telde okunan cent başka bir telin sapmasıdır; hedefin bant kararı
  /// değildir (yanlış tel ayrı oranda, A5, ve O3 yanlış hükmünde sayılır).
  bool get inBandDenominator => safe && stringRight != false;

  /// Bant kararı doğru mu: akortlu sınıf → "akortlu"; akortsuz sınıf →
  /// "akortlu değil" ve yön doğru. Orta sınıf ve yanlış tel için null.
  bool? get bandRight {
    if (!inBandDenominator) return null;
    switch (bandClass) {
      case BandClass.tuned:
        return readoutKind == TunerReadoutKind.inTune;
      case BandClass.off:
        if (readoutKind != TunerReadoutKind.measured) return false;
        final want = refCents > 0
            ? TuneDirection.loosen
            : TuneDirection.tighten;
        return direction == want;
      case BandClass.mid:
        return null;
    }
  }

  /// Yanlış "akortlu": referans ≥ 8 c uzakken (doğru telde) "akortlu" denmesi.
  bool get falseInTune =>
      inBandDenominator &&
      bandClass == BandClass.off &&
      readoutKind == TunerReadoutKind.inTune;

  /// Yanlış yön: referans ≥ 8 c uzakken (doğru telde) "akortlu" denmediği
  /// halde yanlış yön (ya da yön göstermeyen okuma) verilmesi.
  bool get wrongDirection =>
      inBandDenominator &&
      bandClass == BandClass.off &&
      !falseInTune &&
      bandRight == false;

  /// O3 "yanlış hüküm" (plan §6): yanlış "akortlu" ∪ yanlış yön ∪ yanlış tel.
  /// Üçü birbirinden ayrıktır (yanlış tel bant payından dışlanır). Çekimserlik
  /// ("emin değilim") yanlış hüküm DEĞİLDİR.
  bool get wrongVerdict => falseInTune || wrongDirection || wrongString;
}

/// Olayın ön ayarı (hücrenin enstrümanından).
TuningPreset presetForInstrument(String instrument) => switch (instrument) {
  'UKU' => TuningPresets.ukuleleStandard,
  'BAS' => TuningPresets.bass4,
  _ => TuningPresets.guitarStandard,
};

TuningResult evaluateTuningEvent(
  Audio a,
  RoomFloor floor,
  ManifestRecording rec,
  ManifestEvent ev,
  EngineFn engine,
) {
  final ref = ev.effectiveRefCents((m) => midiToHz(m));
  if (ref == null) {
    throw ManifestException('kayıt ${rec.id} olay ${ev.id}: referans cent yok');
  }
  final preset = presetForInstrument(rec.cell.instrument);
  final mode = ev.targetMidi == null ? TunerMode.chromatic : TunerMode.auto;
  final bufSamples =
      (tunerBufferMs(preset.instrument.profile) * a.sampleRate / 1000).round();
  final onset = a.msToIndex(ev.refOnsetMs!);
  final ringMs = ev.ringMs ?? 3000;
  var ticks = 0;
  var lastKind = 'tick yok';
  for (var t = 250; t <= ringMs; t += 250) {
    final end = onset + a.msToIndex(t.toDouble());
    if (end > a.samples.length) break;
    final start = math.max(0, end - bufSamples);
    if (end - start < bufSamples ~/ 2) continue;
    ticks++;
    final ans = engine(
      TunerQuery(
        samples: Float64List.sublistView(a.samples, start, end),
        sampleRate: a.sampleRate,
        roomFloorDb: floor.db,
        preset: preset,
        mode: mode,
      ),
    );
    if (ans is! TunerAnswer) {
      throw StateError('motor TunerQuery için TunerAnswer vermedi');
    }
    final r = ans.readout;
    lastKind = r.kind.name;
    if (r.kind == TunerReadoutKind.listening) continue;
    if (r.showsNumber) {
      return TuningResult(
        recordingId: rec.id,
        eventId: ev.id,
        type: ev.type,
        refCents: ref,
        bandClass: bandClassOf(ref),
        safe: true,
        ticks: ticks,
        firstSafeMs: t.toDouble(),
        readoutKind: r.kind,
        readoutCents: r.cents,
        stringRight: ev.targetMidi == null
            ? null
            : r.targetMidi == ev.targetMidi,
        direction: r.direction,
      );
    }
  }
  if (ticks == 0) {
    // Hiç analiz adımı çalışmadı (pencere dosya sonunu aşıyor ya da tampon
    // yarıdan az dolu): bu bir "ret" değil, ölçülemeyen olaydır.
    throw SkipEvent(
      'akort: hiç tick yok (onset ${ev.refOnsetMs} ms, kayıt ${a.samples.length} örnek)',
    );
  }
  return TuningResult(
    recordingId: rec.id,
    eventId: ev.id,
    type: ev.type,
    refCents: ref,
    bandClass: bandClassOf(ref),
    safe: false,
    ticks: ticks,
    endKind: lastKind,
  );
}

// ----------------------------------------------------------------- NOTA

const List<int> kWrongTargetDeltas = [-12, -1, 1, 12];

/// "İzole" nota: önceki ve sonraki referans onset'e uzaklığı en az bu kadar
/// (ms) ya da komşu yok. H1'deki B bölümü (60 bpm → 1000 ms aralık) izoledir;
/// GuitarSet solo hatları çoğunlukla değildir. Sınır, yargı penceresinden
/// (onset + 80 ms'den 320 ms) geniş bir kenar payıdır.
const double kIsolatedGapMs = 600;

bool isIsolatedNote(double? prevGapMs, double? nextGapMs) =>
    (prevGapMs == null || prevGapMs >= kIsolatedGapMs) &&
    (nextGapMs == null || nextGapMs >= kIsolatedGapMs);

final class NoteResult {
  const NoteResult({
    required this.recordingId,
    required this.eventId,
    required this.targetMidi,
    required this.mark,
    required this.wrong,
    required this.observedMidi,
    required this.observationHit,
    required this.observationReason,
    this.prevGapMs,
    this.nextGapMs,
    this.reasonName,
  });

  final String recordingId, eventId;
  final int targetMidi;

  /// "Duyulamadı" kararının nedeni (`HearingReason.name`); başka kararda null.
  final String? reasonName;

  /// Önceki/sonraki referans onset'e uzaklık (ms); null = komşu yok.
  final double? prevGapMs, nextGapMs;

  bool get isolated => isIsolatedNote(prevGapMs, nextGapMs);

  /// Aynı ses için denenen yanlış hedeflerden en az birinde "doğru" denmesi
  /// (birleşik yanlış kabul, N4).
  bool get wrongAccepted => wrong.values.any((m) => m == PracticeMark.correct);

  /// Yanlış ret: doğru hedefte "farklı nota" (N2).
  bool get wrongRejected => mark == PracticeMark.differentNote;

  /// O3 yanlış hükmü (plan §6): yanlış ret ∪ birleşik yanlış kabul. Payda:
  /// yanlış hedef denenen nota (`wrong` boş değil). "Duyulamadı" hata değildir.
  bool get wrongVerdict => wrongRejected || wrongAccepted;

  /// Doğru hedefle `judgeNote` kararı.
  final PracticeMark mark;

  /// Yanlış hedef denemeleri: delta (yarım ton) → karar.
  final Map<int, PracticeMark> wrong;

  /// Gözlem yolunda ilk gözlem (null = hiç gözlem yok).
  final int? observedMidi;
  final bool observationHit;
  final String observationReason;
}

/// Bir nota olayını pratik yargısından ve gözlem yolundan geçirir.
/// Komşu olaylar (aynı kayıtta, nota/ritim) pencere kısıtını belirler.
NoteResult evaluateNoteEvent(
  Audio a,
  Float64List filtered,
  RoomFloor floor,
  ManifestRecording rec,
  ManifestEvent ev,
  EngineFn engine, {
  required GuitarObservationConfig observationConfig,
  JudgeConfig judge = const JudgeConfig(),
}) {
  final sorted = [
    for (final e in rec.events)
      if (e.type == EventType.note || e.type == EventType.rhythm) e,
  ]..sort((x, y) => x.refOnsetMs!.compareTo(y.refOnsetMs!));
  final idx = sorted.indexWhere((e) => e.id == ev.id);
  final prev = idx > 0 ? sorted[idx - 1] : null;
  final next = idx + 1 < sorted.length ? sorted[idx + 1] : null;
  int us(double ms) => (ms * 1000).round();
  final expectedUs = us(ev.refOnsetMs!);
  final prevGapUs = prev == null ? null : us(ev.refOnsetMs! - prev.refOnsetMs!);
  final nextGapUs = next == null ? null : us(next.refOnsetMs! - ev.refOnsetMs!);
  final durationUs = ev.durationMs != null
      ? ev.durationMs! * 1000
      : (nextGapUs ?? 1000000);
  final w = NoteWindow.forNote(
    expectedUs: expectedUs,
    durationUs: durationUs,
    prevGapUs: prevGapUs,
    nextGapUs: nextGapUs,
    config: judge,
  );
  final rate = a.sampleRate;
  int idxOf(int tUs, int startUs) => ((tUs - startUs) * rate / 1e6).round();
  final fromUs = w.searchFromUs - 100000;
  final from = math.max(0, (fromUs * rate / 1e6).round());
  final to = (w.readyAtUs * rate / 1e6).round();
  if (to > filtered.length) {
    throw SkipEvent(
      'dosya sonu: pencere ${w.readyAtUs} µs, kayıt ${filtered.length} örnek',
    );
  }
  final slice = Float64List.sublistView(filtered, from, to);
  final sliceStartUs = (from * 1e6 / rate).round();
  NoteJudgeQuery query(int midi) => NoteJudgeQuery(
    NoteJudgeRequest(
      samples: slice,
      sampleRate: rate,
      kind: PracticeEventKind.pitch,
      expectedMidi: midi,
      expectedIndex: idxOf(w.expectedUs, sliceStartUs),
      searchFrom: math.max(0, idxOf(w.searchFromUs, sliceStartUs)),
      searchTo: math.min(slice.length - 1, idxOf(w.searchToUs, sliceStartUs)),
      analysisMs: w.analysisMs,
      roomFloorDb: floor.db,
      config: judge,
    ),
  );
  NoteJudgement judgeFor(int midi) {
    final ans = engine(query(midi));
    if (ans is! NoteJudgeAnswer) {
      throw StateError('motor NoteJudgeQuery için NoteJudgeAnswer vermedi');
    }
    return ans.judgement;
  }

  PracticeMark mark(int midi) => judgeFor(midi).mark;

  final target = ev.targetMidi!;
  final correctJudgement = judgeFor(target);
  final correct = correctJudgement.mark;
  final wrong = <int, PracticeMark>{
    for (final d in kWrongTargetDeltas)
      if (target + d >= 0 && target + d <= 127) d: mark(target + d),
  };

  // Gözlem yolu: 350 ms ticker, 8192 örneklik tampon, bir sonraki atağa dek.
  final cfg = observationConfig;
  final limitMs = next == null
      ? 1500.0
      : math.min(1500.0, next.refOnsetMs! - ev.refOnsetMs!);
  final onsetIdx = a.msToIndex(ev.refOnsetMs!);
  int? observed;
  var reason = 'ticker yok';
  for (
    var t = cfg.analysisIntervalMs;
    t <= limitMs;
    t += cfg.analysisIntervalMs
  ) {
    final end = onsetIdx + a.msToIndex(t.toDouble());
    if (end > a.samples.length) break;
    final start = end - cfg.windowSamples;
    if (start < 0) continue;
    final ans = engine(
      ObserveQuery(
        samples: Float64List.sublistView(a.samples, start, end),
        sampleRate: rate,
        tStartUs: (start * 1e6 / rate).round(),
        roomFloorDb: floor.db,
        config: cfg,
      ),
    );
    if (ans is! ObserveAnswer) {
      throw StateError('motor ObserveQuery için ObserveAnswer vermedi');
    }
    reason = ans.result.reason.name;
    final obs = ans.result.observation;
    if (obs != null) {
      observed = obs.midi;
      break;
    }
  }
  return NoteResult(
    recordingId: rec.id,
    eventId: ev.id,
    targetMidi: target,
    mark: correct,
    wrong: wrong,
    observedMidi: observed,
    observationHit: observed == target,
    observationReason: observed == null ? reason : 'observed',
    reasonName: correct == PracticeMark.couldNotHear
        ? (correctJudgement.reason?.name ?? 'neden yok')
        : null,
    prevGapMs: prev == null ? null : ev.refOnsetMs! - prev.refOnsetMs!,
    nextGapMs: next == null ? null : next.refOnsetMs! - ev.refOnsetMs!,
  );
}

/// Bir olay çözümlenemedi ama kayıt hatalı değil: "atlanan" sayılır
/// (ör. pencere dosya sonunu aşıyor). Çalıştırıcı bunu adıyla sayar.
class SkipEvent implements Exception {
  SkipEvent(this.reason);
  final String reason;
  @override
  String toString() => reason;
}

// ---------------------------------------------------------------- ONSET

/// Bir kaydın onset sonucu: bölge başına eşleşme toplamı.
OnsetCounts evaluateRecordingOnsets(
  Audio a,
  Float64List filtered,
  ManifestRecording rec,
  EngineFn engine, {
  double toleranceMs = 50,
}) {
  final refs = [
    for (final e in rec.events)
      if (e.type == EventType.note || e.type == EventType.rhythm) e.refOnsetMs!,
  ];
  if (refs.isEmpty) return const OnsetCounts.zero();
  final ans = engine(AttackQuery(samples: filtered, sampleRate: a.sampleRate));
  if (ans is! AttackAnswer) {
    throw StateError('motor AttackQuery için AttackAnswer vermedi');
  }
  final det = [for (final i in ans.attacks) a.indexToMs(i)];
  final regions = rec.onsetRegions.isEmpty
      ? [(0.0, a.indexToMs(a.samples.length))]
      : rec.onsetRegions;
  var total = const OnsetCounts.zero();
  for (final (from, to) in regions) {
    total += matchOnsets(
      [
        for (final r in refs)
          if (r >= from && r < to) r,
      ],
      [
        for (final d in det)
          if (d >= from && d < to) d,
      ],
      toleranceMs: toleranceMs,
    );
  }
  return total;
}
