// OST-063 R1 · Dart oracle → altın vektör dışa aktarımı (Rust Planı §5.3 R1).
//
// Kullanım (depo kökünden):
//   dart run tool/rust_parity_export.dart --out rust/parity/golden      # üret
//   dart run tool/rust_parity_export.dart --check rust/parity/golden    # BAYT eşit mi (Dart ↔ Dart)
//   dart run tool/rust_parity_export.dart --check rust/parity/golden --report
//                                       # platform farkı SAYISAL rapor (M2), çıkış 0
//
// Ne üretir (hepsi f64 little-endian ikili + `manifest.json`; toplam ≤ 4 MB):
//   libm/      7 işlev × 4096 nokta: Dart `dart:math` çıktısı (M3: libm ULP farkı)
//   fft/       2^k ve 2^k olmayan N, DC, sessizlik, dürtü, kısa N: Dart `DftPlan`
//              büyüklük spektrumu (M4: R0 `dft_magnitude`); 2^k için ayrıca R2
//              vektörleri (Blackman-Harris pencereli `magnitudeSpectrum`)
//   synth8/    fixtures/audio'daki 8 sentetik sinyalin YENİDEN ÜRETİMİ: tam sinyal
//              SHA-256 + ilk 16384 örnek kesit; AF-001…006 için Dart motor ölçümü
//              fixture JSON `measured` bloğuyla karşılaştırılır (fark varsa
//              fixture'a DOKUNULMAZ, manifestte raporlanır)
//   seeded/    seed'li SyntheticTone/SyntheticString/PhoneChannel kesitleri (R2/R4)
//   onset/     (R3-0) onset/AttackLocator altın kümesi: seed'li `burst-v1` üreteci
//              (girdi depoya girmez, sha256 + beklenen çıktı girer) ve üreteçle
//              yeniden üretilemeyen sinyaller için i16 nicemli `onset/*.i16`; ayrıntı
//              `rust_parity_export_onset.dart` başlığında. Altın küme toplam sınırı 4 MB
//              AYNEN (export_count_test).
//   contracts  44 gerçek fixture sözleşmesi (JSON SHA-256; WAV yoksa İSİMLİ
//              `skipped:wav-absent`) + index.json adları
//
// Kaynak atfı: sentetik 8 sinyalin tanımları `tools/dart_pilot/bin/
// make_audio_fixtures.dart` (AF-001…006, satır 44-130), `make_chord_fixture.dart`
// (AF-007) ve `make_timing_fixture.dart` (AF-008) dosyalarından AYNEN alınmıştır;
// o üreticiler Kalite alanındadır ve burada DEĞİŞTİRİLMEZ.
//
// Altın küme SİNYAL/ÇIKTI davranışına bağlıdır (kaynak metnine değil): oracle
// davranışı değişirse `--check` kırmızı olur ve küme yeniden üretilmelidir.
import 'dart:convert';
import 'dart:ffi' show Abi;
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ostinato_audio/ostinato_audio.dart';

// OST-065 R3-0: onset altın kümesi (üreteç + oracle çıktıları) ayrı parça dosyada.
part 'rust_parity_export_onset.dart';
// OST-066 R4 dilim 1: PreciseTuner altın kümesi.
part 'rust_parity_export_tuner.dart';

/// Manifest şeması (Rust `golden.rs` `SCHEMA` ile aynı).
const goldenSchema = 'ostinato-parity-golden-1';

const int _sr = 44100;
const int _excerpt = 16384;
const int _libmPoints = 4096;

/// Üretilen küme: dosya yolu → bayt ve manifest.
class Golden {
  Golden(this.files, this.manifest);

  /// `libm/sin.in.f64` gibi göreli yollar → f64 LE bayt.
  final Map<String, Uint8List> files;

  /// `manifest.json` içeriği.
  final Map<String, dynamic> manifest;
}

/// Ana makinenin ABI'si (örn. `macos_arm64`).
String hostArch() => Abi.current().toString();

// ───────────────────────── SHA-256 (saf Dart; bağımlılık yok) ─────────────────────────

const List<int> _k = <int>[
  0x428a2f98,
  0x71374491,
  0xb5c0fbcf,
  0xe9b5dba5,
  0x3956c25b,
  0x59f111f1,
  0x923f82a4,
  0xab1c5ed5,
  0xd807aa98,
  0x12835b01,
  0x243185be,
  0x550c7dc3,
  0x72be5d74,
  0x80deb1fe,
  0x9bdc06a7,
  0xc19bf174,
  0xe49b69c1,
  0xefbe4786,
  0x0fc19dc6,
  0x240ca1cc,
  0x2de92c6f,
  0x4a7484aa,
  0x5cb0a9dc,
  0x76f988da,
  0x983e5152,
  0xa831c66d,
  0xb00327c8,
  0xbf597fc7,
  0xc6e00bf3,
  0xd5a79147,
  0x06ca6351,
  0x14292967,
  0x27b70a85,
  0x2e1b2138,
  0x4d2c6dfc,
  0x53380d13,
  0x650a7354,
  0x766a0abb,
  0x81c2c92e,
  0x92722c85,
  0xa2bfe8a1,
  0xa81a664b,
  0xc24b8b70,
  0xc76c51a3,
  0xd192e819,
  0xd6990624,
  0xf40e3585,
  0x106aa070,
  0x19a4c116,
  0x1e376c08,
  0x2748774c,
  0x34b0bcb5,
  0x391c0cb3,
  0x4ed8aa4a,
  0x5b9cca4f,
  0x682e6ff3,
  0x748f82ee,
  0x78a5636f,
  0x84c87814,
  0x8cc70208,
  0x90befffa,
  0xa4506ceb,
  0xbef9a3f7,
  0xc67178f2,
];

/// Bayt dizisinin küçük harfli onaltılık SHA-256'sı (FIPS 180-4).
String sha256Hex(List<int> data) {
  const m32 = 0xffffffff;
  int rotr(int x, int n) => ((x >> n) | (x << (32 - n))) & m32;
  final h = <int>[
    0x6a09e667,
    0xbb67ae85,
    0x3c6ef372,
    0xa54ff53a,
    0x510e527f,
    0x9b05688c,
    0x1f83d9ab,
    0x5be0cd19,
  ];
  final bitLen = data.length * 8;
  final padLen = ((data.length + 9 + 63) ~/ 64) * 64;
  final msg = Uint8List(padLen)..setRange(0, data.length, data);
  msg[data.length] = 0x80;
  for (var i = 0; i < 8; i++) {
    msg[padLen - 1 - i] = (bitLen >> (8 * i)) & 0xff;
  }
  final w = Uint32List(64);
  for (var off = 0; off < padLen; off += 64) {
    for (var i = 0; i < 16; i++) {
      final j = off + i * 4;
      w[i] =
          (msg[j] << 24) | (msg[j + 1] << 16) | (msg[j + 2] << 8) | msg[j + 3];
    }
    for (var i = 16; i < 64; i++) {
      final s0 = rotr(w[i - 15], 7) ^ rotr(w[i - 15], 18) ^ (w[i - 15] >> 3);
      final s1 = rotr(w[i - 2], 17) ^ rotr(w[i - 2], 19) ^ (w[i - 2] >> 10);
      w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & m32;
    }
    var a = h[0], b = h[1], c = h[2], d = h[3];
    var e = h[4], f = h[5], g = h[6], hh = h[7];
    for (var i = 0; i < 64; i++) {
      final s1 = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25);
      final ch = (e & f) ^ ((~e & m32) & g);
      final t1 = (hh + s1 + ch + _k[i] + w[i]) & m32;
      final s0 = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22);
      final maj = (a & b) ^ (a & c) ^ (b & c);
      final t2 = (s0 + maj) & m32;
      hh = g;
      g = f;
      f = e;
      e = (d + t1) & m32;
      d = c;
      c = b;
      b = a;
      a = (t1 + t2) & m32;
    }
    h[0] = (h[0] + a) & m32;
    h[1] = (h[1] + b) & m32;
    h[2] = (h[2] + c) & m32;
    h[3] = (h[3] + d) & m32;
    h[4] = (h[4] + e) & m32;
    h[5] = (h[5] + f) & m32;
    h[6] = (h[6] + g) & m32;
    h[7] = (h[7] + hh) & m32;
  }
  final sb = StringBuffer();
  for (final v in h) {
    sb.write(v.toRadixString(16).padLeft(8, '0'));
  }
  return sb.toString();
}

// ───────────────────────── yardımcılar ─────────────────────────

Uint8List _f64(List<double> v) {
  assert(Endian.host == Endian.little, 'altın küme f64 little-endian varsayar');
  return Float64List.fromList(v).buffer.asUint8List();
}

List<double> _head(List<double> v, int n) =>
    v.length <= n ? v : v.sublist(0, n);

double _rmsDb(List<double> x) {
  var sum = 0.0;
  for (final v in x) {
    sum += v * v;
  }
  return 20 * math.log(math.sqrt(sum / x.length) + 1e-12) / math.ln10;
}

List<double> _atLevel(List<double> x, double db, double roomFloorDb) {
  final gain = math.pow(10, (roomFloorDb + db - _rmsDb(x)) / 20).toDouble();
  return [for (final v in x) v * gain];
}

List<double> _noise(int n, int seed) {
  final r = math.Random(seed);
  return [for (var i = 0; i < n; i++) r.nextDouble() * 2 - 1];
}

class _Builder {
  final files = <String, Uint8List>{};
  final fileEntries = <Map<String, dynamic>>[];

  /// Dosyayı ekler ve kimliğini döner (kimlik = yol, uzantısız ve `/` → `.`).
  String add(String path, List<double> samples) {
    final bytes = _f64(samples);
    final id = path.replaceAll('/', '.').replaceAll('.f64', '');
    files[path] = bytes;
    fileEntries.add({
      'id': id,
      'path': path,
      'samples': samples.length,
      'sha256': sha256Hex(bytes),
    });
    return id;
  }
}

// ───────────────────────── libm (M3) ─────────────────────────

typedef _Fn = double Function(double);

void _libm(_Builder b, List<Map<String, dynamic>> cases) {
  double lin(int i, double lo, double hi) =>
      lo + (hi - lo) * i / (_libmPoints - 1);
  final specs = <String, (List<double>, _Fn)>{
    'sin': ([for (var i = 0; i < _libmPoints; i++) lin(i, -64, 64)], math.sin),
    'cos': ([for (var i = 0; i < _libmPoints; i++) lin(i, -64, 64)], math.cos),
    'exp': ([for (var i = 0; i < _libmPoints; i++) lin(i, -50, 50)], math.exp),
    'ln': (
      [
        for (var i = 0; i < _libmPoints; i++)
          math.pow(10, lin(i, -12, 12)).toDouble(),
      ],
      math.log,
    ),
    'pow2': (
      [for (var i = 0; i < _libmPoints; i++) lin(i, -60, 60)],
      (y) => math.pow(2, y).toDouble(),
    ),
    'pow10': (
      [for (var i = 0; i < _libmPoints; i++) lin(i, -10, 10)],
      (y) => math.pow(10, y).toDouble(),
    ),
    'sqrt': ([for (var i = 0; i < _libmPoints; i++) i * i * 0.01], math.sqrt),
  };
  for (final e in specs.entries) {
    final (x, f) = e.value;
    final inId = b.add('libm/${e.key}.in.f64', x);
    final outId = b.add('libm/${e.key}.out.f64', [for (final v in x) f(v)]);
    cases.add({
      'id': 'libm.${e.key}',
      'kind': 'libm',
      'func': e.key,
      'input': inId,
      'expected': outId,
      'tolerance': 'libm.${e.key}',
    });
  }
}

// ───────────────────────── FFT (M4 + R2 vektörleri) ─────────────────────────

void _fft(
  _Builder b,
  List<Map<String, dynamic>> cases,
  List<Map<String, dynamic>> r2,
) {
  final signals = <String, List<double>>{
    'noise1024': _noise(1024, 42),
    'noise4096': _noise(4096, 7),
    'noise1000': _noise(1000, 3),
    'tone2205': SyntheticTone.harmonic(
      f0Hz: 440,
      sampleRate: _sr,
      seconds: 0.05,
    ),
    'chord1323': SyntheticTone.chord(
      midiNotes: SyntheticTone.openGuitarChords['E']!,
      sampleRate: _sr,
      seconds: 0.03,
    ),
    'dc512': List<double>.filled(512, 0.5),
    'silence512': List<double>.filled(512, 0),
    'impulse1024': [for (var i = 0; i < 1024; i++) i == 3 ? 1.0 : 0.0],
    'short1': [0.75],
    'short2': [0.25, -0.5],
    'short3': [1.0, 2.0, 3.0],
  };
  for (final e in signals.entries) {
    final x = e.value;
    final n = x.length;
    final spec = DftPlan(n).transformReal(x);
    final half = n ~/ 2 + 1;
    final mag = [
      for (var k = 0; k < half; k++)
        math.sqrt(spec.re[k] * spec.re[k] + spec.im[k] * spec.im[k]),
    ];
    final inId = b.add('fft/${e.key}.in.f64', x);
    final outId = b.add('fft/${e.key}.dft.out.f64', mag);
    cases.add({
      'id': 'fft.${e.key}',
      'kind': 'dft',
      'input': inId,
      'expected': outId,
      'tolerance': 'fft.rel_l2',
      'n': n,
    });
    // M6: sıralı toplama (RMS dB) — `make_audio_fixtures.dart:35-41` ile aynı işlem sırası.
    final rmsId = b.add('rms/${e.key}.out.f64', [_rmsDb(x)]);
    cases.add({
      'id': 'rms.${e.key}',
      'kind': 'rms_db',
      'input': inId,
      'expected': rmsId,
      'tolerance': 'yin.rms_db',
    });
    if ((n & (n - 1)) == 0 && n >= 512) {
      // R2 tüketicisi: Blackman-Harris pencereli büyüklük (R1 harness'inde koşmaz).
      final bh = magnitudeSpectrum(x, blackmanHarris(n), n);
      final bhId = b.add('fft/${e.key}.bh.out.f64', bh);
      r2.add({
        'id': 'fft.${e.key}.bh',
        'input': inId,
        'expected': bhId,
        'consumer': 'R2',
      });
    }
  }
  // Boş girdi: Dart DftPlan reddeder; Rust da reddetmelidir (iki taraf da hata).
  var dartRejects = false;
  try {
    DftPlan(0);
  } on ArgumentError {
    dartRejects = true;
  }
  if (!dartRejects) {
    throw StateError(
      'Dart DftPlan(0) artık reddetmiyor: altın kümeyi gözden geçir',
    );
  }
  final emptyId = b.add('fft/empty.in.f64', const <double>[]);
  cases.add({
    'id': 'fft.empty',
    'kind': 'dft-error',
    'input': emptyId,
    'tolerance': 'fft.rel_l2',
  });
}

// ───────────────────────── sentetik 8 (kaynak atıflı kopya) ─────────────────────────

const double _roomFloorDb = -60.0; // make_audio_fixtures.dart:30

/// (kimlik, beklenen f0, sinyal listesi). AF-008 üç varyantlıdır.
List<({String id, double? f0, Map<String, List<double>> signals})> _synth8() {
  const scaleOnsets = [0.5, 1.0, 1.5, 2.0, 2.5];
  List<double> harm(double f, [double s = 3.0]) =>
      SyntheticTone.harmonic(f0Hz: f, sampleRate: _sr, seconds: s);
  return [
    (
      id: 'AF-001-clean-sustained-a4',
      f0: ReferencePitches.a4,
      signals: {'main': harm(ReferencePitches.a4)},
    ),
    (
      id: 'AF-002-room-noise-only',
      f0: null,
      signals: {
        'main': _atLevel(
          SyntheticTone.roomNoise(sampleRate: _sr, seconds: 3.0),
          1.0,
          _roomFloorDb,
        ),
      },
    ),
    (
      id: 'AF-003-scale-with-metronome',
      f0: ReferencePitches.c5,
      signals: {
        'main': SyntheticTone.notesAt(
          onsetSeconds: scaleOnsets,
          f0Hz: ReferencePitches.c5,
          sampleRate: _sr,
          totalSeconds: 3.2,
        ),
      },
    ),
    (
      id: 'AF-004-quiet-playing',
      f0: ReferencePitches.a4,
      signals: {
        'main': _atLevel(harm(ReferencePitches.a4, 2.0), 3.0, _roomFloorDb),
      },
    ),
    (
      id: 'AF-005-cello-c2-phone-mic',
      f0: ReferencePitches.c2,
      signals: {
        'main': SyntheticTone.phoneHighpass(
          harm(ReferencePitches.c2),
          sampleRate: _sr,
        ),
      },
    ),
    (
      id: 'AF-006-noisy-10db',
      f0: ReferencePitches.d3,
      signals: {
        'main': SyntheticTone.addNoise(harm(ReferencePitches.d3), snrDb: 10),
      },
    ),
    (
      // make_chord_fixture.dart:44-50
      id: 'AF-007-open-chord-E-major',
      f0: null,
      signals: {
        'main': SyntheticTone.chord(
          midiNotes: SyntheticTone.openGuitarChords['E']!,
          sampleRate: _sr,
          seconds: 3.0,
          strumSpreadSeconds: 0.025,
        ),
      },
    ),
    (
      // make_timing_fixture.dart:36-47, 76-83
      id: 'AF-008-five-note-timing',
      f0: null,
      signals: {
        for (final v in const {
          'perfect': 0.0,
          'rushing': -0.040,
          'dragging': 0.040,
        }.entries)
          v.key: SyntheticTone.notesAt(
            onsetSeconds: [
              for (final s in const [0.5, 1.0, 1.5, 2.0, 2.5]) s + v.value,
            ],
            f0Hz: ReferencePitches.c5,
            sampleRate: _sr,
            totalSeconds: 3.2,
          ),
      },
    ),
  ];
}

/// `make_audio_fixtures.dart:140-175` ölçümünün birebir karşılığı (AF-001…006).
Map<String, dynamic> _measure(List<double> signal, double? expectedF0) {
  const windowSamples = 4096, hopSamples = 2048;
  const gate = AudioConfidenceGate();
  final source = YinPitchSource(expectedHzPrior: expectedF0);
  final onsets = OnsetDetector().detect(signal, sampleRate: _sr, tStartUs: 0);
  final windows = <Map<String, dynamic>>[];
  var judged = 0;
  for (var i = 0; i + windowSamples <= signal.length; i += hopSamples) {
    final tUs = (i * 1000000 / _sr).round();
    final r = source.analyze(
      signal.sublist(i, i + windowSamples),
      sampleRate: _sr,
      tStartUs: tUs,
    );
    final prior = onsets.where((o) => o.tUs <= tUs);
    final verdict = gate.evaluate(
      r,
      roomFloorDb: _roomFloorDb,
      lastOnsetTUs: prior.isEmpty ? null : prior.last.tUs,
    );
    if (verdict.mayJudge) judged++;
    windows.add({
      'tStartUs': r.tStartUs,
      'f0Hz': r.f0Hz,
      'periodicity': double.parse(r.periodicity.toStringAsFixed(4)),
      'rmsDb': double.parse(r.rmsDb.toStringAsFixed(2)),
      'verdict': verdict.verdict.name,
    });
  }
  return {
    'onsetsUs': [for (final o in onsets) o.tUs],
    'windows': windows,
    'judgedWindows': judged,
  };
}

/// Ölçümü fixture JSON'unun `measured` bloğuyla karşılaştırır (fixture'a dokunmaz).
Map<String, dynamic> _compareToFixture(String id, Map<String, dynamic> m) {
  final file = File('fixtures/audio/$id.json');
  if (!file.existsSync()) {
    return {'matchesFixture': null, 'note': 'fixture JSON yok'};
  }
  final measured =
      (jsonDecode(file.readAsStringSync()) as Map<String, dynamic>)['measured']
          as Map<String, dynamic>;
  final fw = (measured['windows'] as List).cast<Map<String, dynamic>>();
  final mw = (m['windows'] as List).cast<Map<String, dynamic>>();
  var mismatches = 0;
  var maxF0Cents = 0.0;
  if (fw.length != mw.length) mismatches += 1;
  for (var i = 0; i < math.min(fw.length, mw.length); i++) {
    final a = fw[i], c = mw[i];
    final fa = (a['f0Hz'] as num?)?.toDouble(),
        fc = (c['f0Hz'] as num?)?.toDouble();
    if ((fa == null) != (fc == null)) {
      mismatches++;
    } else if (fa != null && fc != null && fa != fc) {
      mismatches++;
      maxF0Cents = math.max(
        maxF0Cents,
        (1200 * math.log(fc / fa) / math.ln2).abs(),
      );
    }
    if (a['periodicity'] != c['periodicity'] ||
        a['rmsDb'] != c['rmsDb'] ||
        a['verdict'] != c['verdict'] ||
        a['tStartUs'] != c['tStartUs']) {
      mismatches++;
    }
  }
  if (jsonEncode(measured['onsetsUs']) != jsonEncode(m['onsetsUs'])) {
    mismatches++;
  }
  if (measured['judgedWindows'] != m['judgedWindows']) mismatches++;
  return {
    'matchesFixture': mismatches == 0,
    'mismatches': mismatches,
    'maxF0CentsDiff': maxF0Cents,
  };
}

void _synth(_Builder b, List<Map<String, dynamic>> out) {
  for (final s in _synth8()) {
    final signals = <Map<String, dynamic>>[];
    Map<String, dynamic>? oracle;
    for (final e in s.signals.entries) {
      final x = e.value;
      final suffix = e.key == 'main' ? '' : '.${e.key}';
      final excerptId = b.add(
        'synth8/${s.id}$suffix.excerpt.f64',
        _head(x, _excerpt),
      );
      signals.add({
        'name': e.key,
        'samples': x.length,
        'sha256Full': sha256Hex(_f64(x)),
        'excerpt': excerptId,
        'excerptSamples': math.min(x.length, _excerpt),
      });
    }
    final idx = int.parse(s.id.substring(3, 6));
    if (idx >= 1 && idx <= 6) {
      final m = _measure(s.signals['main']!, s.f0);
      oracle = {
        'engine': 'YinPitchSource + OnsetDetector + AudioConfidenceGate',
        'windows': (m['windows'] as List).length,
        'onsets': (m['onsetsUs'] as List).length,
        'judgedWindows': m['judgedWindows'],
        ..._compareToFixture(s.id, m),
      };
    }
    out.add({
      'id': s.id,
      'sampleRate': _sr,
      'signals': signals,
      'oracle': oracle ?? 'not-run: chord/timing motoru R9/R3 kapsamı',
    });
  }
}

// ───────────────────────── seed'li kesitler (R2/R4 tüketicisi) ─────────────────────────

void _seeded(_Builder b, List<Map<String, dynamic>> out) {
  const n = 8192;
  const secs = n / _sr;
  final tone = SyntheticTone.harmonic(
    f0Hz: 196.0,
    sampleRate: _sr,
    seconds: secs,
    seed: 5,
  );
  final string = SyntheticString.pluck(
    f0Hz: 110.0,
    sampleRate: _sr,
    seconds: secs,
    seed: 3,
  );
  final phone = PhoneChannel.apply(
    SyntheticTone.harmonic(
      f0Hz: 220.0,
      sampleRate: _sr,
      seconds: secs,
      seed: 9,
    ),
    _sr,
    const PhoneChannelConfig(
      name: 'parity-r1',
      noise: ChannelNoise.pink,
      snrDb: 20,
      lowCutHz: 120,
      agc: true,
    ),
    seed: 4,
  );
  for (final (name, x, seed) in [
    ('tone', tone, 5),
    ('string', string.toList(), 3),
    ('phone', phone.toList(), 4),
  ]) {
    final id = b.add('seeded/$name.f64', x);
    out.add({
      'id': 'seeded.$name',
      'file': id,
      'samples': x.length,
      'seed': seed,
    });
  }
}

// ───────────────────────── 44 gerçek sözleşme ─────────────────────────

Map<String, dynamic> _contracts() {
  final real = <Map<String, dynamic>>[];
  final dir = Directory('fixtures/audio-real');
  final names = [
    for (final f in dir.listSync().whereType<File>())
      if (f.path.endsWith('.json')) f.uri.pathSegments.last,
  ]..sort();
  for (final name in names) {
    final file = File('fixtures/audio-real/$name');
    final json = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    final audio = json['audio'] as String;
    final wav = File('fixtures/audio-real/$audio').existsSync();
    real.add({
      'id': json['fixtureId'],
      'file': name,
      'sha256': sha256Hex(file.readAsBytesSync()),
      'audio': audio,
      'schema': json['schemaVersion'],
      'status': wav ? 'contract-only:wav-present' : 'skipped:wav-absent',
    });
  }
  final index =
      jsonDecode(File('fixtures/audio/index.json').readAsStringSync())
          as Map<String, dynamic>;
  return {
    'real': real,
    'indexNames': [
      for (final e in (index['fixtures'] as List).cast<Map<String, dynamic>>())
        e['fixtureId'],
    ],
  };
}

/// Oracle kaynaklarının birleşik SHA-256'sı (BİLGİ amaçlı; kapı çıktı davranışıdır).
String _oracleSourceSha() {
  final paths = <String>[];
  for (final d in ['dsp', 'fixture', 'pitch', 'onset', 'gate']) {
    for (final f in Directory(
      'packages/ostinato_audio/lib/src/$d',
    ).listSync().whereType<File>()) {
      if (f.path.endsWith('.dart')) paths.add(f.path);
    }
  }
  paths.sort();
  final all = BytesBuilder();
  for (final p in paths) {
    all.add(utf8.encode('$p\n'));
    all.add(File(p).readAsBytesSync());
  }
  return sha256Hex(all.toBytes());
}

Golden? _cache;

/// Altın kümeyi üretir. Aynı süreçte tekrar çağrı önbellekten döner (`fresh: true`
/// önbelleği atlar: belirlenimcilik testi iki BAĞIMSIZ üretim ister).
Golden buildGolden({bool fresh = false}) {
  if (!fresh && _cache != null) return _cache!;
  final b = _Builder();
  final cases = <Map<String, dynamic>>[];
  final r2 = <Map<String, dynamic>>[];
  final synth = <Map<String, dynamic>>[];
  final seeded = <Map<String, dynamic>>[];
  _libm(b, cases);
  _fft(b, cases, r2);
  _synth(b, synth);
  _seeded(b, seeded);
  final onsetSection = _onset(b);
  final tunerSection = _tuner(b);
  final manifest = <String, dynamic>{
    'schema': goldenSchema,
    'generator': {
      'tool': 'tool/rust_parity_export.dart',
      'dart': Platform.version.split(' ').first,
      'os': Platform.operatingSystem,
      'arch': hostArch(),
      'oracleSourceSha256': _oracleSourceSha(),
    },
    'files': b.fileEntries,
    'cases': cases,
    'r2Vectors': r2,
    'synth8': synth,
    'seeded': seeded,
    'onset': onsetSection,
    'tuner': tunerSection,
    'contracts': _contracts(),
  };
  final g = Golden(b.files, manifest);
  if (!fresh) _cache = g;
  return g;
}

// ───────────────────────── komut satırı ─────────────────────────

String _manifestText(Golden g) =>
    '${const JsonEncoder.withIndent(' ').convert(g.manifest)}\n';

void _write(Golden g, String dir) {
  for (final e in g.files.entries) {
    final f = File('$dir/${e.key}')..parent.createSync(recursive: true);
    f.writeAsBytesSync(e.value);
  }
  File('$dir/manifest.json')
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(_manifestText(g));
  var total = 0;
  for (final v in g.files.values) {
    total += v.length;
  }
  stdout.writeln(
    '✅ ${g.files.length} dosya + manifest.json yazıldı '
    '($total bayt) → $dir',
  );
}

int _ulp(double a, double b) {
  int ord(double x) {
    final bits = Float64List(1)..[0] = x;
    final u = bits.buffer.asUint64List()[0];
    const mid = 0x8000000000000000;
    final mag = u & 0x7fffffffffffffff;
    return x.isNegative ? mid - mag : mid + mag;
  }

  return (ord(a) - ord(b)).abs();
}

/// `--check`: 0 = bayt eşit; 1 = fark var (rapor kipinde yalnız yapı farkı 1 verir).
int _check(Golden g, String dir, {required bool report}) {
  var structural = 0;
  var different = 0;
  final stats = <String>[];
  for (final e in g.files.entries) {
    final f = File('$dir/${e.key}');
    if (!f.existsSync()) {
      stdout.writeln('⛔ eksik dosya: ${e.key}');
      structural++;
      continue;
    }
    final disk = f.readAsBytesSync();
    if (disk.length != e.value.length) {
      stdout.writeln(
        '⛔ uzunluk farkı: ${e.key} (${disk.length} ≠ ${e.value.length})',
      );
      structural++;
      continue;
    }
    var same = true;
    for (var i = 0; i < disk.length; i++) {
      if (disk[i] != e.value[i]) {
        same = false;
        break;
      }
    }
    if (same) continue;
    different++;
    final a = Float64List.sublistView(Uint8List.fromList(disk));
    final c = Float64List.sublistView(e.value);
    var maxAbs = 0.0, maxRel = 0.0, maxUlp = 0, diffCount = 0;
    for (var i = 0; i < a.length; i++) {
      if (a[i] == c[i]) continue;
      diffCount++;
      final d = (a[i] - c[i]).abs();
      maxAbs = math.max(maxAbs, d);
      if (a[i] != 0) maxRel = math.max(maxRel, d / a[i].abs());
      if (a[i].isFinite && c[i].isFinite) {
        maxUlp = math.max(maxUlp, _ulp(a[i], c[i]));
      }
    }
    stats.add(
      '${e.key}: ${a.length} örnekten $diffCount farklı · max|Δ|=$maxAbs '
      '· max bağıl=$maxRel · max ULP=$maxUlp',
    );
  }
  stdout.writeln(
    'platform: commit\'li küme ↔ bu makine (${Platform.operatingSystem}/${hostArch()})',
  );
  for (final s in stats) {
    stdout.writeln('  fark · $s');
  }
  stdout.writeln(
    '${g.files.length} dosya: ${g.files.length - different - structural} bayt eşit · '
    '$different sayısal farklı · $structural yapısal',
  );
  if (structural > 0) return 1;
  if (different > 0 && !report) return 1;
  return 0;
}

void main(List<String> args) {
  String? out, check;
  var report = false;
  for (var i = 0; i < args.length; i++) {
    switch (args[i]) {
      case '--out':
        out = args[++i];
      case '--check':
        check = args[++i];
      case '--report':
        report = true;
      default:
        stderr.writeln('bilinmeyen bayrak: ${args[i]}');
        exit(2);
    }
  }
  if ((out == null) == (check == null)) {
    stderr.writeln('kullanım: --out DIR | --check DIR [--report]');
    exit(2);
  }
  final g = buildGolden(fresh: true);
  if (out != null) {
    _write(g, out);
    return;
  }
  exit(_check(g, check!, report: report));
}
