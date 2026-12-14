// OST-080 — kulak eğitimi "zayıf nokta" özeti: saf mantık. Sabitler TEK yerde
// (ear_weak_points.dart) ve burada sabitlenir; tanım Yönetim kararıdır
// (2026-12-03): ders başına son 3 sonuç, ≥ 2 sonuç, son sonuç geçmedi, pencere
// doğruluğu < 0,8, en çok 3 satır. Yalnız ilk deneme sayılır; zaman puanı yok.
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/course/ear_weak_points.dart';

EarDrillResult r(int day, int matched, int firstTries, {bool passed = false}) =>
    EarDrillResult(
      at: DateTime.utc(2026, 12, day, 9),
      firstTries: firstTries,
      matched: matched,
      passed: passed,
    );

void main() {
  test('sabitler Yönetim kararıyla eş (tek yerde)', () {
    expect(earWeakWindow, 3);
    expect(earWeakMinResults, 2);
    expect(earWeakAccuracyBelow, 0.8);
    expect(earWeakMaxRows, 3);
    expect(earCourseId, 'ear');
  });

  group('fold', () {
    test('pencere son 3 sonucu tutar, en eskisi düşer', () {
      var w = <EarDrillResult>[];
      for (var d = 1; d <= 4; d++) {
        w = foldEarResult(w, r(d, d, 10));
      }
      expect(w.map((e) => e.at.day), [2, 3, 4]);
    });

    test('sıra dışı gelen kayıt zamana göre yerleşir', () {
      final w = foldEarResult([r(5, 5, 10), r(7, 7, 10)], r(6, 6, 10));
      expect(w.map((e) => e.at.day), [5, 6, 7]);
    });
  });

  group('zayıf nokta', () {
    test('veri yok → boş', () {
      expect(earWeakPoints({}), isEmpty);
    });

    test('tek kötü oturum zayıf sayılmaz (≥ 2 sonuç şartı)', () {
      expect(
        earWeakPoints({
          'ear-a': [r(1, 2, 10)],
        }),
        isEmpty,
      );
    });

    test('iki sonuç, son geçmedi, doğruluk < 0,8 → zayıf', () {
      final out = earWeakPoints({
        'ear-a': [r(1, 6, 10), r(2, 7, 10)],
      });
      expect(out, hasLength(1));
      expect(out.single.lessonId, 'ear-a');
      expect(out.single.matched, 13);
      expect(out.single.firstTries, 20);
      expect(out.single.accuracy, closeTo(0.65, 1e-9));
    });

    test('doğruluk tam 0,8 ise zayıf DEĞİL', () {
      expect(
        earWeakPoints({
          'ear-a': [r(1, 8, 10), r(2, 8, 10)],
        }),
        isEmpty,
      );
    });

    test('son sonuç geçtiyse düşer (pencere doğruluğu düşük olsa da)', () {
      expect(
        earWeakPoints({
          'ear-a': [r(1, 2, 10), r(2, 3, 10), r(3, 8, 10, passed: true)],
        }),
        isEmpty,
      );
    });

    test('pencere son 3: eski kötü sonuç düzelmeyi gizlemez', () {
      var w = <EarDrillResult>[];
      w = foldEarResult(w, r(1, 0, 10));
      for (var d = 2; d <= 4; d++) {
        w = foldEarResult(w, r(d, 9, 10));
      }
      expect(earWeakPoints({'ear-a': w}), isEmpty);
    });

    test('sıra: düşük doğruluk önce; eşitlikte son sonucu daha yeni önce', () {
      final out = earWeakPoints({
        'ear-low': [r(1, 3, 10), r(2, 3, 10)],
        'ear-tie-old': [r(1, 5, 10), r(2, 5, 10)],
        'ear-tie-new': [r(3, 5, 10), r(4, 5, 10)],
      });
      expect(out.map((e) => e.lessonId), [
        'ear-low',
        'ear-tie-new',
        'ear-tie-old',
      ]);
    });

    test('en çok 3 satır', () {
      final byLesson = <String, List<EarDrillResult>>{
        for (var i = 0; i < 5; i++) 'ear-$i': [r(1, i, 10), r(2, i, 10)],
      };
      final out = earWeakPoints(byLesson);
      expect(out, hasLength(earWeakMaxRows));
      expect(out.map((e) => e.lessonId), ['ear-0', 'ear-1', 'ear-2']);
    });

    test('katalogda olmayan ders atlanır', () {
      final byLesson = {
        'ear-gone': [r(1, 1, 10), r(2, 1, 10)],
        'ear-here': [r(1, 2, 10), r(2, 2, 10)],
      };
      final out = earWeakPoints(byLesson, knownLessonIds: {'ear-here'});
      expect(out.map((e) => e.lessonId), ['ear-here']);
    });

    test('firstTries = 0 güvenli (sıfıra bölme yok, ders atlanır)', () {
      expect(
        earWeakPoints({
          'ear-a': [r(1, 0, 0), r(2, 0, 0)],
        }),
        isEmpty,
      );
    });
  });
}
