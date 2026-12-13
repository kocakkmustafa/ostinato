// OST-066 R4 dilim 1 · PreciseTuner altın kümesi (Dart oracle → Rust `dsp::precise_tuner`).
// `rust_parity_export.dart`ın PARÇASIDIR (`_Builder`, `_f64`, `sha256Hex`, `_quantize16`,
// `_guard`, `_genSignal` ana dosya ve onset parçasından gelir).
//
// Girdiler: 16 kHz SyntheticString.pluck sinyalleri i16 nicemli (`tuner/<id>.i16`, x = k/32768;
// oracle AYNI nicemli veride koşar) + `gen` girdileri (sıfır, DC, burst gürültü). Hepsi birkaç
// yüz KB; altın küme toplam sınırı 4 MB AYNEN (export_count_test).
//
// Her satır: girdi + tam profil (tüm alanlar) + ölçüm parametreleri → `PreciseTuner.measure`
// sonucu (ret nedeni ya da tüm alanlar + tüm okumalar). Rust profili satırdan kurar.
part of 'rust_parity_export.dart';

const int _tunerSr = 16000;

Map<String, dynamic> _profileJson(PreciseTunerProfile p) => {
  'name': p.name,
  'minHz': p.minHz,
  'maxHz': p.maxHz,
  'readingWindowMs': p.readingWindowMs,
  'defaultB': p.defaultB,
  'maxB': p.maxB,
  'skipAfterAttackMs': p.skipAfterAttackMs,
  'maxSegmentMs': p.maxSegmentMs,
  'readingHopMs': p.readingHopMs,
  'minReadings': p.minReadings,
  'maxPartials': p.maxPartials,
  'maxAnalysisHz': p.maxAnalysisHz,
  'partialSearchCents': p.partialSearchCents,
  'minPartialSnrDb': p.minPartialSnrDb,
  'minPartials': p.minPartials,
  'minPartialsForB': p.minPartialsForB,
  'maxSpreadCents': p.maxSpreadCents,
  'maxPartialResidualCents': p.maxPartialResidualCents,
  'minLevelAboveFloorDb': p.minLevelAboveFloorDb,
  'zeroPadFactor': p.zeroPadFactor,
  'yinThreshold': p.yinThreshold,
  'minPeriodicity': p.minPeriodicity,
  'octaveOddPowerRatio': p.octaveOddPowerRatio,
  'adaptiveWindowPeriods': p.adaptiveWindowPeriods,
  'minReadingWindowMs': p.minReadingWindowMs,
  'maxLateSpreadCents': p.maxLateSpreadCents,
  'adaptiveWindowMinMidi': p.adaptiveWindowMinMidi,
  'lateFraction': p.lateFraction,
  'lateFractionOpen': p.lateFractionOpen,
  'openMaxMidi': p.openMaxMidi,
};

Map<String, dynamic> _measurementJson(TuningMeasurement m) => {
  'f0Hz': m.f0Hz,
  'inharmonicityB': m.inharmonicityB,
  'midi': m.midi,
  'centsFromNearest': m.centsFromNearest,
  'centsFromTarget': m.centsFromTarget,
  'spreadCents': m.spreadCents,
  'fromLateReadings': m.fromLateReadings,
  'attackIndex': m.attackIndex,
  'readings': [
    for (final r in m.readings)
      {
        'f0Hz': r.f0Hz,
        'inharmonicityB': r.inharmonicityB,
        'partials': r.partials,
        'fundamentalFound': r.fundamentalFound,
      },
  ],
};

Map<String, dynamic> _tuner(_Builder b) {
  final inputs = <String, List<double>>{};
  final inputRows = <Map<String, dynamic>>[];
  var fileBytes = 0;

  void addFile(String id, List<double> raw) {
    final q = _quantize16(raw);
    final path = 'tuner/$id.i16';
    b.files[path] = q.bytes;
    fileBytes += q.bytes.length;
    inputs[id] = q.x;
    inputRows.add({
      'id': id,
      'kind': 'file',
      'file': path,
      'sampleRate': _tunerSr,
      'samples': raw.length,
      'sha256File': sha256Hex(q.bytes),
      'sha256F64': sha256Hex(_f64(q.x)),
    });
  }

  void addGen(String id, Map<String, dynamic> spec) {
    final x = _genSignal(spec);
    inputs[id] = x;
    inputRows.add({
      'id': id,
      'kind': 'gen',
      ...spec,
      'sha256F64': sha256Hex(_f64(x)),
    });
  }

  List<double> pluck(
    double f0,
    double seconds, {
    double b = 1e-4,
    double glide = 0,
    double pol = 0,
    int seed = 1,
    double decay = 2.0,
    double pos = 0.2,
  }) => SyntheticString.pluck(
    f0Hz: f0,
    sampleRate: _tunerSr,
    seconds: seconds,
    inharmonicityB: b,
    glideCents: glide,
    polarizationDetuneCents: pol,
    polarizationLevel: pol == 0 ? 0 : 0.5,
    seed: seed,
    fundamentalDecaySeconds: decay,
    pluckPosition: pos,
  );

  addFile('gtr-e2', pluck(82.41, 1.6, b: 1.2e-4, seed: 11));
  addFile('gtr-a2', pluck(110.0, 1.6, b: 1.0e-4, seed: 12));
  addFile('gtr-g3', pluck(196.0, 1.6, b: 8e-5, seed: 13));
  addFile('gtr-e4', pluck(329.63, 1.6, b: 6e-5, seed: 14, decay: 0.9));
  addFile('gtr-e4-glide', pluck(329.63, 1.6, glide: 14, seed: 15, decay: 1.5));
  addFile('gtr-d3-beat', pluck(146.83, 1.6, pol: 6, seed: 16));
  addFile(
    'gtr-a2-noisy',
    SyntheticTone.addNoise(pluck(110.0, 1.6, seed: 23), snrDb: 12),
  );
  addFile(
    'gtr-d3-noisy',
    SyntheticTone.addNoise(pluck(146.83, 1.6, seed: 24), snrDb: 9, seed: 5),
  );
  addFile('uke-a4', pluck(440.0, 1.4, b: 3e-5, seed: 17, decay: 1.2));
  addFile('bass-e1', pluck(41.2, 2.2, b: 2e-4, seed: 18, decay: 3.0));
  addGen('zeros', {
    'generator': 'zeros',
    'sampleRate': _tunerSr,
    'samples': 24000,
  });
  addGen('short-zeros', {
    'generator': 'zeros',
    'sampleRate': _tunerSr,
    'samples': 4000,
  });
  addGen('loud-dc', {
    'generator': 'dc',
    'sampleRate': _tunerSr,
    'samples': 24000,
    'value': 1.5,
  });
  addGen('noise', {
    'generator': 'burst-v1',
    'sampleRate': _tunerSr,
    'samples': 24000,
    'onsetsMs': [50],
    'decay': 0.99999,
    'amp': 0.3,
    'seed': 21,
  });
  addGen('nonfinite', {
    'generator': 'nonfinite-burst-v1',
    'sampleRate': _tunerSr,
    'samples': 24000,
    'onsetsMs': [50],
    'decay': 0.9995,
    'amp': 0.3,
    'seed': 22,
    'nanAt': 3000,
    'infAt': 5000,
  });

  const g = PreciseTunerProfile.guitar;
  const u = PreciseTunerProfile.ukulele;
  const bs = PreciseTunerProfile.bass;
  const strict = PreciseTunerProfile(
    name: 'strict-spread',
    minHz: 60,
    maxHz: 1400,
    readingWindowMs: 400,
    defaultB: 1e-4,
    maxB: 1e-3,
    maxSpreadCents: 0.05,
  );
  final strictNoLate = strict.copyWith(disableLateReadings: true);
  const strictWide = PreciseTunerProfile(
    name: 'strict-spread-wide-late',
    minHz: 60,
    maxHz: 1400,
    readingWindowMs: 400,
    defaultB: 1e-4,
    maxB: 1e-3,
    maxSpreadCents: 0.05,
    maxLateSpreadCents: 60,
    lateFractionOpen: 0.7,
    lateFraction: 0.4,
  );
  const strictFive = PreciseTunerProfile(
    name: 'strict-five-readings',
    minHz: 60,
    maxHz: 1400,
    readingWindowMs: 400,
    defaultB: 1e-4,
    maxB: 1e-3,
    maxSpreadCents: 0.05,
    maxLateSpreadCents: 60,
    readingHopMs: 60,
    maxSegmentMs: 1000,
    minReadings: 3,
  );

  // Az okuma (medyan dalı, <5): uyarlanır pencere kapalı, adım 400 ms.
  const few = PreciseTunerProfile(
    name: 'few-readings',
    minHz: 60,
    maxHz: 1400,
    readingWindowMs: 400,
    defaultB: 1e-4,
    maxB: 1e-3,
    readingHopMs: 400,
    adaptiveWindowPeriods: null,
  );
  const fewStrict = PreciseTunerProfile(
    name: 'few-readings-strict',
    minHz: 60,
    maxHz: 1400,
    readingWindowMs: 400,
    defaultB: 1e-4,
    maxB: 1e-3,
    readingHopMs: 400,
    adaptiveWindowPeriods: null,
    maxSpreadCents: 0.05,
    maxLateSpreadCents: 60,
  );

  final rows = <Map<String, dynamic>>[];
  // Profiller tabloda bir kez (altın küme boyut tavanı): satır `profile` = tablo anahtarı.
  final profileTable = <String, Map<String, dynamic>>{};
  String profileId(PreciseTunerProfile p) {
    final json = _profileJson(p);
    final text = jsonEncode(json);
    for (final e in profileTable.entries) {
      if (jsonEncode(e.value) == text) return e.key;
    }
    final id = 'p${profileTable.length}';
    profileTable[id] = json;
    return id;
  }

  void row(
    String input,
    String variant,
    PreciseTunerProfile p, {
    int? attackIndex,
    double? roomFloorDb,
    double? targetHz,
    double ref = 440,
    int? sampleRate,
  }) {
    final x = inputs[input]!;
    final sr = sampleRate ?? _tunerSr;
    final result = _guard(() {
      final r = PreciseTuner(profile: p, referenceA4Hz: ref).measure(
        x,
        sampleRate: sr,
        attackIndex: attackIndex,
        roomFloorDb: roomFloorDb,
        targetHz: targetHz,
      );
      final m = r.measurement;
      return m == null
          ? {'refusal': r.refusal!.name}
          : {'measured': _measurementJson(m)};
    });
    rows.add({
      'input': input,
      'variant': variant,
      'sampleRate': sr,
      'attackIndex': attackIndex,
      'roomFloorDb': roomFloorDb,
      'targetHz': targetHz,
      'referenceA4Hz': ref,
      'profile': profileId(p),
      'result': result,
    });
  }

  // Gitar: her sinyal varsayılan ve hedefli/atak-indeksli/adaptif kapalı varyantlarla.
  for (final id in ['gtr-e2', 'gtr-a2', 'gtr-g3', 'gtr-e4']) {
    row(id, 'default', g);
    row(id, 'attack0', g, attackIndex: 0);
    row(id, 'no-adaptive', g.copyWith(disableAdaptiveWindow: true));
  }
  row('gtr-e2', 'target', g, targetHz: 82.41);
  row('gtr-a2', 'target', g, targetHz: 110.0);
  row('gtr-e2', 'ref432', g, ref: 432);
  row('gtr-g3', 'adaptive-min-midi-60', g.copyWith(adaptiveWindowMinMidi: 60));
  row('gtr-e4', 'adaptive-min-midi-80', g.copyWith(adaptiveWindowMinMidi: 80));
  row('gtr-a2', 'narrow-analysis', g.copyWith(maxAnalysisHz: 700));
  row('gtr-a2', 'quiet-ok', g, roomFloorDb: -70);
  row('gtr-a2', 'too-quiet', g, roomFloorDb: -5);
  row('gtr-e2', 'negative-attack', g, attackIndex: -100);
  row('gtr-e2', 'late-attack', g, attackIndex: 20000);
  // Kararsız / geç okuma dalları.
  for (final id in ['gtr-e4-glide', 'gtr-d3-beat', 'gtr-e2', 'gtr-g3']) {
    row(id, 'default', g);
    row(id, 'strict', strict);
    row(id, 'strict-no-late', strictNoLate);
    row(id, 'strict-wide-late', strictWide);
    row(id, 'strict-five', strictFive);
  }
  // Temelsiz (alçak kesim), gürültülü ve dar analiz bantlı okumalar.
  for (final id in ['gtr-a2-noisy', 'gtr-d3-noisy']) {
    row(id, 'default', g);
    row(id, 'strict-wide-late', strictWide);
    row(id, 'strict-five', strictFive);
  }
  row('gtr-a2-noisy', 'narrow-300', g.copyWith(maxAnalysisHz: 300));
  row('gtr-d3-noisy', 'narrow-500', g.copyWith(maxAnalysisHz: 500));
  for (final id in ['gtr-e2', 'gtr-a2', 'gtr-e4-glide', 'gtr-d3-beat']) {
    row(id, 'few', few);
    row(id, 'few-strict', fewStrict);
  }
  // Ukulele ve bas.
  row('uke-a4', 'default', u);
  row('uke-a4', 'target', u, targetHz: 440.0);
  row('uke-a4', 'wrong-profile-guitar', g);
  row('bass-e1', 'default', bs);
  row('bass-e1', 'target', bs, targetHz: 41.2);
  row('bass-e1', 'wrong-profile-ukulele', u);
  // Ret yolları.
  for (final id in ['zeros', 'short-zeros', 'loud-dc', 'noise', 'nonfinite']) {
    row(id, 'default', g);
  }
  row('noise', 'target', g, targetHz: 110.0);
  row('zeros', 'room-floor', g, roomFloorDb: -60);

  return {
    'schema': 'ostinato-parity-tuner-1',
    'quantization': 'i16: x = k / 32768; oracle nicemli veride koşar',
    'sampleRate': _tunerSr,
    'inputFileBytes': fileBytes,
    'inputs': inputRows,
    'profiles': profileTable,
    'rows': rows,
  };
}
