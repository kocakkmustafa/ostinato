/// OST-080 dilim 3: kulak zayıf nokta kartında FSRS'in kullanıcıya görünen yüzü.
///
/// Zamanlayıcı (Rust, K-122) bir dersin ŞİMDİKİ hatırlama olasılığını verir;
/// bu olasılık hedef tutma oranının ([earReviewDesiredRetention]) ALTINDAYSA
/// ders "tekrar zamanı gelmiş" sayılır. Yalnız bu cihazdaki var olan sonuçlar
/// okunur; sayı, puan ya da ustalık iddiası gösterilmez. Zamanlayıcı yanıt
/// vermezse ya da hata verirse hiçbir satır çıkmaz (sıralama gibi sessizce
/// eski görünüme dönülür).
library;

import '../../course/ear_review_schedule.dart';
import '../../course/ear_weak_points.dart';
import '../../ui_copy.dart';

/// Kartın satır notu; sayı içermez, suçlamaz.
abstract final class EarReviewDueCopy {
  static const UiCopy due = ('Time for another round', 'Bir tur daha zamanı');

  /// JSON mirror: `content/ui/ear-review-due.json`.
  static const List<UiCopy> all = [due];
}

/// [points] içinde tekrar zamanı gelen ders kimlikleri.
Future<Set<String>> earDueLessonIds(
  List<EarWeakPoint> points,
  Map<String, List<EarDrillResult>> byLesson,
  EarReviewScheduler scheduler,
  DateTime now,
) async {
  final due = <String>{};
  try {
    for (final p in points) {
      final input = earReviewInput(
        byLesson[p.lessonId] ?? const <EarDrillResult>[],
        now,
      );
      if (input == null) continue;
      final r = await scheduler.retrievabilityNow(input);
      if (r == null || r.isNaN) return const <String>{};
      if (r < earReviewDesiredRetention) due.add(p.lessonId);
    }
  } on Object {
    return const <String>{};
  }
  return due;
}
