import 'dart:async';

import 'package:ostinato_posture/ostinato_posture.dart';
import 'package:test/test.dart';

/// Broadcast akışa eklenen olay dinleyiciye bir mikro-görev sonra ulaşır.
Future<void> _settle() => Future<void>.delayed(Duration.zero);

void main() {
  group('FakePoseSource — canlı yolun kamerasız test-ikizi', () {
    test('senaryo başa sarar AMA saat geri gitmez; null kare "kişi yok" akar',
        () async {
      // Kaynak sözleşmesi (pose_source.dart): senaryo döngüye girince tUs
      // geri giderse değerlendiricinin cooldown farkı negatif kalır ve
      // gözlem işareti bir daha doğmaz. Bunu 2+ tur ile sınarız.
      final FakePoseSource src =
          FakePoseSource(<double?>[10.0, null, 12.0], stepUs: 1000);
      final List<PoseFrame> got = <PoseFrame>[];
      final StreamSubscription<PoseFrame> sub = src.frames.listen(got.add);

      for (int i = 0; i < 7; i++) {
        src.pushOne();
      }
      await _settle();

      expect(got.map((PoseFrame f) => f.trunkTiltDeg).toList(),
          <double?>[10.0, null, 12.0, 10.0, null, 12.0, 10.0],
          reason: 'senaryo sırayla akar ve sonda başa sarar');
      expect(got.map((PoseFrame f) => f.tUs).toList(),
          <int>[0, 1000, 2000, 3000, 4000, 5000, 6000],
          reason: 'saat sarmaz: her kare öncekinden tam bir adım ileride');

      await sub.cancel();
      await src.dispose();
    });

    test('start zamanlayıcıyla kare akıtır; stop sonrası HİÇ kare akmaz',
        () async {
      final FakePoseSource src =
          FakePoseSource(<double?>[5.0, 6.0], stepUs: 1000);
      int count = 0;
      final StreamSubscription<PoseFrame> sub =
          src.frames.listen((PoseFrame _) => count++);

      final Completer<void> three = Completer<void>();
      final StreamSubscription<PoseFrame> waiter = src.frames.listen((_) {
        if (count >= 3 && !three.isCompleted) three.complete();
      });

      await src.start();
      await three.future.timeout(const Duration(seconds: 5));
      await src.stop();
      await _settle();

      final int atStop = count;
      expect(atStop, greaterThanOrEqualTo(3));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(count, atStop,
          reason: 'stop zamanlayıcıyı iptal eder; durduktan sonra kare akmaz');

      await waiter.cancel();
      await sub.cancel();
      await src.dispose();
    });

    test(
        'başlamamış kaynakta stop zararsız ve tekrarlanabilir; kaynak yine '
        'kullanılabilir kalır (stop dispose DEĞİL)', () async {
      final FakePoseSource src = FakePoseSource(<double?>[1.0]);
      final List<PoseFrame> got = <PoseFrame>[];
      final StreamSubscription<PoseFrame> sub = src.frames.listen(got.add);

      await src.stop();
      await src.stop();
      src.pushOne();
      await _settle();

      expect(got, hasLength(1),
          reason: 'stop akışı kapatmaz; elle itilen kare hâlâ akar');
      expect(got.single.trunkTiltDeg, 1.0);
      await sub.cancel();
      await src.dispose();
    });

    test('durum akışı sessizdir: sahte kaynak yalnız ölçüm kareleri üretir',
        () async {
      // Sözleşme: durum akışı HATTIN hâlini taşır, ölçümü değil. Sahte kaynak
      // izin/kurulum hâli UYDURMAZ.
      final FakePoseSource src = FakePoseSource(<double?>[3.0], stepUs: 1000);
      final List<SurfaceState> states = <SurfaceState>[];
      final StreamSubscription<SurfaceState> sub =
          src.status.listen(states.add);

      await src.start();
      src.pushOne();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      await src.stop();
      await _settle();

      expect(states, isEmpty);
      await sub.cancel();
      await src.dispose();
    });

    test('dispose her iki akışı da kapatır', () async {
      final FakePoseSource src = FakePoseSource(<double?>[1.0]);
      final Future<void> framesDone = src.frames.drain<void>();
      final Future<void> statusDone = src.status.drain<void>();

      await src.dispose();

      await framesDone.timeout(const Duration(seconds: 2));
      await statusDone.timeout(const Duration(seconds: 2));
    });
  });

  group('StaticStatusSource — kurulum/izin yolunu kamerasız sınama', () {
    test('start yalnız verilen hâli yayar ve HİÇ kare üretmez', () async {
      final StaticStatusSource src =
          StaticStatusSource(PermissionDeniedPermanent());
      final List<SurfaceState> states = <SurfaceState>[];
      int frames = 0;
      final StreamSubscription<SurfaceState> s1 = src.status.listen(states.add);
      final StreamSubscription<PoseFrame> s2 =
          src.frames.listen((PoseFrame _) => frames++);

      await src.start();
      await _settle();
      await src.stop();
      await _settle();

      expect(states, hasLength(1));
      expect(states.single, isA<PermissionDeniedPermanent>());
      expect(frames, 0, reason: 'bu kaynak hiç ölçüm karesi üretmez');

      await s1.cancel();
      await s2.cancel();
      await src.dispose();
    });

    test('kurulum hatasının İSİMLİ sebebi yüzeye bozulmadan taşınır', () async {
      final StaticStatusSource src =
          StaticStatusSource(SetupFailed('modelYok'));
      final Future<SurfaceState> first = src.status.first;

      await src.start();

      final SurfaceState got = await first.timeout(const Duration(seconds: 2));
      expect(got, isA<SetupFailed>());
      expect((got as SetupFailed).reason, 'modelYok');
      await src.dispose();
    });

    test('dispose her iki akışı da kapatır', () async {
      final StaticStatusSource src = StaticStatusSource(Starting());
      final Future<void> framesDone = src.frames.drain<void>();
      final Future<void> statusDone = src.status.drain<void>();

      await src.dispose();

      await framesDone.timeout(const Duration(seconds: 2));
      await statusDone.timeout(const Duration(seconds: 2));
    });
  });

  group('SurfaceState — kapalı küme, her hâl ayrı cümle', () {
    /// Tüm hâller için ayrı bir etiket döner; sealed olduğu için derleyici
    /// yeni bir hâl eklendiğinde BU switch'in güncellenmesini zorlar.
    String label(SurfaceState s) => switch (s) {
          Starting() => 'açılıyor',
          PermissionDeniedRetriable() => 'izin: tekrar denenebilir',
          PermissionDeniedPermanent() => 'izin: kalıcı ret (ayarlar)',
          CameraUnavailable(:final String reason) => 'kamera yok: $reason',
          SetupFailed(:final String reason) => 'kurulum patladı: $reason',
          NoPersonVisible() => 'kimse görünmüyor',
          Measuring(:final bool inBand) =>
            inBand ? 'ölçüm: bantta' : 'ölçüm: dışında',
        };

    test('her hâl farklı bir etiket üretir (hiçbiri bir diğerine çökmez)', () {
      final List<SurfaceState> all = <SurfaceState>[
        Starting(),
        PermissionDeniedRetriable(),
        PermissionDeniedPermanent(),
        CameraUnavailable('kameraYok'),
        SetupFailed('modelYok'),
        NoPersonVisible(),
        Measuring(trunkTiltDeg: 4.0, inBand: true),
        Measuring(trunkTiltDeg: 21.0, inBand: false),
      ];
      final Set<String> labels = all.map(label).toSet();
      expect(labels, hasLength(all.length));
      expect(label(CameraUnavailable('kameraYok')), contains('kameraYok'));
      expect(label(SetupFailed('modelYok')), contains('modelYok'));
    });

    test('kalıcı ret ile geçici ret AYRI tiptir (farklı eylem sunulur)', () {
      final PermissionDenied retriable = PermissionDeniedRetriable();
      final PermissionDenied permanent = PermissionDeniedPermanent();
      expect(retriable, isA<PermissionDeniedRetriable>());
      expect(retriable, isNot(isA<PermissionDeniedPermanent>()));
      expect(permanent, isA<PermissionDeniedPermanent>());
      expect(permanent, isNot(isA<PermissionDeniedRetriable>()));
      expect(label(retriable), isNot(label(permanent)),
          reason: 'yüzey iki hâle iki ayrı eylem sunar: tekrar dene ≠ ayarlar');
    });

    test(
        'ölçüm hâli gözlem işaretini yalnız taşıdığı kadar taşır; skor alanı yok',
        () {
      final Measuring inside = Measuring(trunkTiltDeg: 5.0, inBand: true);
      expect(inside.cue, isNull, reason: 'bandın içinde işaret SUSAR');
      final Measuring outside = Measuring(
        trunkTiltDeg: 22.4,
        inBand: false,
        cue: ObservationCue(
          templateId: 'cue.test',
          teacherCount: 3,
          sourceClass: 'ref',
          thresholdDeg: 20.0,
          measuredDeg: 22.4,
        ),
      );
      expect(outside.cue!.slots, <String, String>{
        'n': '3',
        'sourceClass': 'ref',
        'thresholdDeg': '20',
        'measuredDeg': '22',
      });
    });
  });
}
