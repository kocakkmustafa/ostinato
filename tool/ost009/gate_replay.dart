// OST-009 K6 — eski kanıtın (docs/evidence/production-line/
// guitar-single-note-gate-2026-09-26.json: holdout 47/49, medyan 1,869 c,
// p90 4,637 c) AYNI seçim ve yapılandırmayla yeniden üretimi.
//
// Eski aracın tanımları BİREBİR korunur (tool/guitar_single_note_replay.dart):
//  • pencere: onset + 0,11 s'den 8192 örnek; motor `GuitarSingleNoteEvaluator
//    .evaluate` (config/guitar-single-note-gate.v1.json);
//  • oda tabanı: tüm kaydın 50 ms parçalarının RMS dB %10 yüzdeliği;
//  • "kabul" = karar ≠ noVerdict; cent hatası = |1200·log2(gözlenen Hz /
//    f(annotatedMidi))| (yuvarlanmış hedef değil, JAMS'taki kesirli MIDI);
//  • medyan = sıralı[n ~/ 2]; p90 = sıralı[round(0,9·(n−1))] (enterpolasyonsuz).
// Yeniden üretilemezse fark nedeniyle yazılır: düzenek yolu yanlış çağırıyor
// olabilir, rapora açık nokta olarak girer.
import 'dart:math' as math;

import 'engine.dart';
import 'evaluate.dart';
import 'manifest.dart';
import 'run.dart' show AudioLoader;

GuitarSingleNoteConfig gateConfigFromJson(Map<String, dynamic> m) =>
    GuitarSingleNoteConfig(
      windowSize: m['windowSize'] as int,
      hopSize: m['hopSize'] as int,
      minReliableWindows: m['minReliableWindows'] as int,
      minHz: (m['minHz'] as num).toDouble(),
      maxHz: (m['maxHz'] as num).toDouble(),
      yinThreshold: (m['yinThreshold'] as num).toDouble(),
      minPeriodicity: (m['minPeriodicity'] as num).toDouble(),
      minLevelAboveFloorDb: (m['minLevelAboveFloorDb'] as num).toDouble(),
      attackWindowUs: m['attackWindowUs'] as int,
      maxSpreadCents: (m['maxSpreadCents'] as num).toDouble(),
      maxCenterErrorCents: (m['maxCenterErrorCents'] as num).toDouble(),
    );

/// Eski aracın medyanı: sıralı[n ~/ 2].
double legacyMedian(List<double> values) {
  final v = List<double>.of(values)..sort();
  return v[v.length ~/ 2];
}

/// Eski aracın yüzdeliği: sıralı[round(f·(n−1))].
double legacyPercentile(List<double> values, double fraction) {
  final v = List<double>.of(values)..sort();
  return v[(fraction * (v.length - 1)).round()];
}

final class GateReplayPlayer {
  GateReplayPlayer(this.player);
  final String player;
  int candidates = 0, match = 0, differentNote = 0, noVerdict = 0;
  final Map<String, int> reasons = {};
  final List<double> errors = [];
  int get accepted => match + differentNote;
}

final class GateReplayResult {
  GateReplayResult();
  final Map<String, GateReplayPlayer> players = {};
  final List<double> errors = [];
  int skipped = 0;
  int get candidates => players.values.fold(0, (a, p) => a + p.candidates);
  int get accepted => players.values.fold(0, (a, p) => a + p.accepted);
  double get medianCents => errors.isEmpty ? double.nan : legacyMedian(errors);
  double get p90Cents =>
      errors.isEmpty ? double.nan : legacyPercentile(errors, 0.9);

  /// Seçilen çalgıcıların (ör. holdout 02, 03) adayı, kabulü, medyanı, p90'ı.
  ({int candidates, int accepted, double median, double p90}) splitStats(
    Set<String> ids,
  ) {
    final ps = players.values.where((p) => ids.contains(p.player)).toList();
    final errs = [for (final p in ps) ...p.errors];
    return (
      candidates: ps.fold(0, (a, p) => a + p.candidates),
      accepted: ps.fold(0, (a, p) => a + p.accepted),
      median: errs.isEmpty ? double.nan : legacyMedian(errs),
      p90: errs.isEmpty ? double.nan : legacyPercentile(errs, 0.9),
    );
  }
}

/// [windowSamples]: eski kapıda 8192; [afterOnsetS]: 0,11.
GateReplayResult runGateReplay(
  Manifest manifest, {
  required AudioLoader loadAudio,
  required GuitarSingleNoteConfig config,
  EngineFn engine = productEngine,
  int windowSamples = 8192,
  double afterOnsetS = 0.11,
}) {
  final out = GateReplayResult();
  for (final rec in manifest.recordings) {
    final audio = loadAudio(rec);
    final floor = roomFloorFor(audio).db;
    final pl = out.players.putIfAbsent(
      rec.player ?? '?',
      () => GateReplayPlayer(rec.player ?? '?'),
    );
    for (final ev in rec.events) {
      if (ev.type != EventType.note ||
          ev.annotatedMidi == null ||
          ev.refOnsetMs == null) {
        continue;
      }
      final onsetS = ev.refOnsetMs! / 1000;
      final start = ((onsetS + afterOnsetS) * audio.sampleRate).round();
      if (start + windowSamples > audio.samples.length) {
        out.skipped++;
        continue;
      }
      final ans = engine(
        GateReplayQuery(
          segment: audio.samples.sublist(start, start + windowSamples),
          sampleRate: audio.sampleRate,
          tStartUs: (start * 1000000 / audio.sampleRate).round(),
          expectedMidi: ev.targetMidi!,
          roomFloorDb: floor,
          lastOnsetTUs: (onsetS * 1000000).round(),
          config: config,
        ),
      );
      if (ans is! GateReplayAnswer) {
        throw StateError('motor GateReplayQuery için GateReplayAnswer vermedi');
      }
      final r = ans.result;
      pl.candidates++;
      pl.reasons[r.reason.name] = (pl.reasons[r.reason.name] ?? 0) + 1;
      switch (r.verdict) {
        case GuitarSingleNoteVerdict.match:
          pl.match++;
        case GuitarSingleNoteVerdict.differentNote:
          pl.differentNote++;
        case GuitarSingleNoteVerdict.noVerdict:
          pl.noVerdict++;
      }
      if (r.verdict != GuitarSingleNoteVerdict.noVerdict &&
          r.observedHz != null) {
        final refHz = 440 * math.pow(2, (ev.annotatedMidi! - 69) / 12);
        final err = (1200 * math.log(r.observedHz! / refHz) / math.ln2).abs();
        out.errors.add(err);
        pl.errors.add(err);
      }
    }
  }
  if (out.candidates == 0) {
    throw NothingProcessedException(
      'K6 tekrarı: ${manifest.recordings.length} kayıt, aday 0',
    );
  }
  return out;
}
