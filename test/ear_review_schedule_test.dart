// OST-080 dilim 2 — kulak tekrar zamanlaması: saf eşleme (sonuç → FSRS
// girdisi) ve zayıf nokta sıralaması. FSRS formülü Dart'ta YOK (K-122);
// sahte zamanlayıcı yalnız sıralama davranışını sınar. Bu testler ÖNCE
// KIRMIZI yazıldı.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/course/ear_review_schedule.dart';
import 'package:ostinato/app/course/ear_weak_points.dart';
import 'package:ostinato/app/course/ear_weak_points_store.dart';

final DateTime _now = DateTime.utc(2026, 12, 31, 12);

EarDrillResult _r(DateTime at, {required bool passed, int matched = 5}) =>
    EarDrillResult(at: at, firstTries: 10, matched: matched, passed: passed);

/// Sahte zamanlayıcı: hatırlama = 1 / (1 + son sonuçtan bu yana gün).
final class _FakeScheduler implements EarReviewScheduler {
  _FakeScheduler([this.override]);

  final Future<double?> Function(EarReviewInput input)? override;
  final List<EarReviewInput> seen = [];

  @override
  int fallbackCount = 0;

  @override
  Future<double?> retrievabilityNow(EarReviewInput input) async {
    seen.add(input);
    if (override != null) return override!(input);
    return 1 / (1 + input.daysSinceLast);
  }
}

void main() {
  group('earReviewInput (saf eşleme)', () {
    test('boş pencere → null', () {
      expect(earReviewInput(const <EarDrillResult>[], _now), isNull);
    });

    test('geçmedi → Again(1), geçti → Good(3); ilk adımda gün 0', () {
      final input = earReviewInput([
        _r(DateTime.utc(2026, 12, 28, 12), passed: false),
        _r(DateTime.utc(2026, 12, 29, 12), passed: true),
      ], _now)!;
      expect(input.steps.map((s) => s.rating), [1, 3]);
      expect(input.steps.first.elapsedDays, 0);
    });

    test('ardışık sonuçlar arası gün kesirlidir', () {
      final input = earReviewInput([
        _r(DateTime.utc(2026, 12, 28, 0), passed: false),
        _r(DateTime.utc(2026, 12, 28, 12), passed: false),
        _r(DateTime.utc(2026, 12, 30, 12), passed: false),
      ], _now)!;
      expect(input.steps[1].elapsedDays, closeTo(0.5, 1e-9));
      expect(input.steps[2].elapsedDays, closeTo(2.0, 1e-9));
    });

    test('girdi zamana göre sıralanır; yalnız son $earWeakWindow sonuç', () {
      final input = earReviewInput([
        _r(DateTime.utc(2026, 12, 30), passed: true),
        _r(DateTime.utc(2026, 12, 26), passed: false),
        _r(DateTime.utc(2026, 12, 28), passed: false),
        _r(DateTime.utc(2026, 12, 24), passed: true),
      ], _now)!;
      expect(input.steps, hasLength(earWeakWindow));
      expect(input.steps.map((s) => s.rating), [1, 1, 3]);
      expect(input.steps[1].elapsedDays, closeTo(2.0, 1e-9));
      expect(input.steps[2].elapsedDays, closeTo(2.0, 1e-9));
    });

    test('daysSinceLast = şimdi − son sonuç; negatifse 0', () {
      final past = earReviewInput([
        _r(DateTime.utc(2026, 12, 29, 12), passed: false),
      ], _now)!;
      expect(past.daysSinceLast, closeTo(2.0, 1e-9));
      final future = earReviewInput([
        _r(DateTime.utc(2027, 1, 2), passed: false),
      ], _now)!;
      expect(future.daysSinceLast, 0);
    });

    test('hedef tutma oranı tek sabit: 0.9', () {
      expect(earReviewDesiredRetention, 0.9);
    });
  });

  group('rankByRecall', () {
    final a = EarWeakPoint(
      lessonId: 'ear-a',
      matched: 10,
      firstTries: 30,
      lastAt: DateTime.utc(2026, 12, 30),
    );
    final b = EarWeakPoint(
      lessonId: 'ear-b',
      matched: 15,
      firstTries: 30,
      lastAt: DateTime.utc(2026, 12, 20),
    );
    final byLesson = <String, List<EarDrillResult>>{
      'ear-a': [
        _r(DateTime.utc(2026, 12, 29), passed: false),
        _r(DateTime.utc(2026, 12, 30), passed: false),
      ],
      'ear-b': [
        _r(DateTime.utc(2026, 12, 19), passed: false),
        _r(DateTime.utc(2026, 12, 20), passed: false),
      ],
    };

    test('en düşük hatırlama olasılığı önce (sıra değişir)', () async {
      final out = await rankByRecall([a, b], byLesson, _FakeScheduler(), _now);
      expect(out.map((p) => p.lessonId), ['ear-b', 'ear-a']);
    });

    test('eşitlikte bugünkü sıralama aynen kalır', () async {
      final s = _FakeScheduler((_) async => 0.5);
      final out = await rankByRecall([a, b], byLesson, s, _now);
      expect(out.map((p) => p.lessonId), ['ear-a', 'ear-b']);
    });

    test('zamanlayıcı null dönerse bugünkü sıralama aynen kalır', () async {
      final s = _FakeScheduler((_) async => null);
      final out = await rankByRecall([a, b], byLesson, s, _now);
      expect(out.map((p) => p.lessonId), ['ear-a', 'ear-b']);
    });

    test('tek bir null bile tüm sıralamayı bugünküne bırakır', () async {
      var n = 0;
      final s = _FakeScheduler((i) async => n++ == 0 ? 0.9 : null);
      final out = await rankByRecall([a, b], byLesson, s, _now);
      expect(out.map((p) => p.lessonId), ['ear-a', 'ear-b']);
    });

    test('zamanlayıcı fırlatırsa bugünkü sıralama kalır', () async {
      final s = _FakeScheduler((_) async => throw StateError('x'));
      final out = await rankByRecall([a, b], byLesson, s, _now);
      expect(out.map((p) => p.lessonId), ['ear-a', 'ear-b']);
    });

    test('satır sayısı ve içerik değişmez', () async {
      final out = await rankByRecall([a, b], byLesson, _FakeScheduler(), _now);
      expect(out.toSet(), {a, b});
      expect(
        await rankByRecall(const [], byLesson, _FakeScheduler(), _now),
        [],
      );
    });
  });

  group('EarWeakPointsStore.weakPoints(scheduler:)', () {
    late Directory root;
    setUp(() => root = Directory.systemTemp.createTempSync('ear_rank_'));
    tearDown(() => root.deleteSync(recursive: true));

    EarWeakPointsStore store() => EarWeakPointsStore(
      directoryProvider: () async => root,
      now: () => _now,
    );

    Future<void> seed(EarWeakPointsStore s) async {
      // ear-a: doğruluk %33 (bugünkü sıra: önce), yeni. ear-b: %50, eski.
      for (final (lesson, day, matched) in [
        ('ear-a', 29, 3),
        ('ear-a', 30, 3),
        ('ear-b', 19, 5),
        ('ear-b', 20, 5),
      ]) {
        await s.record(
          course: earCourseId,
          lessonId: lesson,
          firstTries: 10,
          matched: matched,
          passed: false,
          at: DateTime.utc(2026, 12, day, 9),
        );
      }
    }

    test('zamanlayıcı yok → bugünkü sıra', () async {
      final s = store();
      await seed(s);
      expect((await s.weakPoints()).map((p) => p.lessonId), ['ear-a', 'ear-b']);
    });

    test('sahte zamanlayıcı → sıra değişir; süzgeç aynı', () async {
      final s = store();
      await seed(s);
      final ranked = await s.weakPoints(scheduler: _FakeScheduler());
      expect(ranked.map((p) => p.lessonId), ['ear-b', 'ear-a']);
      final only = await s.weakPoints(
        scheduler: _FakeScheduler(),
        knownLessonIds: {'ear-a'},
      );
      expect(only.map((p) => p.lessonId), ['ear-a']);
    });

    test('null dönen zamanlayıcı → bugünkü sıra aynen', () async {
      final s = store();
      await seed(s);
      final got = await s.weakPoints(
        scheduler: _FakeScheduler((_) async => null),
      );
      expect(got.map((p) => p.lessonId), ['ear-a', 'ear-b']);
    });
  });
}
