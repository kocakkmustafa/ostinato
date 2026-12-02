// OST-009 düzeneği — metrik ve güven aralığı (GA) işlevleri.
//
// Saf Dart, G/Ç yok, saat yok. Beklenen değerler `test/ost009_eval_test.dart`ta
// ELLE hesaplanmış sayılarla sınanır; sabit tohumla her koşu aynı sayıyı verir.
import 'dart:math' as math;

/// Sabit bootstrap tohumu (plan: "10.000, sabit tohum").
const int kBootstrapSeed = 20261202;
const int kBootstrapIterations = 10000;

/// Wilson %95 aralığının z değeri (iki yanlı, N(0,1) 0,975 yüzdeliği).
const double kZ95 = 1.959963984540054;

/// Bir oran ve Wilson %95 GA'sı. [n] = 0 ise oran ve sınırlar NaN.
final class RateCi {
  const RateCi({
    required this.successes,
    required this.n,
    required this.rate,
    required this.lo,
    required this.hi,
  });

  final int successes, n;
  final double rate, lo, hi;

  /// GA yarı genişliği (protokolün sayı gerekçesi bunu kullanır).
  double get halfWidth => (hi - lo) / 2;

  Map<String, Object?> toJson() => {
    'basari': successes,
    'n': n,
    'oran': _num(rate),
    'ga_alt': _num(lo),
    'ga_ust': _num(hi),
  };
}

RateCi wilson95(int successes, int n) {
  if (n <= 0) {
    return const RateCi(
      successes: 0,
      n: 0,
      rate: double.nan,
      lo: double.nan,
      hi: double.nan,
    );
  }
  if (successes < 0 || successes > n) {
    throw ArgumentError('successes $successes not in 0..$n');
  }
  final p = successes / n;
  const z2 = kZ95 * kZ95;
  final denom = 1 + z2 / n;
  final center = (p + z2 / (2 * n)) / denom;
  final margin = kZ95 * math.sqrt(p * (1 - p) / n + z2 / (4 * n * n)) / denom;
  return RateCi(
    successes: successes,
    n: n,
    rate: p,
    lo: math.max(0, center - margin),
    hi: math.min(1, center + margin),
  );
}

/// Doğrusal aradeğerlemeli yüzdelik (Hyndman-Fan tip 7, numpy varsayılanı).
/// [q] 0..1. Boş girdi NaN.
double quantile(Iterable<double> values, double q) {
  final v = values.toList()..sort();
  if (v.isEmpty) return double.nan;
  if (q <= 0) return v.first;
  if (q >= 1) return v.last;
  final pos = (v.length - 1) * q;
  final lo = pos.floor();
  final hi = pos.ceil();
  return v[lo] + (v[hi] - v[lo]) * (pos - lo);
}

double median(Iterable<double> values) => quantile(values, 0.5);

/// İstatistik + küme bootstrap %95 GA'sı (yüzdelik yöntemi, 2,5 / 97,5).
final class StatCi {
  const StatCi({
    required this.n,
    required this.point,
    required this.lo,
    required this.hi,
    required this.clusters,
  });

  /// Gözlem sayısı (kümeler içinde toplam).
  final int n;
  final int clusters;
  final double point, lo, hi;

  Map<String, Object?> toJson() => {
    'n': n,
    'kume': clusters,
    'deger': _num(point),
    'ga_alt': _num(lo),
    'ga_ust': _num(hi),
  };
}

/// Genel küme bootstrap: [clusters] (örn. alış = kayıt başına bir küme)
/// yerine koyarak yeniden örneklenir, her çekimde [stat] hesaplanır.
/// [stat] NaN dönen çekimler atlanır.
StatCi clusterBootstrap<T>(
  List<T> clusters,
  double Function(List<T> resampled) stat, {
  int observations = 0,
  int iterations = kBootstrapIterations,
  int seed = kBootstrapSeed,
}) {
  if (clusters.isEmpty) {
    return StatCi(
      n: observations,
      point: double.nan,
      lo: double.nan,
      hi: double.nan,
      clusters: 0,
    );
  }
  final point = stat(clusters);
  final rng = math.Random(seed);
  final draws = <double>[];
  final pick = List<T>.of(clusters);
  for (var it = 0; it < iterations; it++) {
    for (var i = 0; i < clusters.length; i++) {
      pick[i] = clusters[rng.nextInt(clusters.length)];
    }
    final v = stat(pick);
    if (!v.isNaN) draws.add(v);
  }
  return StatCi(
    n: observations,
    point: point,
    lo: quantile(draws, 0.025),
    hi: quantile(draws, 0.975),
    clusters: clusters.length,
  );
}

/// Yüzdelik için küme bootstrap: her küme bir gözlem listesi (örn. bir
/// kaydın okumaları).
StatCi percentileCi(
  List<List<double>> clusters,
  double q, {
  int iterations = kBootstrapIterations,
  int seed = kBootstrapSeed,
}) {
  final nonEmpty = [
    for (final c in clusters)
      if (c.isNotEmpty) c,
  ];
  return clusterBootstrap<List<double>>(
    nonEmpty,
    (cs) => quantile(cs.expand((c) => c), q),
    observations: nonEmpty.fold(0, (a, c) => a + c.length),
    iterations: iterations,
    seed: seed,
  );
}

/// Onset eşleşme sayıları (bir kayıt ya da toplam).
final class OnsetCounts {
  const OnsetCounts({
    required this.matched,
    required this.missed,
    required this.extra,
    required this.errorsMs,
  });

  const OnsetCounts.zero()
    : matched = 0,
      missed = 0,
      extra = 0,
      errorsMs = const [];

  /// Eşleşen çift sayısı.
  final int matched;

  /// Referansta olup bulunamayan.
  final int missed;

  /// Bulunup referansta karşılığı olmayan (fazla).
  final int extra;

  /// Eşleşen çiftlerin işaretli hatası (bulunan − referans), ms.
  final List<double> errorsMs;

  int get refCount => matched + missed;
  int get detectedCount => matched + extra;

  double get precision =>
      detectedCount == 0 ? double.nan : matched / detectedCount;
  double get recall => refCount == 0 ? double.nan : matched / refCount;

  /// F = 2·eşleşen / (2·eşleşen + kaçan + fazla) (P ve R'nin harmonik ortalaması).
  double get f {
    final d = 2 * matched + missed + extra;
    return d == 0 ? double.nan : 2 * matched / d;
  }

  OnsetCounts operator +(OnsetCounts o) => OnsetCounts(
    matched: matched + o.matched,
    missed: missed + o.missed,
    extra: extra + o.extra,
    errorsMs: [...errorsMs, ...o.errorsMs],
  );
}

/// Referans ve bulunan onset'ları (ms) ±[toleranceMs] içinde bire bir eşler.
/// İki sıralı dizide en erken eşleşmeyi alan tarama, eşit genişlikli
/// pencerelerde ençok sayıda çifti verir (mir_eval'in onset tanımıyla aynı
/// pencere; burada 50 ms).
OnsetCounts matchOnsets(
  List<double> refMs,
  List<double> detectedMs, {
  double toleranceMs = 50,
}) {
  final ref = List<double>.of(refMs)..sort();
  final det = List<double>.of(detectedMs)..sort();
  var i = 0, j = 0, matched = 0, missed = 0, extra = 0;
  final errors = <double>[];
  while (i < ref.length && j < det.length) {
    final d = det[j] - ref[i];
    if (d < -toleranceMs) {
      extra++;
      j++;
    } else if (d > toleranceMs) {
      missed++;
      i++;
    } else {
      matched++;
      errors.add(d);
      i++;
      j++;
    }
  }
  missed += ref.length - i;
  extra += det.length - j;
  return OnsetCounts(
    matched: matched,
    missed: missed,
    extra: extra,
    errorsMs: errors,
  );
}

/// Onset F için küme bootstrap (kümeler = kayıtlar).
StatCi onsetFCi(
  List<OnsetCounts> perRecording, {
  int iterations = kBootstrapIterations,
  int seed = kBootstrapSeed,
}) => clusterBootstrap<OnsetCounts>(
  perRecording,
  (cs) => cs.fold(const OnsetCounts.zero(), (a, c) => a + c).f,
  observations: perRecording.fold(0, (a, c) => a + c.refCount),
  iterations: iterations,
  seed: seed,
);

/// Eşleşen onset hatasının mutlak değeri için yüzdelik + küme bootstrap.
StatCi onsetAbsErrorCi(
  List<OnsetCounts> perRecording,
  double q, {
  int iterations = kBootstrapIterations,
  int seed = kBootstrapSeed,
}) => percentileCi(
  [
    for (final c in perRecording) [for (final e in c.errorsMs) e.abs()],
  ],
  q,
  iterations: iterations,
  seed: seed,
);

double? _num(double v) =>
    v.isNaN || v.isInfinite ? null : double.parse(v.toStringAsFixed(6));
