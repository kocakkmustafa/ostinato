// OST-009 düzeneği — olay sonuçlarını hücre tablosuna (cihaz × enstrüman ×
// ortam × kaynak) toplar: sayılar, Wilson GA'ları, küme bootstrap GA'ları.
//
// Tanımlar (rapor ve protokolle aynı):
//  • Oran GA'sı: Wilson %95 (olaylar bağımsız sayılır; küme etkisi için yüzdeliklerde
//    küme bootstrap kullanılır).
//  • Yüzdelik GA'sı: kayıt (alış) düzeyinde küme bootstrap, 10.000 çekim, tohum
//    `kBootstrapSeed`.
//  • Akort "ret" = güvenli (sayı gösteren) okuma üretilemeyen olay payı;
//    "yanlış akortlu" = |ref| ≥ 8 c olan ve güvenli okuması olan olaylarda
//    "akortlu" denen pay.
import 'engine.dart';
import 'evaluate.dart';
import 'manifest.dart';
import 'metrics.dart';

/// Tablo kimliği: hücre + kaynak adı.
final class TableKey implements Comparable<TableKey> {
  const TableKey(this.cell, this.source);
  final CellKey cell;
  final String source;

  @override
  int compareTo(TableKey o) {
    final c = cell.compareTo(o.cell);
    return c != 0 ? c : source.compareTo(o.source);
  }

  @override
  bool operator ==(Object o) =>
      o is TableKey && o.cell == cell && o.source == source;

  @override
  int get hashCode => Object.hash(cell, source);
}

/// Bir koşunun ham çıktısı (aggregate girdisi).
final class EvalOutput {
  EvalOutput();

  final Map<String, ManifestRecording> recordings = {};
  final List<TuningResult> tuning = [];
  final List<NoteResult> notes = [];
  final Map<String, OnsetCounts> onsets = {};
  final List<({String recording, String event, String reason})> skipped = [];
  final List<({String recording, String event, String error})> failed = [];

  int get processedEvents => tuning.length + notes.length;
  int get processedRecordings => {
    ...tuning.map((r) => r.recordingId),
    ...notes.map((r) => r.recordingId),
    ...onsets.keys,
  }.length;
}

Map<String, Object?> _rate(int s, int n) => wilson95(s, n).toJson();

int _clusters(Iterable<String> recordingIds) => recordingIds.toSet().length;

Map<String, Object?> _tuningBlock(List<TuningResult> rs) {
  final safe = rs.where((r) => r.safe).toList();
  final byRec = <String, List<double>>{};
  final timeByRec = <String, List<double>>{};
  for (final r in safe) {
    // Başka tel seçilen olayın cent'i hedefin hatası değildir (bkz. TuningResult).
    final e = r.absErrorCents;
    if (e != null) byRec.putIfAbsent(r.recordingId, () => []).add(e);
    timeByRec.putIfAbsent(r.recordingId, () => []).add(r.firstSafeMs!);
  }
  final retReasons = <String, int>{};
  for (final r in rs.where((r) => !r.safe)) {
    final k = r.endKind ?? 'bilinmiyor';
    retReasons[k] = (retReasons[k] ?? 0) + 1;
  }
  Map<String, Object?> pct(Map<String, List<double>> m, double q) =>
      percentileCi(m.values.toList(), q).toJson();
  final tuned = safe.where((r) => r.bandClass == BandClass.tuned).toList();
  final off = safe.where((r) => r.bandClass == BandClass.off).toList();
  final mid = safe.where((r) => r.bandClass == BandClass.mid).toList();
  final withString = safe.where((r) => r.stringRight != null).toList();
  return {
    'olay': rs.length,
    'kume': _clusters(rs.map((r) => r.recordingId)),
    'guvenli_okuma': safe.length,
    'ret': _rate(rs.length - safe.length, rs.length),
    'ret_nedeni_(son_okuma_turu)':
        (retReasons.entries.toList()..sort((a, b) => a.key.compareTo(b.key)))
            .fold<Map<String, int>>({}, (m, e) => m..[e.key] = e.value),
    'mutlak_hata_cent': {
      'medyan': pct(byRec, 0.5),
      'p90': pct(byRec, 0.9),
      'p95': pct(byRec, 0.95),
    },
    'ilk_guvenli_okuma_ms': {
      'p50': pct(timeByRec, 0.5),
      'p95': pct(timeByRec, 0.95),
    },
    'bant': {
      'akortlu_sinif_(|ref|<=2c)': {
        'n': tuned.length,
        'akortlu_denen': _rate(
          tuned.where((r) => r.bandRight == true).length,
          tuned.length,
        ),
      },
      'akortsuz_sinif_(|ref|>=8c)': {
        'n': off.length,
        'dogru_hukum_(akortlu_degil+yon_dogru)': _rate(
          off.where((r) => r.bandRight == true).length,
          off.length,
        ),
        'yanlis_akortlu': _rate(
          off.where((r) => r.falseInTune).length,
          off.length,
        ),
        // Yön yanlış ya da ölçüm yerine başka sınıf: "akortlu" değil ama
        // doğru yönü de göstermeyen karar (en zararlı akort hatası).
        'yanlis_yon': _rate(
          off.where((r) => !r.falseInTune && r.bandRight == false).length,
          off.length,
        ),
      },
      'orta_sinif_(2<|ref|<8c)': {
        'n': mid.length,
        'akortlu_denen': _rate(
          mid.where((r) => r.readoutKind == TunerReadoutKind.inTune).length,
          mid.length,
        ),
      },
    },
    'tel_dogru': _rate(
      withString.where((r) => r.stringRight == true).length,
      withString.length,
    ),
  };
}

Map<String, Object?> _noteJudgeBlock(List<NoteResult> rs) {
  int count(PracticeMark m) => rs.where((r) => r.mark == m).length;
  Map<String, Object?> wrong(int d) {
    final with_ = rs.where((r) => r.wrong.containsKey(d)).toList();
    return _rate(
      with_.where((r) => r.wrong[d] == PracticeMark.correct).length,
      with_.length,
    );
  }

  // Birleşik yanlış kabul: AYNI ses için denenen yanlış hedeflerden EN AZ
  // BİRİNDE "doğru" denmesi; payda = yanlış hedef denenen nota sayısı (aynı
  // sesi paylaşan denemeler bağımsız sayılmaz). OST-073 kapısı bunu kullanır.
  final tried = rs.where((r) => r.wrong.isNotEmpty).toList();
  final anyAccepted = tried
      .where((r) => r.wrong.values.any((m) => m == PracticeMark.correct))
      .length;
  final couldNot = <String, int>{};
  for (final r in rs.where((r) => r.mark == PracticeMark.couldNotHear)) {
    final k = r.reasonName ?? 'neden yok';
    couldNot[k] = (couldNot[k] ?? 0) + 1;
  }
  return {
    'olay': rs.length,
    'kume': _clusters(rs.map((r) => r.recordingId)),
    'dogru': _rate(count(PracticeMark.correct), rs.length),
    'farkli_nota': _rate(count(PracticeMark.differentNote), rs.length),
    'duyulamadi': _rate(count(PracticeMark.couldNotHear), rs.length),
    'duyulamadi_nedeni':
        (couldNot.entries.toList()..sort((a, b) => a.key.compareTo(b.key)))
            .fold<Map<String, int>>({}, (m, e) => m..[e.key] = e.value),
    'yanlis_kabul_(ayni_ses,_yanlis_hedef)': {
      '-12': wrong(-12),
      '-1': wrong(-1),
      '+1': wrong(1),
      '+12': wrong(12),
    },
    'yanlis_kabul_birlesik': _rate(anyAccepted, tried.length),
  };
}

Map<String, Object?> _noteObservationBlock(List<NoteResult> rs) {
  final hit = rs.where((r) => r.observationHit).length;
  final other = rs
      .where((r) => r.observedMidi != null && !r.observationHit)
      .length;
  final none = rs.where((r) => r.observedMidi == null).length;
  return {
    'olay': rs.length,
    'kume': _clusters(rs.map((r) => r.recordingId)),
    'dogru_gozlem': _rate(hit, rs.length),
    'farkli_gozlem': _rate(other, rs.length),
    'gozlem_yok': _rate(none, rs.length),
  };
}

Map<String, Object?> _onsetBlock(List<OnsetCounts> perRec) {
  final total = perRec.fold(const OnsetCounts.zero(), (a, c) => a + c);
  return {
    'kayit': perRec.length,
    'referans': total.refCount,
    'eslesen': total.matched,
    'kacan': total.missed,
    'fazla': total.extra,
    'F': onsetFCi(perRec).toJson(),
    'hata_ms_mutlak': {
      'medyan': onsetAbsErrorCi(perRec, 0.5).toJson(),
      'p95': onsetAbsErrorCi(perRec, 0.95).toJson(),
    },
  };
}

/// Koşunun hücre tablosunu üretir (JSON'a yazılabilir nesne).
Map<String, Object?> aggregate(EvalOutput out, {required String label}) {
  final keys = <TableKey>{};
  TableKey keyOf(String recId) {
    final r = out.recordings[recId]!;
    return TableKey(r.cell, r.source.name);
  }

  for (final r in out.tuning) {
    keys.add(keyOf(r.recordingId));
  }
  for (final r in out.notes) {
    keys.add(keyOf(r.recordingId));
  }
  for (final id in out.onsets.keys) {
    keys.add(keyOf(id));
  }
  final sorted = keys.toList()..sort();
  final cells = <Map<String, Object?>>[];
  for (final k in sorted) {
    final tun = out.tuning.where((r) => keyOf(r.recordingId) == k).toList();
    final not = out.notes.where((r) => keyOf(r.recordingId) == k).toList();
    final ons = [
      for (final e in out.onsets.entries)
        if (keyOf(e.key) == k) e.value,
    ];
    final recIds = {
      ...tun.map((r) => r.recordingId),
      ...not.map((r) => r.recordingId),
      ...out.onsets.keys.where((id) => keyOf(id) == k),
    };
    final licenses = {
      for (final id in recIds) out.recordings[id]!.source.license,
    };
    cells.add({
      'etiket': label,
      'cihaz': k.cell.device,
      'enstruman': k.cell.instrument,
      'ortam': k.cell.environment,
      'kaynak': k.source,
      'lisans': licenses.toList()..sort(),
      'kayit': recIds.length,
      // Akort (harici cihaz referanslı) ve R tonu (bilinen frekans) AYRI satır.
      if (tun.any((r) => r.type == EventType.tuning))
        'akort': _tuningBlock([
          for (final r in tun)
            if (r.type == EventType.tuning) r,
        ]),
      if (tun.any((r) => r.type == EventType.referenceTone))
        'referans_ton': _tuningBlock([
          for (final r in tun)
            if (r.type == EventType.referenceTone) r,
        ]),
      if (not.isNotEmpty) 'nota_pratik': _noteJudgeBlock(not),
      if (not.isNotEmpty) 'nota_gozlem': _noteObservationBlock(not),
      // Aynı olaylar, komşu notaya uzaklığa göre bölünmüş (izole: ≥ 600 ms).
      if (not.any((r) => r.isolated)) ...{
        'nota_pratik_izole': _noteJudgeBlock([
          for (final r in not)
            if (r.isolated) r,
        ]),
        'nota_gozlem_izole': _noteObservationBlock([
          for (final r in not)
            if (r.isolated) r,
        ]),
      },
      if (not.any((r) => !r.isolated)) ...{
        'nota_pratik_yakin': _noteJudgeBlock([
          for (final r in not)
            if (!r.isolated) r,
        ]),
        'nota_gozlem_yakin': _noteObservationBlock([
          for (final r in not)
            if (!r.isolated) r,
        ]),
      },
      if (ons.isNotEmpty) 'onset': _onsetBlock(ons),
    });
  }
  return {
    'schema': 'ost009-sonuc/1',
    'etiket': label,
    'sayim': {
      'islenen_kayit': out.processedRecordings,
      'islenen_olay': {
        'akort_ve_referans_ton': out.tuning.length,
        'nota': out.notes.length,
      },
      'onset_olculen_kayit': out.onsets.length,
      'atlanan': [
        for (final s in out.skipped)
          {'kayit': s.recording, 'olay': s.event, 'neden': s.reason},
      ],
      'hatali': [
        for (final f in out.failed)
          {'kayit': f.recording, 'olay': f.event, 'hata': f.error},
      ],
    },
    'bootstrap': {
      'cekim': kBootstrapIterations,
      'tohum': kBootstrapSeed,
      'kume': 'kayıt (alış)',
    },
    'hucreler': cells,
  };
}
