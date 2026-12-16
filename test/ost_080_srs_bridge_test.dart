// OST-080 dilim 2 — FSRS köprüsü: py-fsrs (MIT, cb8b14e5) `test_memo_state`
// altın değerleri köprü üzerinden aynı sonucu verir; Rust yükleme/hata
// durumunda zamanlayıcı `null` döner ve sayaç artar (geri dönüş). Kalıp:
// `test/rust_smoke_test.dart`. Bu testler ÖNCE KIRMIZI yazıldı.
import 'dart:io';

import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart'
    show ExternalLibrary;
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/course/ear_review_schedule.dart';
import 'package:ostinato/app/course/rust_ear_review_scheduler.dart';
import 'package:ostinato/src/rust/api.dart';
import 'package:ostinato/src/rust/frb_generated.dart';

String _hostLibraryPath() {
  final (os, ext) = Platform.isMacOS
      ? ('macos', 'dylib')
      : Platform.isLinux
      ? ('linux', 'so')
      : throw UnsupportedError('Yalnız macOS/Linux ana makine');
  final file = File(
    '${Directory.current.path}/build/native_assets/$os/libostinato_native.$ext',
  );
  if (!file.existsSync()) fail('Rust kütüphanesi yok: ${file.path}');
  return file.path;
}

void main() {
  group('köprü (srsSchedule)', () {
    setUpAll(() async {
      await RustLib.init(
        externalLibrary: ExternalLibrary.open(_hostLibraryPath()),
      );
    });
    tearDownAll(RustLib.dispose);

    // py-fsrs test_memo_state: Again, Good x5; 0,0,1,3,8,21 gün.
    const golden = <SrsReview>[
      SrsReview(rating: 1, elapsedDays: 0),
      SrsReview(rating: 3, elapsedDays: 0),
      SrsReview(rating: 3, elapsedDays: 1),
      SrsReview(rating: 3, elapsedDays: 3),
      SrsReview(rating: 3, elapsedDays: 8),
      SrsReview(rating: 3, elapsedDays: 21),
    ];

    test('altın değer: kararlılık ve zorluk py-fsrs ile eşit', () {
      final s = srsSchedule(
        reviews: golden,
        daysSinceLast: 0,
        desiredRetention: 0.9,
      );
      expect(s.stability, closeTo(53.62691, 1e-4));
      expect(s.difficulty, closeTo(6.3574867, 1e-4));
      expect(s.retrievabilityNow, closeTo(1.0, 1e-12));
      expect(s.intervalDays, 54);
    });

    test('hatalar köprüde HATA olur (boş, geçersiz not, negatif gün)', () {
      expect(
        () => srsSchedule(
          reviews: const <SrsReview>[],
          daysSinceLast: 0,
          desiredRetention: 0.9,
        ),
        throwsA(anything),
      );
      expect(
        () => srsSchedule(
          reviews: const [SrsReview(rating: 0, elapsedDays: 0)],
          daysSinceLast: 0,
          desiredRetention: 0.9,
        ),
        throwsA(anything),
      );
      expect(
        () => srsSchedule(
          reviews: golden,
          daysSinceLast: -1,
          desiredRetention: 0.9,
        ),
        throwsA(anything),
      );
    });

    test('Rust zamanlayıcı: gerçek değer döner, geri dönüş sayılmaz', () async {
      final scheduler = RustEarReviewScheduler(loader: () async {});
      final r = await scheduler.retrievabilityNow(
        EarReviewInput(
          steps: [
            for (final s in golden)
              EarReviewStep(rating: s.rating, elapsedDays: s.elapsedDays),
          ],
          daysSinceLast: 0,
        ),
      );
      expect(r, closeTo(1.0, 1e-12));
      expect(scheduler.fallbackCount, 0);
    });

    test('Rust hatası (geçersiz girdi) → null ve sayaç artar', () async {
      final scheduler = RustEarReviewScheduler(loader: () async {});
      final r = await scheduler.retrievabilityNow(
        const EarReviewInput(steps: [], daysSinceLast: 0),
      );
      expect(r, isNull);
      expect(scheduler.fallbackCount, 1);
    });
  });

  test('yükleme hatası → null, bir kez denenir, sayaç artar', () async {
    var loads = 0;
    final scheduler = RustEarReviewScheduler(
      loader: () async {
        loads++;
        throw StateError('no library');
      },
    );
    const input = EarReviewInput(
      steps: [EarReviewStep(rating: 1, elapsedDays: 0)],
      daysSinceLast: 1,
    );
    expect(await scheduler.retrievabilityNow(input), isNull);
    expect(await scheduler.retrievabilityNow(input), isNull);
    expect(loads, 1);
    expect(scheduler.fallbackCount, 2);
  });
}
