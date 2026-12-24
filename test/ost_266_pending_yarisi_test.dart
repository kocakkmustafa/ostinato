import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/audio/audio_capture_channel.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/audio/mic_permission_gate.dart';
import 'package:ostinato_audio/ostinato_audio.dart';
import 'package:permission_handler/permission_handler.dart';

/// OST-266: kapıdaki `_pending` yarışı.
///
/// Hata: `MicPermissionGate.run` `_pending`'i `status()` beklemesinden SONRA
/// kuruyordu. `status()` beklerken gelen ikinci çağrı kapıdan geçiyor, iki çağrı
/// da (a) ayrı `request()` açıyor (Android'de eşzamanlı ikinci istek diyaloğsuz
/// hata verir), (b) granted/kalıcı yolunda iki kez `start` çağırıyor, (c) ters
/// sırada biten çağrılar devri yanlış sahibe bırakıp denetleyiciyi GERÇEK bir
/// istek açmaya itiyordu (#279 gözden geçirenin iki notu).
///
/// Düzeltme: `_pending` `status()`'tan ÖNCE kurulur ve her çıkışta bırakılır;
/// granted/kalıcı/kısıtlı yolunda `start`'tan hemen önce bırakılır (davranış
/// korunur). Android eşzamanlı ikinci istek davranışı eklenti KAYNAĞINDAN
/// okundu (permission_handler_android 14.1.1 PermissionManager.java, ilk
/// istek sürerken ikinci istek hata döner); cihazda DOĞRULANMADI (H1). iOS'ta
/// eşzamanlı ikinci istek davranışı DOĞRULANMADI.
class _AndroidMic {
  bool granted = false;
  bool permanent = false;
  int denials = 0;
  int dialogs = 0;
  int requestCalls = 0;
  int concurrentRejections = 0;
  int _inFlight = 0;
  final List<bool> answers = <bool>[];

  /// Doluysa `requestPermissions` bunu bekler (diyalog açık).
  Completer<void>? hold;

  Future<Object?> handle(MethodCall call) async {
    switch (call.method) {
      case 'checkPermissionStatus':
        return granted ? 1 : 0;
      case 'requestPermissions':
        const int mic = 7; // Permission.microphone.value
        requestCalls++;
        if (_inFlight > 0) {
          // permission_handler_android PermissionManager.requestPermissions:
          // pendingRequestCount > 0 -> errorCallback (diyaloğsuz hata).
          concurrentRejections++;
          throw PlatformException(
            code: 'PermissionHandler.PermissionManager',
            message: 'A request for permissions is already running',
          );
        }
        _inFlight++;
        try {
          final Completer<void>? gate = hold;
          if (gate != null) await gate.future;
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
        } finally {
          _inFlight--;
        }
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

  Future<void> gateRun({
    required Future<void> Function() start,
    bool Function()? mounted,
  }) => MicPermissionGate.run(
    mounted: mounted ?? () => true,
    mint: () => null,
    start: (_) => start(),
  );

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

  // ---------------------------------------------------------------------------
  // KIRMIZI (düzeltme öncesi düşer): `status()` beklerken gelen ikinci çağrı.
  // ---------------------------------------------------------------------------

  test(
    'status() beklerken iki çağrı: kapının request()\'i en çok BİR kez',
    () async {
      final statusGate = Completer<PermissionStatus>();
      var requests = 0;
      var starts = 0;
      MicPermissionGate.status = () => statusGate.future;
      MicPermissionGate.request = () async {
        requests++;
        return PermissionStatus.denied;
      };
      // `pumpEventQueue` YOK: ikinci çağrı birincinin `status()` beklemesi
      // sürerken gelir.
      final a = gateRun(start: () async => starts++);
      final b = gateRun(start: () async => starts++);
      statusGate.complete(PermissionStatus.denied);
      await Future.wait<void>(<Future<void>>[a, b]);
      expect(requests, 1, reason: 'iki çağrı = tek dokunuş = tek istek');
      expect(starts, 1, reason: 'ikinci çağrı kapıda elenir');
    },
  );

  test(
    'status() beklerken iki çağrı, izin verilmiş: start en çok BİR kez',
    () async {
      final statusGate = Completer<PermissionStatus>();
      var starts = 0;
      MicPermissionGate.status = () => statusGate.future;
      final a = gateRun(start: () async => starts++);
      final b = gateRun(start: () async => starts++);
      statusGate.complete(PermissionStatus.granted);
      await Future.wait<void>(<Future<void>>[a, b]);
      expect(starts, 1, reason: 'çift başlatma yok');
      expect(MicPermissionGate.knownGranted, isTrue);
    },
  );

  test(
    'status() beklerken iki çağrı, kalıcı red (iOS biçimi): start BİR kez, istek yok',
    () async {
      final statusGate = Completer<PermissionStatus>();
      var requests = 0;
      var starts = 0;
      MicPermissionGate.status = () => statusGate.future;
      MicPermissionGate.request = () async {
        requests++;
        return PermissionStatus.permanentlyDenied;
      };
      final a = gateRun(start: () async => starts++);
      final b = gateRun(start: () async => starts++);
      statusGate.complete(PermissionStatus.permanentlyDenied);
      await Future.wait<void>(<Future<void>>[a, b]);
      expect(requests, 0);
      expect(starts, 1, reason: 'çift başlatma yok');
    },
  );

  test(
    'ters sıra: ilk çağrı ikinciden ÖNCE biterse ikinci çağrı gerçek istek açamaz',
    () async {
      // #279 gözden geçirenin notu: A'nın start'ı B'den ÖNCE dönerse A'nın
      // devri silinir; geç gelen B kendi start'ında devri bulamaz ve
      // denetleyici GERÇEK bir istek açar.
      device.answers.addAll(<bool>[false, false, false]);
      final statusGate = Completer<PermissionStatus>();
      MicPermissionGate.status = () => statusGate.future;
      final releaseB = Completer<void>();
      var bStarted = 0;
      final controllerA = AudioInputController(
        channel: FakeAudioCaptureChannel(),
      );
      final controllerB = AudioInputController(
        channel: FakeAudioCaptureChannel(),
      );
      final aStates = <AudioSurfaceState>[];
      final bStates = <AudioSurfaceState>[];
      final subA = controllerA.status.listen(aStates.add);
      final subB = controllerB.status.listen(bStates.add);
      final a = gateRun(start: () => controllerA.start(sampleRate: 44100));
      final b = gateRun(
        start: () async {
          bStarted++;
          await releaseB.future; // A tamamen bittikten SONRA gelir
          await controllerB.start(sampleRate: 44100);
        },
      );
      statusGate.complete(PermissionStatus.denied);
      await a;
      releaseB.complete();
      await b;
      await pumpEventQueue();
      expect(
        device.requestCalls,
        1,
        reason: 'yalnız kapının tek isteği; denetleyici ikinci istek açmadı',
      );
      expect(bStarted, 0, reason: 'ikinci çağrı kapıda elendi');
      expect(aStates.last, isA<AudioPermissionDeniedRetriable>());
      expect(bStates, isEmpty);
      await subA.cancel();
      await subB.cancel();
      await controllerA.dispose();
      await controllerB.dispose();
    },
  );

  test(
    'Android: eşzamanlı ikinci request() istisna sızdırmaz (ikinci çağrı kapıda elenir)',
    () async {
      // Platform taklidi eklenti kaynağını yansıtır (ilk istek sürerken ikinci
      // istek PlatformException); cihazda DOĞRULANMADI.
      device
        ..answers.add(false)
        ..hold = Completer<void>();
      final statusGate = Completer<PermissionStatus>();
      MicPermissionGate.status = () => statusGate.future;
      var starts = 0;
      final a = gateRun(start: () async => starts++);
      final b = gateRun(start: () async => starts++);
      statusGate.complete(PermissionStatus.denied);
      await pumpEventQueue();
      device.hold!.complete();
      await expectLater(
        Future.wait<void>(<Future<void>>[a, b]),
        completes,
        reason: 'ikinci çağrı PlatformException ile kullanıcıya sızmaz',
      );
      expect(device.concurrentRejections, 0);
      expect(device.requestCalls, 1);
    },
  );

  test(
    'status() beklerken ikinci çağrı ne istek açar ne A\'nın devrine dokunur',
    () async {
      // OST-263'teki "iki çağrı status() beklemesinden geçse de B, A'nın devrini
      // silemez" testinin YERİNE (aynı amaç, daha güçlü değişmez): B artık
      // `status()`'a hiç girmez; ne istek açar, ne start çağırır, ne devre
      // dokunur; A devri tüketir, denetleyici yeniden sormaz.
      final statusGate = Completer<PermissionStatus>();
      var gateRequests = 0;
      var statusCalls = 0;
      MicPermissionGate.status = () {
        statusCalls++;
        return statusGate.future;
      };
      MicPermissionGate.request = () async {
        gateRequests++;
        return PermissionStatus.denied;
      };
      final controller = AudioInputController(
        channel: FakeAudioCaptureChannel(),
      );
      final states = <AudioSurfaceState>[];
      final sub = controller.status.listen(states.add);
      final releaseA = Completer<void>();
      var bStarted = 0;
      final a = gateRun(
        start: () async {
          await releaseA.future;
          await controller.start(sampleRate: 44100);
        },
      );
      final b = gateRun(start: () async => bStarted++);
      await pumpEventQueue(); // A'nın status()'u hâlâ açık
      expect(statusCalls, 1, reason: 'B `status()`\'a girmedi');
      statusGate.complete(PermissionStatus.denied);
      await pumpEventQueue();
      releaseA.complete();
      await Future.wait<void>(<Future<void>>[a, b]);
      await pumpEventQueue();
      expect(gateRequests, 1);
      expect(bStarted, 0);
      expect(
        device.requestCalls,
        0,
        reason: 'A devri tüketti, denetleyici yeniden sormadı',
      );
      expect(states.last, isA<AudioPermissionDeniedRetriable>());
      expect(states.whereType<AudioPermissionDeniedRetriable>(), hasLength(1));
      await sub.cancel();
      await controller.dispose();
    },
  );

  // ---------------------------------------------------------------------------
  // KORUMA (bugünkü sözleşme; düzeltmeden önce de sonra da GEÇMELİ).
  // ---------------------------------------------------------------------------

  test(
    'ardışık: A tüketti, sonra B yazdı: iki dokunuşun reddi karışmaz',
    () async {
      device.answers.addAll(<bool>[false, false]);
      final first = await tap();
      expect(first.last, isA<AudioPermissionDeniedRetriable>());
      expect(device.dialogs, 1);
      final second = await tap();
      expect(
        second.last,
        isA<AudioPermissionDeniedPermanent>(),
        reason: 'B kendi reddini yazdı (A\'nın devri tüketilmişti)',
      );
      expect(device.dialogs, 2);
      expect(device.requestCalls, 2, reason: 'her dokunuş en çok bir istek');
    },
  );

  test(
    'status() beklerken ekran terk edildi (mounted düştü): sonraki çağrı çalışır',
    () async {
      var mounted = true;
      final statusGate = Completer<PermissionStatus>();
      MicPermissionGate.status = () => statusGate.future;
      var starts = 0;
      final a = gateRun(start: () async => starts++, mounted: () => mounted);
      mounted = false;
      statusGate.complete(PermissionStatus.denied);
      await a;
      expect(starts, 0, reason: 'terk edilen ekranda start yok');
      MicPermissionGate.status = () async => PermissionStatus.granted;
      await gateRun(start: () async => starts++);
      expect(starts, 1, reason: '_pending takılı kalmadı');
    },
  );

  test(
    'status() istisna atarsa (eklenti yok): eski sıra, başlar, _pending temiz',
    () async {
      MicPermissionGate.status = () async => throw StateError('no plugin');
      var starts = 0;
      await gateRun(start: () async => starts++);
      expect(starts, 1);
      expect(MicPermissionGate.knownGranted, isTrue);
      await gateRun(start: () async => starts++);
      expect(starts, 2, reason: '_pending takılı kalmadı');
    },
  );

  test('granted yolunda start istisna atarsa _pending temiz kalır', () async {
    MicPermissionGate.status = () async => PermissionStatus.granted;
    await expectLater(
      gateRun(start: () async => throw StateError('start failed')),
      throwsStateError,
    );
    var starts = 0;
    await gateRun(start: () async => starts++);
    expect(starts, 1, reason: '_pending takılı kalmadı');
  });

  test(
    'izin verilmişken start sürerken ikinci dokunuş ELENMEZ (davranış korunur)',
    () async {
      // `_pending`, status()'tan sonra granted yolunda start'tan ÖNCE bırakılır:
      // start boyunca kapı kilitli değildir. (O2-065: ret yolunda kilitlidir.)
      MicPermissionGate.status = () async => PermissionStatus.granted;
      final releaseA = Completer<void>();
      var starts = 0;
      final a = gateRun(
        start: () async {
          starts++;
          await releaseA.future;
        },
      );
      await pumpEventQueue();
      expect(starts, 1);
      await gateRun(start: () async => starts++);
      expect(starts, 2, reason: 'ikinci dokunuş start sürerken elenmez');
      releaseA.complete();
      await a;
    },
  );

  test(
    'erken bırakan A, sonradan kapıyı alan B\'nin kilidini silmez (holding)',
    () async {
      // A: izin verilmiş → kapıyı start'tan önce bırakır, start yavaş sürer.
      // B: A'nın start'ı sürerken kapıyı alır (durum artık "denied") ve diyalog
      // isteğinde bekler. A biterken B'nin kilidini silerse C kapıdan geçip
      // ikinci bir istek açardı.
      var statusCalls = 0;
      MicPermissionGate.status = () async => ++statusCalls == 1
          ? PermissionStatus.granted
          : PermissionStatus.denied;
      final holdB = Completer<PermissionStatus>();
      var requests = 0;
      MicPermissionGate.request = () {
        requests++;
        return holdB.future;
      };
      final releaseA = Completer<void>();
      final a = gateRun(start: () => releaseA.future);
      await pumpEventQueue();
      MicPermissionGate.knownGranted = false; // B yeniden sorsun
      final b = gateRun(start: () async {});
      await pumpEventQueue();
      expect(requests, 1, reason: 'B kapıyı aldı, diyalog isteğinde bekliyor');
      releaseA.complete();
      await a;
      var cStarts = 0;
      await gateRun(start: () async => cStarts++);
      expect(requests, 1, reason: 'C, B\'nin kilidine takılır, istek açmaz');
      expect(cStarts, 0);
      holdB.complete(PermissionStatus.denied);
      await b;
    },
  );
}
