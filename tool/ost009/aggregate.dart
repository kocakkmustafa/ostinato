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
import 'package:ostinato/app/practice/loop/practice_marks.dart'
    show HearingReason;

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

  /// Oda tabanı yöntemi → kayıt girdisi sayısı (S bölümü medyanı / yedek p10).
  final Map<String, int> floorMethods = {};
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
  // Bant paydası = güvenli okuma VE doğru tel: ürün başka teli seçtiyse okunan
  // cent o telin sapmasıdır, hedefin bant kararı değildir (yanlış tel A5'te ve
  // O3 yanlış hükmünde sayılır).
  final banded = rs.where((r) => r.inBandDenominator).toList();
  final tuned = banded.where((r) => r.bandClass == BandClass.tuned).toList();
  final off = banded.where((r) => r.bandClass == BandClass.off).toList();
  final mid = banded.where((r) => r.bandClass == BandClass.mid).toList();
  final withString = safe.where((r) => r.stringRight != null).toList();
  final wrongInTune = rs.where((r) => r.falseInTune).length;
  final wrongDir = rs.where((r) => r.wrongDirection).length;
  final wrongStr = rs.where((r) => r.wrongString).length;
  final wrongTotal = rs.where((r) => r.wrongVerdict).length;
  return {
    'olay': rs.length,
    'kume': _clusters(rs.map((r) => r.recordingId)),
    'guvenli_okuma': safe.length,
    'bant_paydasi_(guvenli+dogru_tel)': banded.length,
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
        'kume': _clusters(tuned.map((r) => r.recordingId)),
        'akortlu_denen': _rate(
          tuned.where((r) => r.bandRight == true).length,
          tuned.length,
        ),
      },
      'akortsuz_sinif_(|ref|>=8c)': {
        'n': off.length,
        'kume': _clusters(off.map((r) => r.recordingId)),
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
        'kume': _clusters(mid.map((r) => r.recordingId)),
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
    'tel_dogru_kume': _clusters(withString.map((r) => r.recordingId)),
    // O3 "yanlış hüküm" (plan §6): yanlış "akortlu" ∪ yanlış yön ∪ yanlış tel;
    // payda = TÜM akort olayı (ret dahil: çekimserlik hata değildir).
    'yanlis_hukum_(o3)': _rate(wrongTotal, rs.length),
    'yanlis_hukum_dokumu': {
      'yanlis_akortlu': wrongInTune,
      'yanlis_yon': wrongDir,
      'yanlis_tel': wrongStr,
    },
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
  final anyAccepted = tried.where((r) => r.wrongAccepted).length;
  // O3 yanlış hükmü (plan §6): yanlış ret ∪ birleşik yanlış kabul, payda =
  // yanlış hedef denenen nota. İki neden ayrıca dökülür (kesişim: ikisi birden).
  final wrongRej = tried.where((r) => r.wrongRejected).length;
  final wrongVer = tried.where((r) => r.wrongVerdict).length;
  final couldNot = <String, int>{};
  for (final r in rs.where((r) => r.mark == PracticeMark.couldNotHear)) {
    final k = r.reasonName ?? 'neden yok';
    couldNot[k] = (couldNot[k] ?? 0) + 1;
  }
  return {
    'olay': rs.length,
    'kume': _clusters(rs.map((r) => r.recordingId)),
    'hedef_perde': {for (final r in rs) r.targetMidi}.length,
    'yanlis_kabul_perde': {
      for (final r in tried)
        if (r.wrongAccepted) r.targetMidi,
    }.length,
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
    'yanlis_hukum_(o3)': _rate(wrongVer, tried.length),
    'yanlis_hukum_dokumu': {
      'yanlis_ret': wrongRej,
      'yanlis_kabul_birlesik': anyAccepted,
      'ikisi_birden': wrongRej + anyAccepted - wrongVer,
    },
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

const _notSampled = 'secilmedi';

/// O2-068: aynı dosyanın (SHA-256) aynı anındaki aynı hedef koşuda iki kez
/// girilmişse (aynı ya da başka hücrede) sayılır; kararda reddedilir
/// (`verdict.dart`).
int _repeated(
  Iterable<ManifestRecording> cell,
  Iterable<ManifestRecording> run,
) {
  (String, EventType, double, int?) key(ManifestRecording r, ManifestEvent e) =>
      (r.sha256.toLowerCase(), e.type, e.refOnsetMs!, e.targetMidi);
  final times = <(String, EventType, double, int?), int>{};
  for (final r in run) {
    for (final e in r.events) {
      if (e.refOnsetMs == null) continue;
      times.update(key(r, e), (n) => n + 1, ifAbsent: () => 1);
    }
  }
  return [
    for (final r in cell)
      for (final e in r.events)
        if (e.refOnsetMs != null && times[key(r, e)]! > 1) e,
  ].length;
}

/// O2-068: hücrenin TAM paydası. Manifestteki her olay tam bir satırdadır:
/// ölçülen + atlanan + hatalı + seçilmeyen (kayıt başına nota sınırı) = manifest.
Map<String, Object?> _coverage(
  Iterable<ManifestRecording> recs,
  EvalOutput out,
) {
  final ids = {for (final r in recs) r.id};
  final typeOf = {
    for (final r in recs)
      for (final e in r.events) (r.id, e.id): e.type,
  };
  Map<String, Object?> of(EventType t, int measured) {
    final total = typeOf.values.where((x) => x == t).length;
    final skipped = out.skipped
        .where((s) => typeOf[(s.recording, s.event)] == t)
        .length;
    final failed = out.failed
        .where((f) => typeOf[(f.recording, f.event)] == t)
        .length;
    return {
      'manifest': total,
      'olculen': measured,
      'atlanan': skipped,
      'hatali': failed,
      _notSampled: total - measured - skipped - failed,
    };
  }

  int tuned(EventType t) => out.tuning
      .where((r) => ids.contains(r.recordingId) && r.type == t)
      .length;
  final parts = {
    'nota': of(
      EventType.note,
      out.notes.where((r) => ids.contains(r.recordingId)).length,
    ),
    'akort': of(EventType.tuning, tuned(EventType.tuning)),
    'referans_ton': of(EventType.referenceTone, tuned(EventType.referenceTone)),
  };
  parts.removeWhere((_, v) => v['manifest'] == 0);
  final withOnsets = recs.where(
    (r) => r.events.any(
      (e) => e.type == EventType.note || e.type == EventType.rhythm,
    ),
  );
  return {
    ...parts,
    if (withOnsets.isNotEmpty)
      'onset_kayit': {
        'manifest': withOnsets.length,
        'olculen': withOnsets.where((r) => out.onsets.containsKey(r.id)).length,
        'hatali': withOnsets.where((r) => !out.onsets.containsKey(r.id)).length,
      },
  };
}

/// O2-068: başlangıç kayıpları. Bir WAV'ın İLK notası, ayrık notalar ve bağlı
/// çalım ayrı satırdır; bir alışın blokları aynı WAV'ı gösterir, bu yüzden
/// "ilk" kayıt girdisine göre değil dosyaya göre aranır.
Map<String, Object?> _startLosses(List<NoteResult> notes, EvalOutput out) {
  final first = <String, (double, String, String)>{};
  for (final r in out.recordings.values) {
    for (final e in r.events) {
      if (e.type != EventType.note && e.type != EventType.rhythm) continue;
      final old = first[r.path];
      if (old == null || e.refOnsetMs! < old.$1) {
        first[r.path] = (e.refOnsetMs!, r.id, e.id);
      }
    }
  }
  final firstIds = {for (final f in first.values) (f.$2, f.$3)};
  bool isFirst(NoteResult r) => firstIds.contains((r.recordingId, r.eventId));
  Map<String, Object?> row(Iterable<NoteResult> rs) {
    final all = rs.toList();
    final lost = all.where((r) => r.mark == PracticeMark.couldNotHear);
    return {
      'duyulamadi': _rate(lost.length, all.length),
      'atak_bulunamadi': _rate(
        lost.where((r) => r.reasonName == HearingReason.noAttack.name).length,
        all.length,
      ),
    };
  }

  return {
    'dosyanin_ilk_notasi': row(notes.where(isFirst)),
    'ayrik': row(notes.where((r) => !isFirst(r) && r.isolated)),
    'bagli': row(notes.where((r) => !isFirst(r) && !r.isolated)),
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
  // Hiçbir olayı ölçülemeyen hücre de tabloda durur (O2-068).
  for (final s in out.skipped) {
    if (out.recordings.containsKey(s.recording)) keys.add(keyOf(s.recording));
  }
  for (final f in out.failed) {
    if (out.recordings.containsKey(f.recording)) keys.add(keyOf(f.recording));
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
      for (final r in out.recordings.values)
        if (keyOf(r.id) == k) r.source.license,
    };
    cells.add({
      'etiket': label,
      'cihaz': k.cell.device,
      'enstruman': k.cell.instrument,
      'ortam': k.cell.environment,
      'kaynak': k.source,
      'lisans': licenses.toList()..sort(),
      'kayit': recIds.length,
      'kapsam': _coverage(
        out.recordings.values.where((r) => keyOf(r.id) == k),
        out,
      ),
      'yinelenen': _repeated(
        out.recordings.values.where((r) => keyOf(r.id) == k),
        out.recordings.values,
      ),
      // Aynı ses iki telefonun ya da iki koşunun yerine geçemez.
      'ses': {
        for (final r in out.recordings.values)
          if (keyOf(r.id) == k) r.sha256.toLowerCase().substring(0, 16),
      }.toList()..sort(),
      if (not.isNotEmpty) 'baslangic': _startLosses(not, out),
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
      'oda_tabani_yontemi':
          (out.floorMethods.entries.toList()
                ..sort((a, b) => a.key.compareTo(b.key)))
              .fold<Map<String, int>>({}, (m, e) => m..[e.key] = e.value),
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
