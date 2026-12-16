// OST-065 R3-0 · onset altın kümesi (Dart oracle → Rust R3). `rust_parity_export.dart`ın
// PARÇASIDIR (aynı kitaplık: `_Builder`, `_f64`, `sha256Hex`, `ostinato_audio` içe aktarımları
// ana dosyadan gelir). Plan: `ost-065/plan-r3.md` §4; Yönetim kararı 4 (girdi önce SEED'Lİ
// ÜRETEÇTEN; olmazsa i16 nicemli dosya, tavan altın küme toplam 4 MB).
//
// İki girdi türü:
//   gen   — `burst-v1` seed'li deterministik üreteç + basit biçimler (sıfır, DC, dürtü): Rust
//           testi AYNI üreteci yeniden yazar, `sha256F64` ile doğrular; depoda yalnız
//           parametre + beklenen çıktı. Üreteç YALNIZ çarpma/toplama/bit işlemi kullanır
//           (libm yok) → platformlar arası bit eşit (bağımsız Python vektörleriyle sabit).
//   file  — SyntheticString/PhoneChannel/SyntheticTone çıktısı (Rust'ta sentez R5'te): i16
//           nicemli (x = k/32768) `onset/*.i16` dosyası. Oracle AYNI nicemli veride koşar.
//
// `burst-v1` (Rust birebir yeniden yazar):
//   rng: xorshift64*  (x ^= x>>>12; x ^= x<<25; x ^= x>>>27; u = x * 0x2545F4914F6CDD1D, 64 bit sarar;
//        seed 0 → 0x9E3779B97F4A7C15), birim = (u>>>11) * 2^-53  ([0,1) tam f64)
//   her örnek i: noise = 2*birim - 1 ÇEKİLİR (onset olsun olmasın); i bir onset örneğiyse
//        env = amp (onset örneği = (ms * sampleRate) ~/ 1000; aynı örneğe düşen birden çok onset
//        TEK sayılır; `samples` dışı onset örneği yok sayılır); x[i] = (env + 0.001) * noise;
//        env *= decay.
//   Ek belirsizlik notları (Rust yazan için):
//     • rng durumu, çarpımdan ÖNCEKİ x'tir; `x * 0x2545F4914F6CDD1D` yalnız ÇIKTIDIR.
//     • seed negatif olabilir (Dart int işaretli): Rust aynı 64 biti u64 olarak yeniden yorumlar.
//     • `sha256F64` = f64 dizisinin little-endian baytları; NaN bit kalıbı 0x7FF8000000000000.
//     • YALNIZ çarpma/toplama: Rust'ta `mul_add` (FMA) KULLANILMAZ.
part of 'rust_parity_export.dart';

/// `burst-v1` rastgele sayı üreteci (xorshift64*).
class BurstRng {
  BurstRng(int seed)
    // 0x9E3779B97F4A7C15 işaretli 64 bit karşılığı.
    : _s = seed == 0 ? -7046029254386353131 : seed;
  int _s;

  /// Sonraki 64 bit (işaretli int olarak; mantıksal bit düzeni xorshift64*).
  int nextU64() {
    var x = _s;
    x ^= x >>> 12;
    x ^= x << 25;
    x ^= x >>> 27;
    _s = x;
    return x * 0x2545F4914F6CDD1D;
  }

  /// [0, 1) tam f64: üst 53 bit × 2^-53.
  double nextUnit() => (nextU64() >>> 11).toDouble() * 1.1102230246251565e-16;
}

/// `burst-v1` sinyali: gürültü darbeleri (onset'ler) ve üstel sönüm.
List<double> burstSignal({
  required int sampleRate,
  required int samples,
  required List<int> onsetsMs,
  required double decay,
  required double amp,
  required int seed,
}) {
  final rng = BurstRng(seed);
  final starts = {for (final ms in onsetsMs) (ms * sampleRate) ~/ 1000};
  var env = 0.0;
  final out = List<double>.filled(samples, 0);
  for (var i = 0; i < samples; i++) {
    final noise = 2 * rng.nextUnit() - 1;
    if (starts.contains(i)) env = amp;
    out[i] = (env + 0.001) * noise;
    env *= decay;
  }
  return out;
}

// ───────────────────────── yardımcılar ─────────────────────────

/// JSON'a girebilen sayı: sonlu değil → metin ('NaN', 'Infinity', '-Infinity').
Object _n(double v) => v.isFinite ? v : v.toString();

({Uint8List bytes, List<double> x}) _quantize16(List<double> raw) {
  final bd = ByteData(raw.length * 2);
  final x = List<double>.filled(raw.length, 0);
  for (var i = 0; i < raw.length; i++) {
    var k = (raw[i] * 32768).round();
    if (k > 32767) k = 32767;
    if (k < -32768) k = -32768;
    bd.setInt16(i * 2, k, Endian.little);
    x[i] = k / 32768;
  }
  return (bytes: bd.buffer.asUint8List(), x: x);
}

/// Oracle çağrısı: sonuç ya da `dartThrows` (Dart'ın GERÇEK davranışı manifestte kalır).
Map<String, dynamic> _guard(Map<String, dynamic> Function() f) {
  try {
    return f();
  } catch (e) {
    return {'dartThrows': e.runtimeType.toString()};
  }
}

Map<String, dynamic> _detCfg(OnsetDetector d) => {
  'frameMs': d.frameMs,
  'hopMs': d.hopMs,
  'medianWindow': d.medianWindow,
  'deltaAboveMedian': d.deltaAboveMedian,
  'minIntervalUs': d.minIntervalUs,
  'bandCount': d.bandCount,
  'minAnalysisHz': d.minAnalysisHz,
  'maxAnalysisHz': d.maxAnalysisHz,
};

Map<String, dynamic> _locCfg(AttackLocator l) => {
  'minRelativeStrength': l.minRelativeStrength,
  'minRiseDb': l.minRiseDb,
  'bufferStartCandidate': l.bufferStartCandidate,
  'startLoudWithinDb': l.startLoudWithinDb,
  'maxBelowLoudestDb': l.maxBelowLoudestDb,
  'detector': _detCfg(l.detector),
};

List<List<Object>> _onsets(List<Onset> l) => [
  for (final o in l) [o.tUs, o.strength],
];

double _hz(num midi) => 440 * math.pow(2, (midi - 69) / 12).toDouble();

/// `bandEdges` içindeki `(hz / binHz).round()` değerlerinin .5'e en yakın uzaklığı
/// (küçükse libm farkı bandı kaydırabilir; PR gövdesinde raporlanır).
double _minHalfMargin(OnsetDetector d, int sr) {
  final binHz = sr / d.frameSizeFor(sr);
  var m = double.infinity;
  for (var b = 0; b <= d.bandCount; b++) {
    final hz =
        d.minAnalysisHz *
        math.pow(d.maxAnalysisHz / d.minAnalysisHz, b / d.bandCount);
    final v = hz / binHz;
    m = math.min(m, ((v - v.floorToDouble()) - 0.5).abs());
  }
  return m;
}

List<List<Onset>> _slide(
  List<double> z,
  int sr,
  OnsetDetector Function(int window) detector,
  OnsetFrameCache? cache,
  int buffer,
  int step,
) {
  final out = <List<Onset>>[];
  var w = 0;
  for (var t = buffer; t <= z.length; t += step, w++) {
    final a = t - buffer;
    out.add(
      detector(w).detect(
        z.sublist(a, t),
        sampleRate: sr,
        tStartUs: 0,
        absoluteStartSample: a,
        cache: cache,
      ),
    );
  }
  return out;
}

String _onsetsJson(List<List<Onset>> l) => jsonEncode([for (final w in l) _onsets(w)]);

// ───────────────────────── girdi kaydı ─────────────────────────

class _Input {
  _Input(this.id, this.sampleRate, this.x, this.meta);
  final String id;
  final int sampleRate;
  final List<double> x;
  final Map<String, dynamic> meta;
}

/// `gen` girdileri (Rust bunları parametrelerden yeniden üretir).
List<double> _genSignal(Map<String, dynamic> spec) {
  final sr = spec['sampleRate'] as int;
  final n = spec['samples'] as int;
  switch (spec['generator']) {
    case 'burst-v1':
    case 'nonfinite-burst-v1':
      final x = burstSignal(
        sampleRate: sr,
        samples: n,
        onsetsMs: (spec['onsetsMs'] as List).cast<int>(),
        decay: (spec['decay'] as num).toDouble(),
        amp: (spec['amp'] as num).toDouble(),
        seed: spec['seed'] as int,
      );
      if (spec['generator'] == 'nonfinite-burst-v1') {
        x[spec['nanAt'] as int] = double.nan;
        x[spec['infAt'] as int] = double.infinity;
      }
      return x;
    case 'zeros':
      return List<double>.filled(n, 0);
    case 'dc':
      return List<double>.filled(n, (spec['value'] as num).toDouble());
    case 'impulse':
      return List<double>.filled(n, 0)
        ..[spec['index'] as int] = (spec['value'] as num).toDouble();
  }
  throw StateError('bilinmeyen üreteç: ${spec['generator']}');
}

// ───────────────────────── onset bölümü ─────────────────────────

Map<String, dynamic> _onset(_Builder b) {
  final inputs = <_Input>[];
  final inputRows = <Map<String, dynamic>>[];
  var fileBytes = 0;

  void addGen(String id, Map<String, dynamic> spec) {
    final x = _genSignal(spec);
    inputs.add(_Input(id, spec['sampleRate'] as int, x, spec));
    inputRows.add({
      'id': id,
      'kind': 'gen',
      ...spec,
      'sha256F64': sha256Hex(_f64(x)),
    });
  }

  void addFile(String id, int sr, List<double> raw) {
    final q = _quantize16(raw);
    final path = 'onset/$id.i16';
    b.files[path] = q.bytes;
    fileBytes += q.bytes.length;
    inputs.add(_Input(id, sr, q.x, {}));
    inputRows.add({
      'id': id,
      'kind': 'file',
      'file': path,
      'sampleRate': sr,
      'samples': raw.length,
      'sha256File': sha256Hex(q.bytes),
      'sha256F64': sha256Hex(_f64(q.x)),
    });
  }

  // gen: 7 ses hızında burst (1 s) + kenar vakaları (44,1 kHz)
  const rates = [8000, 16000, 22050, 32000, 44100, 48000, 96000];
  for (final sr in rates) {
    addGen('burst-$sr', {
      'generator': 'burst-v1',
      'sampleRate': sr,
      'samples': sr,
      'onsetsMs': [100, 300, 520, 700],
      'decay': sr < 32000 ? 0.999 : 0.9995,
      'amp': 0.5,
      'seed': sr,
    });
  }
  const det0 = OnsetDetector();
  final frame44 = det0.frameSizeFor(44100), hop44 = det0.hopSizeFor(44100);
  for (final (id, n) in [
    ('edge-empty', 0),
    ('edge-frame', frame44),
    ('edge-frame-hop-1', frame44 + hop44 - 1),
    ('edge-frame-hop', frame44 + hop44),
  ]) {
    addGen(id, {
      'generator': 'burst-v1',
      'sampleRate': 44100,
      'samples': n,
      'onsetsMs': [0, 20],
      'decay': 0.999,
      'amp': 0.5,
      'seed': 3,
    });
  }
  addGen('edge-zeros', {'generator': 'zeros', 'sampleRate': 44100, 'samples': 8820});
  addGen('edge-dc', {
    'generator': 'dc',
    'sampleRate': 44100,
    'samples': 8820,
    'value': 0.25,
  });
  addGen('edge-impulse', {
    'generator': 'impulse',
    'sampleRate': 44100,
    'samples': 8820,
    'index': 4410,
    'value': 1.0,
  });
  addGen('edge-nonfinite', {
    'generator': 'nonfinite-burst-v1',
    'sampleRate': 44100,
    'samples': 8820,
    'onsetsMs': [50, 120],
    'decay': 0.999,
    'amp': 0.5,
    'seed': 5,
    'nanAt': 3000,
    'infAt': 5000,
  });

  // file: Dart testlerinin sinyalleri (nicemli)
  const sr44 = 44100, sr48 = 48000;
  for (final f in [65.4, 146.8, 880.0]) {
    addFile(
      'sustain-${_fmt(f)}',
      sr44,
      SyntheticTone.harmonic(f0Hz: f, sampleRate: sr44, seconds: 0.5),
    );
  }
  addFile(
    'sustainhp-65.4',
    sr44,
    SyntheticTone.phoneHighpass(
      SyntheticTone.harmonic(f0Hz: 65.4, sampleRate: sr44, seconds: 0.5),
      sampleRate: sr44,
    ),
  );
  for (final f in [65.4, 880.0]) {
    addFile(
      'notes-${_fmt(f)}',
      sr44,
      SyntheticTone.notesAt(
        onsetSeconds: const [0.2, 0.45, 0.7],
        f0Hz: f,
        sampleRate: sr44,
        totalSeconds: 1.1,
      ),
    );
  }
  const phone = PhoneChannelConfig(
    noise: ChannelNoise.pink,
    snrDb: 35,
    lowCutHz: 100,
    agc: true,
  );
  // e43_arms_test.dart:11-27 (kısaltılmış: 3 × 0,8 s)
  final stream = <double>[];
  for (final (m, seed) in [(45, 1), (52, 2), (57, 3)]) {
    stream.addAll(
      SyntheticString.pluck(
        f0Hz: _hz(m),
        sampleRate: sr48,
        seconds: 0.8,
        preRollSeconds: 0.1,
        seed: seed,
      ),
    );
  }
  addFile('stream-48k', sr48, PhoneChannel.apply(stream, sr48, phone, seed: 4));
  // attack_locator_test.dart:11-41 (seconds 1,6; seed 1 ve 2)
  for (final seed in [1, 2]) {
    addFile('seq-$seed', sr48, _sequence(1.6, seed, phone));
  }
  // attack_locator_test.dart:100-115 (not-off 1,1 s'de; toplam 1,6 s)
  final z = SyntheticString.pluck(
    f0Hz: _hz(64),
    sampleRate: sr48,
    seconds: 1.6,
    seed: 7,
    peak: 0.4,
  );
  final rng = math.Random(7);
  const off = 52800;
  for (var k = off; k < z.length; k++) {
    z[k] *= math.exp(-(k - off) / (0.03 * sr48));
    if (k < off + 480) z[k] += 0.02 * (rng.nextDouble() * 2 - 1);
  }
  addFile('noteoff-48k', sr48, PhoneChannel.apply(z, sr48, phone, seed: 7));
  // attack_locator_test.dart:86-98 (çalmakta olan nota)
  final ring = SyntheticString.pluck(
    f0Hz: _hz(40),
    sampleRate: sr48,
    seconds: 2.2,
    seed: 9,
  );
  addFile('ringing-48k', sr48, ring.sublist(sr48, sr48 + (1.2 * sr48).round()));
  // R3-3: tampon başında YÜKSEK açılan burst'ler (`bufferStartCandidate` / `maxBelowLoudestDb` /
  // `minRelativeStrength` dallarını ayıran satırlar için; yalnız onsetsMs değişir, üreteç aynı).
  for (final (id, on) in [
    ('burst-open-44100', [0, 300, 520, 700]),
    ('burst-open2-44100', [0, 100, 300, 520, 700]),
  ]) {
    addGen(id, {
      'generator': 'burst-v1',
      'sampleRate': 44100,
      'samples': 44100,
      'onsetsMs': on,
      'decay': 0.9995,
      'amp': 0.5,
      'seed': 44100,
    });
  }

  final byId = {for (final i in inputs) i.id: i};

  // ── band_edges ──
  final bandRows = <Map<String, dynamic>>[];
  void bandRow(int sr, OnsetDetector d, String variant) {
    bandRows.add({
      'sampleRate': sr,
      'variant': variant,
      'config': _detCfg(d),
      'frameSize': d.frameSizeFor(sr),
      'hopSize': d.hopSizeFor(sr),
      'edges': d.bandEdges(sr),
      'minHalfMargin': _minHalfMargin(d, sr),
    });
  }

  for (final sr in rates) {
    bandRow(sr, det0, 'default');
  }
  bandRow(44100, const OnsetDetector(frameMs: 23), 'frame23');
  bandRow(44100, const OnsetDetector(frameMs: 93), 'frame93');
  bandRow(44100, const OnsetDetector(bandCount: 1), 'bands1');
  bandRow(44100, const OnsetDetector(bandCount: 256), 'bands256');
  bandRow(
    44100,
    const OnsetDetector(minAnalysisHz: 4000, maxAnalysisHz: 40),
    'minGeMax',
  );

  // ── detect ──
  final detectRows = <Map<String, dynamic>>[];
  void detectCase(
    String input,
    String variant,
    OnsetDetector d, {
    int? abs,
    int tStart = 0,
  }) {
    final inp = byId[input]!;
    detectRows.add({
      'input': input,
      'variant': variant,
      'config': _detCfg(d),
      'absoluteStartSample': abs,
      'tStartUs': tStart,
      ..._guard(
        () => {
          'onsets': _onsets(
            d.detect(
              inp.x,
              sampleRate: inp.sampleRate,
              tStartUs: tStart,
              absoluteStartSample: abs,
            ),
          ),
        },
      ),
    });
  }

  for (final inp in inputs) {
    detectCase(inp.id, 'default', det0);
  }
  for (final id in ['burst-44100', 'burst-48000']) {
    final hop = det0.hopSizeFor(byId[id]!.sampleRate);
    detectCase(id, 'abs0', det0, abs: 0);
    detectCase(id, 'abs-neg7', det0, abs: -7);
    detectCase(id, 'abs-hop3+5', det0, abs: hop * 3 + 5);
    detectCase(id, 'abs-neg-hop2', det0, abs: -hop * 2);
    detectCase(id, 'tstart', det0, tStart: 1234567);
  }
  // R3-2: `round` yarı-eşitliği. 48 kHz'de hop=288, frame=2208: merkez = ofset + i·288 + 1104;
  // ofset ≡ 3 (mod 6) iken merkez·1e6/48000 TAM `.5` düşer (Dart `round` sıfırdan uzağa).
  // ofset = (-abs) mod hop → abs=-3 ⇒ 3, abs=-9 ⇒ 9 (ikisi de ≡ 3 mod 6).
  detectCase('burst-48000', 'abs-neg3', det0, abs: -3);
  detectCase('burst-48000', 'abs-neg9', det0, abs: -9);
  // R3-2: refrakter sınırı `tUs - lastTUs < minIntervalUs`. minIntervalUs = ilk iki onset
  // arası TAM fark `g` iken ikincisi KALIR (`g < g` yanlış), `g + 1` iken DÜŞER.
  final refractoryBase = det0.detect(
    byId['burst-48000']!.x,
    sampleRate: byId['burst-48000']!.sampleRate,
    tStartUs: 0,
  );
  if (refractoryBase.length < 2) {
    throw StateError('refrakter satırı için burst-48000 ≥ 2 onset vermeli');
  }
  final gapUs = refractoryBase[1].tUs - refractoryBase[0].tUs;
  detectCase('burst-48000', 'interval-eq', OnsetDetector(minIntervalUs: gapUs));
  detectCase(
    'burst-48000',
    'interval-eq+1',
    OnsetDetector(minIntervalUs: gapUs + 1),
  );
  for (final (variant, d) in [
    ('frame23', const OnsetDetector(frameMs: 23)),
    ('frame93', const OnsetDetector(frameMs: 93)),
    ('median1', const OnsetDetector(medianWindow: 1)),
    ('median4', const OnsetDetector(medianWindow: 4)),
    ('median31', const OnsetDetector(medianWindow: 31)),
    ('median-huge', const OnsetDetector(medianWindow: 5001)),
    ('bands1', const OnsetDetector(bandCount: 1)),
    ('bands256', const OnsetDetector(bandCount: 256)),
    ('minGeMax', const OnsetDetector(minAnalysisHz: 4000, maxAnalysisHz: 40)),
    ('delta0', const OnsetDetector(deltaAboveMedian: 0)),
    ('interval0', const OnsetDetector(minIntervalUs: 0)),
    ('interval200ms', const OnsetDetector(minIntervalUs: 200000)),
    ('hop3ms', const OnsetDetector(hopMs: 3)),
  ]) {
    detectCase('burst-44100', variant, d);
  }
  detectCase('notes-880', 'frame23', const OnsetDetector(frameMs: 23));
  detectCase('notes-880', 'frame93', const OnsetDetector(frameMs: 93));

  // ── kaydırmalı arabellek + önbellek ──
  final z48 = byId['stream-48k']!.x;
  final buffer = (0.8 * sr48).round(), step = (0.2 * sr48).round();
  final plainSlide = _slide(z48, sr48, (_) => det0, null, buffer, step);
  final cacheMain = OnsetFrameCache();
  final cachedSlide = _slide(z48, sr48, (_) => det0, cacheMain, buffer, step);
  final slidingRows = [
    {
      'input': 'stream-48k',
      'bufferSamples': buffer,
      'stepSamples': step,
      'config': _detCfg(det0),
      'windows': [
        for (var w = 0; w < plainSlide.length; w++)
          {'startSample': w * step, 'onsets': _onsets(plainSlide[w])},
      ],
      'cachedEqualsPlain': _onsetsJson(plainSlide) == _onsetsJson(cachedSlide),
      'hits': cacheMain.hits,
      'misses': cacheMain.misses,
    },
  ];
  final cacheRows = <Map<String, dynamic>>[];
  void cacheCase(
    String variant,
    OnsetFrameCache cache,
    OnsetDetector Function(int) det,
  ) {
    final plain = _slide(z48, sr48, det, null, buffer, step);
    final cached = _slide(z48, sr48, det, cache, buffer, step);
    cacheRows.add({
      'input': 'stream-48k',
      'variant': variant,
      'bufferSamples': buffer,
      'stepSamples': step,
      'maxFrames': cache.maxFrames,
      'windows': [
        for (var w = 0; w < cached.length; w++)
          {'startSample': w * step, 'onsets': _onsets(cached[w])},
      ],
      'cachedEqualsPlain': _onsetsJson(plain) == _onsetsJson(cached),
      'hits': cache.hits,
      'misses': cache.misses,
    });
  }

  cacheCase('maxFrames-16', OnsetFrameCache(maxFrames: 16), (_) => det0);
  cacheCase('maxFrames-1', OnsetFrameCache(maxFrames: 1), (_) => det0);
  const detB12 = OnsetDetector(bandCount: 12);
  cacheCase(
    'param-change',
    OnsetFrameCache(),
    (w) => w.isEven ? det0 : detB12,
  );

  // ── AttackLocator ──
  final attackRows = <Map<String, dynamic>>[];
  void attackCase(
    String input,
    String variant,
    AttackLocator loc,
    int required, {
    int? prefix,
    int? abs,
    bool useCache = false,
  }) {
    final inp = byId[input]!;
    final x = prefix == null ? inp.x : inp.x.sublist(0, prefix);
    attackRows.add({
      'input': input,
      'variant': variant,
      'config': _locCfg(loc),
      'prefixSamples': prefix,
      'absoluteStartSample': abs,
      'useCache': useCache,
      'requiredSamples': required,
      // useCache: attacks() ve lastUsableAttack() TEK önbelleği paylaşır (ikinci çağrı
      // aynı kareleri yeniden kullanır → hits > 0); isabet/ıskalama kaydedilir.
      'sharedCache': useCache,
      ..._guard(() {
        final cache = useCache ? OnsetFrameCache() : null;
        final attacks = loc.attacks(
          x,
          inp.sampleRate,
          absoluteStartSample: abs,
          cache: cache,
        );
        final last = loc.lastUsableAttack(
          x,
          inp.sampleRate,
          requiredSamples: required,
          absoluteStartSample: abs,
          cache: cache,
        );
        return {
          'attacks': attacks,
          'lastUsable': {'required': required, 'value': last},
          if (cache != null) 'hits': cache.hits,
          if (cache != null) 'misses': cache.misses,
        };
      }),
    });
  }

  const loc0 = AttackLocator();
  for (final seed in [1, 2]) {
    attackCase('seq-$seed', 'default', loc0, sr48);
  }
  attackCase('seq-1', 'noBufferStart', const AttackLocator(bufferStartCandidate: false), sr48);
  attackCase('seq-1', 'maxBelow6', const AttackLocator(maxBelowLoudestDb: 6), sr48);
  attackCase('seq-1', 'noRise', const AttackLocator(minRiseDb: null), sr48);
  attackCase('seq-1', 'strong0.5', const AttackLocator(minRelativeStrength: 0.5), sr48);
  attackCase('seq-1', 'abs-cache', loc0, sr48, abs: 0, useCache: true);
  attackCase('seq-2', 'abs-neg7', loc0, sr48, abs: -7);
  attackCase('seq-1', 'required-huge', loc0, 10 * sr48);
  attackCase('noteoff-48k', 'default', loc0, (0.28 * sr48).round());
  attackCase('noteoff-48k', 'noRise', const AttackLocator(minRiseDb: null), (0.28 * sr48).round());
  attackCase('ringing-48k', 'default', loc0, sr48);
  attackCase('ringing-48k', 'short', loc0, sr48, prefix: sr48 ~/ 2);
  attackCase('ringing-48k', 'noBufferStart', const AttackLocator(bufferStartCandidate: false), sr48);
  attackCase('burst-44100', 'default', loc0, 44100 ~/ 4);
  attackCase('edge-zeros', 'default', loc0, 100);
  attackCase('edge-empty', 'default', loc0, 100);

  // R3-3: seçiciliği olan satırlar (mevcut satırların çoğu tüm ayarlarda AYNI sonucu veriyordu;
  // bunlar her bayrağı/eşiği bir sonuç farkına bağlar).
  attackCase('burst-44100', 'req30000', loc0, 30000);
  attackCase('burst-44100', 'req40000', loc0, 40000);
  attackCase('burst-44100', 'rise22', const AttackLocator(minRiseDb: 22), 11025);
  attackCase('burst-44100', 'rise44', const AttackLocator(minRiseDb: 44), 11025);
  attackCase('burst-open-44100', 'default-req11025', loc0, 11025);
  attackCase('burst-open-44100', 'default-req40000', loc0, 40000);
  attackCase(
    'burst-open-44100',
    'noBufferStart-req40000',
    const AttackLocator(bufferStartCandidate: false),
    40000,
  );
  attackCase(
    'burst-open-44100',
    'below1-req40000',
    const AttackLocator(maxBelowLoudestDb: 1),
    40000,
  );
  attackCase(
    'burst-open-44100',
    'below3-req40000',
    const AttackLocator(maxBelowLoudestDb: 3),
    40000,
  );
  attackCase('burst-open-44100', 'rise44', const AttackLocator(minRiseDb: 44), 11025);
  attackCase(
    'burst-open-44100',
    'abs-cache',
    loc0,
    40000,
    abs: 0,
    useCache: true,
  );
  attackCase('burst-open2-44100', 'default-req40000', loc0, 40000);
  attackCase(
    'burst-open2-44100',
    'noBufferStart-req40000',
    const AttackLocator(bufferStartCandidate: false),
    40000,
  );
  attackCase(
    'burst-open2-44100',
    'rel0.9',
    const AttackLocator(minRelativeStrength: 0.9),
    11025,
  );
  attackCase(
    'burst-open2-44100',
    'rel0.6',
    const AttackLocator(minRelativeStrength: 0.6),
    11025,
  );
  attackCase(
    'burst-open2-44100',
    'below1-req40000',
    const AttackLocator(maxBelowLoudestDb: 1),
    40000,
  );

  // R3-3 (gözden geçiren orta bulguları): `_opensLoud` false dalı, `startLoudWithinDb`,
  // `requiredSamples` eşitlik sınırı ve `minRiseDb: null` dalı ayrı satırlarla bağlanır.
  // burst-44100 sessiz açılır (ilk 50 ms ≈ -64,7 dB; en yüksek kare ≈ -14,7 dB): tampon başı
  // adayı EKLENMEMELİ; startLoudWithinDb 60 ise eklenir.
  attackCase('burst-44100', 'req42000-silent-open', loc0, 42000);
  attackCase(
    'burst-44100',
    'req42000-startLoud60',
    const AttackLocator(startLoudWithinDb: 60),
    42000,
  );
  // 44100 − 30429 = 13671: gereken örnek sayısı TAM eşitse seçilir (>=), bir fazlaysa seçilmez.
  attackCase('burst-44100', 'req13671', loc0, 13671);
  attackCase('burst-44100', 'req13672', loc0, 13672);
  // Düşük eşikli algılayıcı: seviyesi DÜŞEN/zayıf yükselen tepeler de algılanır ⇒ minRiseDb
  // süzgeci (varsayılan 0,5; null; 0,56 = 0,57 ile 0,55 arasında) sonucu gerçekten değiştirir.
  const detLow = OnsetDetector(deltaAboveMedian: 0.005);
  attackCase(
    'noteoff-48k',
    'delta0.005-default',
    const AttackLocator(detector: detLow),
    (0.28 * sr48).round(),
  );
  attackCase(
    'noteoff-48k',
    'delta0.005-noRise',
    const AttackLocator(detector: detLow, minRiseDb: null),
    (0.28 * sr48).round(),
  );
  attackCase(
    'noteoff-48k',
    'delta0.005-rise0.56',
    const AttackLocator(detector: detLow, minRiseDb: 0.56),
    (0.28 * sr48).round(),
  );
  const detMid = OnsetDetector(deltaAboveMedian: 0.02);
  attackCase('ringing-48k', 'delta0.02-default', const AttackLocator(detector: detMid), sr48);
  attackCase(
    'ringing-48k',
    'delta0.02-noRise',
    const AttackLocator(detector: detMid, minRiseDb: null),
    sr48,
  );

  final levelRows = <Map<String, dynamic>>[];
  void level(String input, String variant, int index) {
    final inp = byId[input]!;
    levelRows.add({
      'input': input,
      'variant': variant,
      'index': index,
      ..._guard(
        () => {
          'db': _n(AttackLocator.levelRiseDb(inp.x, inp.sampleRate, index)),
        },
      ),
    });
  }

  level('noteoff-48k', 'damping', off);
  level('noteoff-48k', 'start', 0);
  level('noteoff-48k', 'near-end', byId['noteoff-48k']!.x.length - 100);
  level('noteoff-48k', 'negative', -5000);
  level('noteoff-48k', 'past-end', byId['noteoff-48k']!.x.length + 10);
  level('seq-1', 'pluck', (0.1 * sr48).round());
  level('burst-44100', 'onset', 4410);
  // R3-3
  level('burst-44100', 'attack-3929', 3929);
  level('burst-44100', 'attack-12940', 12940);
  level('burst-open-44100', 'start', 0);
  level('burst-open-44100', 'attack-12940', 12940);
  level('burst-open2-44100', 'weak-4194', 4194);
  level('edge-zeros', 'silence', 4000);
  level('burst-44100', 'huge-index', 1 << 62);
  level('burst-44100', 'max-int-wraps', 0x7FFFFFFFFFFFFFFF);

  // ── R3-3: uçtan uca detect → MetronomeAligner (Dart'ın GERÇEK TimingReport'u) ──
  final timingRows = <Map<String, dynamic>>[];
  void timing(
    String input,
    String variant,
    List<int> beatsUs, {
    MetronomeAligner aligner = const MetronomeAligner(),
    int tStartUs = 0,
  }) {
    final inp = byId[input]!;
    final onsets = det0.detect(inp.x, sampleRate: inp.sampleRate, tStartUs: tStartUs);
    final r = aligner.align(onsets: onsets, beatTimesUs: beatsUs);
    timingRows.add({
      'input': input,
      'variant': variant,
      'tStartUs': tStartUs,
      'beatTimesUs': beatsUs,
      'matchWindowMs': aligner.matchWindowMs,
      'biasThresholdMs': aligner.biasThresholdMs,
      'onsetsUs': [for (final o in onsets) o.tUs],
      'report': {
        'deviations': [
          for (final d in r.deviations)
            {'onsetTUs': d.onsetTUs, 'beatTUs': d.beatTUs, 'deviationMs': d.deviationMs},
        ],
        'matchedBeats': r.matchedBeats,
        'totalBeats': r.totalBeats,
        'medianMs': r.medianMs,
        'spreadMs': r.spreadMs,
        'bias': r.bias.name,
        'coverage': r.coverage,
      },
    });
  }

  // Nominal ızgara: vuruşlar 100/300/520/700 ms (üretecin onset anları); algılanan onset'ler
  // merkez kare ofsetiyle biraz GEÇ düşer ⇒ ölçülebilir sapma.
  const grid4 = [100000, 300000, 520000, 700000];
  timing('burst-44100', 'grid4', grid4);
  timing('burst-48000', 'grid4', grid4);
  timing('burst-44100', 'grid4-shifted-start', grid4, tStartUs: 250000);
  timing('burst-44100', 'grid6-unmatched', [100000, 300000, 520000, 700000, 900000, 950000]);
  timing('burst-44100', 'grid-early', [150000, 350000, 570000, 750000]);
  timing('burst-44100', 'tight-window', grid4, aligner: const MetronomeAligner(matchWindowMs: 8));
  timing('burst-44100', 'bias0', grid4, aligner: const MetronomeAligner(biasThresholdMs: 0));
  timing('burst-open2-44100', 'grid5', [0, 100000, 300000, 520000, 700000]);
  timing('edge-zeros', 'no-onsets', grid4);
  timing('burst-44100', 'no-beats', const []);

  // ── çapa: tam uzunluk (nicemsiz) AF-003/AF-005 onsetsUs ↔ fixture JSON ──
  final anchors = <Map<String, dynamic>>[];
  void anchor(String id, List<double> signal) {
    final dart = [
      for (final o in det0.detect(signal, sampleRate: _sr, tStartUs: 0)) o.tUs,
    ];
    final fixture =
        ((jsonDecode(File('fixtures/audio/$id.json').readAsStringSync())
                    as Map<String, dynamic>)['measured']
                as Map<String, dynamic>)['onsetsUs']
            as List;
    anchors.add({
      'id': id,
      'sampleRate': _sr,
      'samples': signal.length,
      'dartOnsetsUs': dart,
      'fixtureOnsetsUs': fixture.cast<int>(),
      'matchesFixture': jsonEncode(dart) == jsonEncode(fixture),
    });
  }

  // make_audio_fixtures.dart (AF-003, AF-005) tanımları AYNEN (`_synth8` ile aynı).
  anchor(
    'AF-003-scale-with-metronome',
    SyntheticTone.notesAt(
      onsetSeconds: const [0.5, 1.0, 1.5, 2.0, 2.5],
      f0Hz: ReferencePitches.c5,
      sampleRate: _sr,
      totalSeconds: 3.2,
    ),
  );
  anchor(
    'AF-005-cello-c2-phone-mic',
    SyntheticTone.phoneHighpass(
      SyntheticTone.harmonic(f0Hz: ReferencePitches.c2, sampleRate: _sr, seconds: 3.0),
      sampleRate: _sr,
    ),
  );

  return {
    'schema': 'ostinato-parity-onset-1',
    'quantization': 'i16: x = k / 32768; oracle nicemli veride koşar',
    'generators': {
      'burst-v1':
          'xorshift64* (64 bit sarar; seed 0 → 0x9E3779B97F4A7C15; seed negatif olabilir: '
          'Dart int işaretli, Rust u64 olarak yeniden yorumlar); durum x: x^=x>>>12; x^=x<<25; '
          'x^=x>>>27; durum=x; çıktı u = x * 0x2545F4914F6CDD1D (çarpımdan ÖNCEKİ x durum olarak '
          'saklanır, çarpım yalnız çıktıdır); birim=(u>>>11)*2^-53; örnek başına noise=2*birim-1 '
          'ÇEKİLİR (onset olsun olmasın); onset örneği=(ms*sr)~/1000 → env=amp (aynı örneğe '
          'düşen birden çok onset TEK sayılır; samples dışı onset örneği yok sayılır); '
          'x=(env+0.001)*noise; env*=decay. Yalnız çarpma/toplama: Rust\'ta mul_add KULLANILMAZ. '
          'sha256F64: f64 dizisinin little-endian baytları; NaN kalıbı 0x7FF8000000000000.',
      'nonfinite-burst-v1': 'burst-v1 + x[nanAt]=NaN, x[infAt]=+Inf',
    },
    'inputFileBytes': fileBytes,
    'inputs': inputRows,
    'bandEdges': bandRows,
    'detect': detectRows,
    'sliding': slidingRows,
    'cache': cacheRows,
    'attacks': attackRows,
    'levelRise': levelRows,
    'timing': timingRows,
    'anchors': anchors,
  };
}

String _fmt(double f) => f == f.truncateToDouble() ? f.toInt().toString() : f.toString();

/// attack_locator_test.dart:11-41 — önceki nota çınlıyor, ölçülen pluck 0,1 s'de, sonda
/// daha yüksek bir sonraki pluck (E38), simüle AGC'den geçmiş.
List<double> _sequence(double seconds, int seed, PhoneChannelConfig phone) {
  const sr = 48000;
  final total = (seconds * sr).round();
  final x = List<double>.filled(total, 0);
  final prev = SyntheticString.pluck(
    f0Hz: _hz(45),
    sampleRate: sr,
    seconds: seconds + 0.5,
    seed: seed,
    peak: 0.3,
  );
  final cur = SyntheticString.pluck(
    f0Hz: _hz(52),
    sampleRate: sr,
    seconds: seconds,
    seed: seed + 1,
    peak: 0.3,
    fundamentalDecaySeconds: 0.8,
  );
  final next = SyntheticString.pluck(
    f0Hz: _hz(57),
    sampleRate: sr,
    seconds: 0.2,
    seed: seed + 2,
    peak: 0.5,
  );
  final on = (0.1 * sr).round(), nx = total - (0.03 * sr).round();
  for (var k = 0; k < total; k++) {
    x[k] += 0.6 * prev[k + sr ~/ 2];
    if (k >= on) x[k] += cur[k - on];
    if (k >= nx) x[k] += next[k - nx];
  }
  return PhoneChannel.apply(x, sr, phone, seed: seed);
}
