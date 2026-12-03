import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/audio/audio_capture_channel.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/audio/mic_permission_gate.dart';
import 'package:ostinato_audio/ostinato_audio.dart';
import 'package:permission_handler/permission_handler.dart';

/// OST-263: bir dokunuş = en çok BİR izin isteği.
///
/// Hata (düzeltme öncesi): `MicPermissionGate` reddi görünce `start()`'ı
/// çağırıyor, `AudioInputController` kendi `request()`'ini yeniden açıyordu.
/// Android'de ilk redden sonraki istek diyaloğu GÖSTERİR: tek dokunuşta iki
/// diyalog, iki "izin verme" aynı dokunuşta kalıcı red. Bu testler Android
/// sözleşmesini platform kanalında taklit eder (yerel mantığı KANITLAMAZ; kanıt
/// H1 cihazındadır): status asla kalıcı vermez; ikinci red request() sonucunda
/// kalıcı; kalıcıda request() diyaloğsuz ve anında kalıcı döner.
class _AndroidMic {
  bool granted = false;
  bool permanent = false;
  int denials = 0;
  int dialogs = 0;
  int requestCalls = 0;
  final List<bool> answers = <bool>[];

  Future<Object?> handle(MethodCall call) async {
    switch (call.method) {
      case 'checkPermissionStatus':
        return granted ? 1 : 0;
      case 'requestPermissions':
        const int mic = 7; // Permission.microphone.value
        requestCalls++;
        if (granted) return <int, int>{mic: 1};
        if (permanent) return <int, int>{mic: 4};
        dialogs++;
        final bool allow = answers.isEmpty ? false : answers.removeAt(0);
        if (allow) {
          granted = true;
          return <int, int>{mic: 1};
        }
        denials++;
        if (denials >= 2) {
          permanent = true;
          return <int, int>{mic: 4};
        }
        return <int, int>{mic: 0};
    }
    return null;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _AndroidMic device;

  setUp(() {
    device = _AndroidMic();
    MicPermissionGate.resetForTest();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('flutter.baseflow.com/permissions/methods'),
          device.handle,
        );
    addTearDown(() {
      MicPermissionGate.resetForTest();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('flutter.baseflow.com/permissions/methods'),
            null,
          );
    });
  });

  /// Bir dokunuş: gerçek kapı, ardından gerçek denetleyicinin start'ı.
  Future<List<AudioSurfaceState>> tap() async {
    final controller = AudioInputController(channel: FakeAudioCaptureChannel());
    final states = <AudioSurfaceState>[];
    final sub = controller.status.listen(states.add);
    await MicPermissionGate.run(
      mounted: () => true,
      mint: () => null,
      start: (_) => controller.start(sampleRate: 44100),
    );
    await pumpEventQueue();
    await sub.cancel();
    await controller.dispose();
    return states;
  }

  /// Kapısız doğrudan start (denetleyicinin kendi isteği).
  Future<List<AudioSurfaceState>> startDirect() async {
    final controller = AudioInputController(channel: FakeAudioCaptureChannel());
    final states = <AudioSurfaceState>[];
    final sub = controller.status.listen(states.add);
    await controller.start(sampleRate: 44100);
    await pumpEventQueue();
    await sub.cancel();
    await controller.dispose();
    return states;
  }

  test(
    'tek dokunuş = en çok bir istek: ilk red tek diyalog, yeniden denenebilir',
    () async {
      device.answers.addAll(<bool>[false, false]);
      final states = await tap();
      expect(device.dialogs, 1, reason: 'bir dokunuşta bir diyalog');
      expect(device.requestCalls, 1, reason: 'bir dokunuşta bir istek');
      expect(device.permanent, isFalse);
      expect(states.last, isA<AudioPermissionDeniedRetriable>());
      expect(states.whereType<AudioPermissionDeniedPermanent>(), isEmpty);
      expect(MicPermissionGate.knownGranted, isFalse);
    },
  );

  test(
    'kalıcı red yalnız İKİNCİ bilinçli dokunuşta; sonra diyalog yok',
    () async {
      device.answers.addAll(<bool>[false, false]);
      await tap();
      expect(device.dialogs, 1, reason: 'ilk dokunuş: tek diyalog');
      expect(device.permanent, isFalse, reason: 'ilk dokunuş kalıcı yapmaz');
      final second = await tap();
      expect(device.dialogs, 2);
      expect(second.last, isA<AudioPermissionDeniedPermanent>());
      expect(device.permanent, isTrue);

      final third = await tap();
      expect(device.dialogs, 2, reason: 'kalıcıda yeni diyalog açılmaz');
      expect(third.last, isA<AudioPermissionDeniedPermanent>());
      expect(third.whereType<AudioPermissionDeniedRetriable>(), isEmpty);
    },
  );

  test(
    'izin verildi: ilk dokunuşta bir diyalog, ikincisi diyaloğsuz',
    () async {
      device.answers.add(true);
      final first = await tap();
      expect(device.dialogs, 1);
      expect(first.whereType<AudioPermissionDeniedRetriable>(), isEmpty);
      expect(first.whereType<AudioPermissionDeniedPermanent>(), isEmpty);
      expect(MicPermissionGate.knownGranted, isTrue);
      // Başarılı yol DEĞİŞMEDİ: kapının isteği + denetleyicinin kendi isteği
      // (izin verilmiş, diyaloğsuz granted). Devir yalnız RED'de yazılır.
      expect(device.requestCalls, 2);
      await tap();
      expect(device.dialogs, 1);
    },
  );

  test(
    'devir sızmaz: diyalog açıkken ekran terk edildi (mounted düştü)',
    () async {
      var mounted = true;
      MicPermissionGate.status = () async => PermissionStatus.denied;
      MicPermissionGate.request = () async {
        mounted = false; // kullanıcı diyalog açıkken ekrandan çıktı
        return PermissionStatus.denied;
      };
      var started = 0;
      await MicPermissionGate.run(
        mounted: () => mounted,
        mint: () => null,
        start: (_) async => started++,
      );
      expect(started, 0, reason: 'terk edilen ekranda hiçbir şey başlamaz');
      device.answers.add(true);
      await startDirect();
      expect(
        device.requestCalls,
        1,
        reason: 'sonraki bağımsız start GERÇEK isteği açtı (devir kalmadı)',
      );
      expect(device.granted, isTrue);
    },
  );

  test(
    'devir sızmaz: kapı reddi, start denetleyiciyi hiç çağırmazsa',
    () async {
      device.answers.addAll(<bool>[false, true]);
      await MicPermissionGate.run(
        mounted: () => true,
        mint: () => null,
        start: (_) async {},
      );
      expect(device.requestCalls, 1);
      // Sonraki bağımsız (kapısız) start GERÇEK isteği açar: devir kalmadı.
      final direct = await startDirect();
      expect(
        device.requestCalls,
        2,
        reason: 'devir sonraki başlatmaya sızmadı',
      );
      expect(device.dialogs, 2);
      expect(direct.whereType<AudioPermissionDeniedRetriable>(), isEmpty);
      expect(device.granted, isTrue);
    },
  );

  test('devir sızmaz: start istisna atarsa temizlenir', () async {
    device.answers.addAll(<bool>[false, true]);
    await expectLater(
      MicPermissionGate.run(
        mounted: () => true,
        mint: () => null,
        start: (_) async => throw StateError('start failed'),
      ),
      throwsStateError,
    );
    await startDirect();
    expect(device.requestCalls, 2);
    expect(device.granted, isTrue);
  });

  test('devir sızmaz: mint istisna atarsa temizlenir', () async {
    device.answers.addAll(<bool>[false, true]);
    await expectLater(
      MicPermissionGate.run(
        mounted: () => true,
        mint: () => throw StateError('mint failed'),
        start: (_) async {},
      ),
      throwsStateError,
    );
    await startDirect();
    expect(device.requestCalls, 2);
    expect(device.granted, isTrue);
  });

  test('devir sızmaz: ardışık iki dokunuş birbirinin devrini almaz', () async {
    device.answers.addAll(<bool>[false, true]);
    final first = await tap();
    expect(first.last, isA<AudioPermissionDeniedRetriable>());
    // İkinci dokunuş kendi isteğini açar ve izin verilir; ilk dokunuşun red
    // devri burada tüketilmez.
    final second = await tap();
    expect(device.dialogs, 2);
    expect(second.whereType<AudioPermissionDeniedRetriable>(), isEmpty);
    expect(second.whereType<AudioPermissionDeniedPermanent>(), isEmpty);
    expect(device.granted, isTrue);
  });

  test(
    'istek açıkken gelen ikinci dokunuş kapıda elenir (_pending), istek açmaz',
    () async {
      // Kapının kendi isteğini bir kancayla TUTARIZ (diyalog açıkken): ikinci
      // dokunuş `_pending` yüzünden hiçbir şey yapmaz. (`status()` beklerken
      // gelen çağrı bu testin kapsamı DIŞI: kapıdaki mevcut yarış, OST-263'ün
      // konusu değil.)
      final hold = Completer<PermissionStatus>();
      var gateRequests = 0;
      MicPermissionGate.status = () async => PermissionStatus.denied;
      MicPermissionGate.request = () {
        gateRequests++;
        return hold.future;
      };
      final first = tap();
      await pumpEventQueue();
      final second = tap();
      final b = await second;
      expect(b, isEmpty, reason: 'ikinci dokunuş kapıda elendi');
      hold.complete(PermissionStatus.denied);
      final a = await first;
      expect(gateRequests, 1);
      expect(a.last, isA<AudioPermissionDeniedRetriable>());
      expect(
        device.requestCalls,
        0,
        reason: 'red sonucu devredildi: denetleyici ikinci istek açmadı',
      );
    },
  );

  test('devir penceresinde gelen ikinci çağrı devri almaz', () async {
    device.answers.addAll(<bool>[false]);
    final controller = AudioInputController(channel: FakeAudioCaptureChannel());
    final states = <AudioSurfaceState>[];
    final sub = controller.status.listen(states.add);
    final windowOpen = Completer<void>();
    final release = Completer<void>();
    final first = MicPermissionGate.run(
      mounted: () => true,
      mint: () => null,
      start: (_) async {
        windowOpen.complete(); // devir artık yazılı
        await release.future;
        await controller.start(sampleRate: 44100);
      },
    );
    await windowOpen.future;
    var secondStarted = 0;
    await MicPermissionGate.run(
      mounted: () => true,
      mint: () => null,
      start: (_) async => secondStarted++,
    );
    expect(secondStarted, 0, reason: 'pencerede ikinci çağrı elenir');
    release.complete();
    await first;
    await pumpEventQueue();
    expect(states.last, isA<AudioPermissionDeniedRetriable>());
    expect(
      device.requestCalls,
      1,
      reason: 'yalnız kapının isteği; devir tüketildi',
    );
    await sub.cancel();
    await controller.dispose();
  });

  test(
    'yarış: iki çağrı status() beklemesinden geçse de B, A\'nın devrini silemez',
    () async {
      // OST-266 yarışı (iki çağrı `_pending` kurulmadan kapıdan geçer) bu PR'da
      // DÜZELTİLMEDİ; burada yalnız B'nin `finally`'sinin A'nın devrini silmediği
      // (A yeniden sormadığı) sabitlenir. B'nin start'ı hemen döner (denetleyici
      // `capture_owner_busy` gibi).
      var statusCalls = 0;
      final bothInStatus = Completer<void>();
      MicPermissionGate.status = () async {
        if (++statusCalls == 2) bothInStatus.complete();
        await bothInStatus.future;
        return PermissionStatus.denied;
      };
      MicPermissionGate.request = () async => PermissionStatus.denied;
      final controller = AudioInputController(
        channel: FakeAudioCaptureChannel(),
      );
      final states = <AudioSurfaceState>[];
      final sub = controller.status.listen(states.add);
      final releaseA = Completer<void>();
      final a = MicPermissionGate.run(
        mounted: () => true,
        mint: () => null,
        start: (_) async {
          await releaseA.future;
          await controller.start(sampleRate: 44100);
        },
      );
      final b = MicPermissionGate.run(
        mounted: () => true,
        mint: () => null,
        start: (_) async {},
      );
      await b;
      releaseA.complete();
      await a;
      await pumpEventQueue();
      expect(
        device.requestCalls,
        0,
        reason: 'A devri tüketti, yeniden sormadı',
      );
      expect(states.last, isA<AudioPermissionDeniedRetriable>());
      await sub.cancel();
      await controller.dispose();
    },
  );

  test(
    'iOS: status kalıcı verir, kapı istek açmadan başlatır (değişmez)',
    () async {
      var requested = 0;
      var started = 0;
      MicPermissionGate.status = () async => PermissionStatus.permanentlyDenied;
      MicPermissionGate.request = () async {
        requested++;
        return PermissionStatus.permanentlyDenied;
      };
      await MicPermissionGate.run(
        mounted: () => true,
        mint: () => null,
        start: (_) async => started++,
      );
      expect(requested, 0);
      expect(started, 1);
    },
  );
}
