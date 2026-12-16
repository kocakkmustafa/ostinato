/// OST-080 dilim 2 — kulak dersi tekrar zamanlaması: saf eşleme ve sıralama.
///
/// FSRS formülü Dart'ta YOKTUR (K-122: yeni mantık Rust'ta); bu dosya yalnız
/// bir dersin son sonuçlarını Rust köprüsünün girdisine çevirir ve zayıf
/// noktaları hesaplanan hatırlama olasılığına göre dizer.
///
/// Not eşlemesi (Yönetim kararı 2026-12-13): bir sonuç GEÇMEDİ ise Again (1),
/// GEÇTİ ise Good (3). Hard/Easy kullanılmaz: kayıtta "ne kadar zorlandı"
/// bilgisi yoktur, yalnız geçti/geçmedi vardır. Ardışık sonuçlar arası süre
/// gün cinsinden kesirlidir; ilk adımda gün yoktur (0).
///
/// Saklanan veri DEĞİŞMEZ: yalnız var olan pencere ([EarDrillResult]) okunur.
library;

import 'ear_weak_points.dart';

/// Hedef tutma oranı (tek yerde).
const double earReviewDesiredRetention = 0.9;

/// FSRS notu: alıştırma geçilmedi.
const int earReviewRatingAgain = 1;

/// FSRS notu: alıştırma geçildi.
const int earReviewRatingGood = 3;

const double _microsPerDay = 86400e6;

/// Köprü girdisindeki bir değerlendirme adımı.
final class EarReviewStep {
  const EarReviewStep({required this.rating, required this.elapsedDays});

  /// 1 = Again, 3 = Good.
  final int rating;

  /// Bir önceki sonuçtan bu yana gün (ilk adımda 0).
  final double elapsedDays;
}

/// Bir dersin zamanlayıcıya verilen geçmişi.
final class EarReviewInput {
  const EarReviewInput({required this.steps, required this.daysSinceLast});

  /// Eskiden yeniye.
  final List<EarReviewStep> steps;

  /// Şimdi − son sonuç (gün); negatif olamaz.
  final double daysSinceLast;
}

/// Bir dersin şimdiki hatırlama olasılığını hesaplayan zamanlayıcı.
abstract interface class EarReviewScheduler {
  /// Hesaplayamazsa (Rust yok, hata, panik) `null`; çağıran bugünkü
  /// sıralamayı korur.
  Future<double?> retrievabilityNow(EarReviewInput input);

  /// `null` dönen (geri dönüş) çağrı sayısı.
  int get fallbackCount;
}

/// Dersin penceresindeki (son [earWeakWindow]) sonuçları köprü girdisine
/// çevirir; sonuç yoksa `null`. Sıra girdiden bağımsızdır (zamana göre dizilir).
EarReviewInput? earReviewInput(List<EarDrillResult> results, DateTime now) {
  if (results.isEmpty) return null;
  final sorted = [...results]..sort((a, b) => a.at.compareTo(b.at));
  final window = sorted.length <= earWeakWindow
      ? sorted
      : sorted.sublist(sorted.length - earWeakWindow);
  final steps = <EarReviewStep>[];
  DateTime? previous;
  for (final r in window) {
    final gap = previous == null
        ? 0.0
        : r.at.difference(previous).inMicroseconds / _microsPerDay;
    steps.add(
      EarReviewStep(
        rating: r.passed ? earReviewRatingGood : earReviewRatingAgain,
        elapsedDays: gap < 0 ? 0 : gap,
      ),
    );
    previous = r.at;
  }
  final since = now.difference(window.last.at).inMicroseconds / _microsPerDay;
  return EarReviewInput(steps: steps, daysSinceLast: since < 0 ? 0 : since);
}

/// [points]'i en düşük hatırlama olasılığı önce dizer. Yalnız SIRA değişir:
/// satırlar ve süzgeç aynıdır. Eşitlikte, herhangi bir ders için
/// zamanlayıcı `null` ya da hata verirse BUGÜNKÜ sıralama aynen kalır.
Future<List<EarWeakPoint>> rankByRecall(
  List<EarWeakPoint> points,
  Map<String, List<EarDrillResult>> byLesson,
  EarReviewScheduler scheduler,
  DateTime now,
) async {
  if (points.length < 2) return points;
  final recall = <double>[];
  try {
    for (final p in points) {
      final input = earReviewInput(
        byLesson[p.lessonId] ?? const <EarDrillResult>[],
        now,
      );
      final r = input == null ? null : await scheduler.retrievabilityNow(input);
      if (r == null || r.isNaN) return points;
      recall.add(r);
    }
  } on Object {
    return points;
  }
  final order = [for (var i = 0; i < points.length; i++) i]
    ..sort((a, b) {
      final byRecall = recall[a].compareTo(recall[b]);
      return byRecall != 0 ? byRecall : a.compareTo(b);
    });
  return [for (final i in order) points[i]];
}
