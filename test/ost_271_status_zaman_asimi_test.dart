import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/audio/mic_permission_gate.dart';
import 'package:ostinato_audio/ostinato_audio.dart';
import 'package:permission_handler/permission_handler.dart';

/// OST-271: mikrofon izin kapısında `status()` çağrısına zaman aşımı.
///
/// Hata: `MicPermissionGate.run` kapıyı (`_pending`) `status()`'tan ÖNCE alır
/// (OST-266); platform kanalı hiç dönmezse `finally` hiç çalışmaz, kapı kilitli
/// kalır ve sonraki dokunuşlar sessizce yutulur. Düzeltme: `status()` en çok
/// `statusTimeout` (3 sn) beklenir; süre dolunca kapı bırakılır, sonuç ASLA
/// "izin verildi" sayılmaz (izinsiz yakalama başlamaz), `request()` ÇAĞRILMAZ
/// (ikinci pencere yok), denetleyiciye MEVCUT ret devriyle `denied` verilir
/// (mevcut "tekrar dene" yüzeyi, yeni metin yok), geç gelen yanıt yok sayılır.
///
/// Testler `testWidgets`in sahte saatini (`tester.pump(süre)`) ve sahte
/// `Completer`ları kullanır: gerçek 3 sn beklenmez. Kapının `status`/`request`
/// alanları zaten değiştirilebilir.
class _Rig {
  int statusCalls = 0;
  int requestCalls = 0;
  int starts = 0;
  bool mounted = true;

  /// Çağrı sırasına göre `status()`'a verilen tamamlayıcılar.
  final List<Completer<PermissionStatus>> statuses =
      <Completer<PermissionStatus>>[];

  /// `start` içinde `requestForController()`'ın verdiği cevap. Devir YOKSA
  /// denetleyici GERÇEK bir istek açar: o istek eklenti kanalına gider ve sahte
  /// kanal [realRequestAnswer] (ayırt edici `limited`) döner.
  final List<PermissionStatus> handed = <PermissionStatus>[];

  static const PermissionStatus realRequestAnswer = PermissionStatus.limited;

  /// Eklenti kanalına giden GERÇEK `requestPermissions` çağrıları.
  int pluginRequests = 0;

  Future<Object?> pluginHandler(MethodCall call) async {
    if (call.method == 'requestPermissions') {
      pluginRequests++;
      const int mic = 7; // Permission.microphone.value
      return <int, int>{mic: 3}; // limited = "gerçek istek açıldı" işareti
    }
    return null;
  }

  /// Doluysa `start` bunu bekler (yavaş start).
  Completer<void>? holdStart;

  /// `start` devri tüketsin mi (denetleyici tüketir).
  bool consumeHandoff = true;

  Future<PermissionStatus> status() {
    statusCalls++;
    final c = Completer<PermissionStatus>();
    statuses.add(c);
    return c.future;
  }

  Future<PermissionStatus> request() {
    requestCalls++;
    return Future<PermissionStatus>.value(PermissionStatus.granted);
  }

  Future<void> start(Object? action) async {
    starts++;
    if (consumeHandoff) {
      handed.add(await MicPermissionGate.requestForController());
    }
    final hold = holdStart;
    if (hold != null) await hold.future;
  }

  Future<void> tap() => MicPermissionGate.run(
    mounted: () => mounted,
    mint: () => null,
    start: start,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _Rig rig;

  setUp(() {
    rig = _Rig();
    MicPermissionGate.resetForTest();
    MicPermissionGate.status = rig.status;
    MicPermissionGate.request = rig.request;
    const channel = MethodChannel('flutter.baseflow.com/permissions/methods');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, rig.pluginHandler);
    addTearDown(() {
      MicPermissionGate.resetForTest();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });
  });

  const justBefore = Duration(milliseconds: 2999);
  const timeoutPlus = Duration(seconds: 3, milliseconds: 1);

  test('varsayılan süre 3 sn ve resetForTest ona döner', () {
    expect(MicPermissionGate.statusTimeout, const Duration(seconds: 3));
    MicPermissionGate.statusTimeout = const Duration(milliseconds: 5);
    MicPermissionGate.resetForTest();
    expect(MicPermissionGate.statusTimeout, const Duration(seconds: 3));
  });

  testWidgets('dönmeyen status: süre dolunca start TAM 1 kez, devir denied, '
      'request 0, knownGranted false', (tester) async {
    unawaited(rig.tap());
    await tester.pump();
    expect(rig.starts, 0, reason: 'süre dolmadan start yok');
    await tester.pump(justBefore);
    expect(rig.starts, 0);
    await tester.pump(timeoutPlus - justBefore);
    expect(rig.starts, 1);
    expect(rig.handed, <PermissionStatus>[PermissionStatus.denied]);
    expect(
      audioPermissionState(rig.handed.single),
      isA<AudioPermissionDeniedRetriable>(),
    );
    expect(rig.requestCalls, 0, reason: 'ikinci pencere AÇILMAZ');
    expect(rig.pluginRequests, 0, reason: 'denetleyici de istek açmaz');
    expect(MicPermissionGate.knownGranted, isFalse);
  });

  testWidgets('zaman aşımı SONRASI kapı bırakılır: sonraki dokunuş taze '
      'status ile normal akışa girer', (tester) async {
    unawaited(rig.tap());
    await tester.pump(timeoutPlus);
    expect(rig.starts, 1);

    unawaited(rig.tap());
    await tester.pump();
    expect(rig.statusCalls, 2, reason: 'kilit YOK: taze status sorgusu');
    rig.statuses[1].complete(PermissionStatus.granted);
    await tester.pump();
    expect(rig.starts, 2);
    expect(
      rig.handed[1],
      _Rig.realRequestAnswer,
      reason: 'eski zaman aşımının devri bu dokunuşa SIZMAZ (devir yok)',
    );
    expect(MicPermissionGate.knownGranted, isTrue);
  });

  testWidgets('art arda İKİ zaman aşımı: ikisinde de Retriable, kalıcı ret '
      'yüzeyi ASLA, request 0, knownGranted false', (tester) async {
    for (var i = 0; i < 2; i++) {
      unawaited(rig.tap());
      await tester.pump();
      await tester.pump(timeoutPlus);
    }
    expect(rig.statusCalls, 2);
    expect(rig.starts, 2);
    expect(rig.handed, <PermissionStatus>[
      PermissionStatus.denied,
      PermissionStatus.denied,
    ]);
    expect(rig.pluginRequests, 0);
    for (final h in rig.handed) {
      final state = audioPermissionState(h);
      expect(state, isA<AudioPermissionDeniedRetriable>());
      expect(state, isNot(isA<AudioPermissionDeniedPermanent>()));
    }
    expect(rig.requestCalls, 0);
    expect(MicPermissionGate.knownGranted, isFalse);
  });

  testWidgets('geç dönen "granted": yok sayılır — ek start yok, request yok, '
      'knownGranted false, ikinci pencere yok', (tester) async {
    unawaited(rig.tap());
    await tester.pump(timeoutPlus);
    expect(rig.starts, 1);

    rig.statuses[0].complete(PermissionStatus.granted); // geç yanıt
    await tester.pump();
    await tester.pump(const Duration(seconds: 10));
    expect(rig.starts, 1);
    expect(rig.requestCalls, 0);
    expect(rig.statusCalls, 1);
    expect(MicPermissionGate.knownGranted, isFalse);
  });

  testWidgets('geç dönen HATA da yok sayılır (yakalanmamış hata sızmaz)', (
    tester,
  ) async {
    unawaited(rig.tap());
    await tester.pump(timeoutPlus);
    rig.statuses[0].completeError(StateError('geç hata'));
    await tester.pump();
    expect(rig.starts, 1);
    expect(MicPermissionGate.knownGranted, isFalse);
  });

  testWidgets('sınır: süre dolmadan dönen granted eski yolu izler', (
    tester,
  ) async {
    unawaited(rig.tap());
    await tester.pump();
    await tester.pump(justBefore);
    rig.statuses[0].complete(PermissionStatus.granted);
    await tester.pump();
    expect(rig.starts, 1);
    expect(rig.handed, <PermissionStatus>[
      _Rig.realRequestAnswer,
    ], reason: 'devir yok: eski yol');
    expect(MicPermissionGate.knownGranted, isTrue);
    await tester.pump(const Duration(seconds: 10));
    expect(rig.starts, 1, reason: 'zamanlayıcı sonradan ek start üretmez');
  });

  testWidgets('eklentisiz platform (status istisna): eski granted yolu AYNEN', (
    tester,
  ) async {
    MicPermissionGate.status = () =>
        Future<PermissionStatus>.error(MissingPluginException('yok'));
    unawaited(rig.tap());
    await tester.pump();
    expect(rig.starts, 1);
    expect(MicPermissionGate.knownGranted, isTrue);
  });

  testWidgets('eklentinin KENDİ TimeoutException\'ı da denied sayılır '
      '(eklentisiz-platform granted dalına düşmez)', (tester) async {
    MicPermissionGate.status = () =>
        Future<PermissionStatus>.error(TimeoutException('eklenti'));
    unawaited(rig.tap());
    await tester.pump();
    expect(rig.starts, 1);
    expect(rig.handed, <PermissionStatus>[PermissionStatus.denied]);
    expect(rig.pluginRequests, 0);
    expect(MicPermissionGate.knownGranted, isFalse);
  });

  testWidgets('zaman aşımında widget yok (mounted=false): start çağrılmaz, '
      'kapı yine bırakılır', (tester) async {
    rig.mounted = false;
    unawaited(rig.tap());
    await tester.pump(timeoutPlus);
    expect(rig.starts, 0);
    expect(rig.requestCalls, 0);

    rig.mounted = true;
    unawaited(rig.tap());
    await tester.pump();
    expect(rig.statusCalls, 2, reason: 'kapı kilitli kalmadı');
    await tester.pump(timeoutPlus); // ikinci sorgu da süre dolunca biter
    expect(rig.starts, 1);
  });

  testWidgets('devir sahipliği: zaman aşımı start\'ı sürerken gelen ikinci '
      'dokunuş yutulur; start bitince devir temizlenir', (tester) async {
    rig
      ..consumeHandoff = false
      ..holdStart = Completer<void>();
    unawaited(rig.tap());
    await tester.pump(timeoutPlus);
    expect(rig.starts, 1);

    unawaited(rig.tap()); // yavaş start sürerken
    await tester.pump();
    expect(rig.statusCalls, 1, reason: 'ikinci dokunuş kapıda yutuldu');
    expect(rig.starts, 1, reason: 'ikinci start AÇILMAZ');

    rig.holdStart!.complete();
    await tester.pump();

    // `finally` yalnız sahibinin devrini temizledi: sızıntı yok.
    PermissionStatus? after;
    unawaited(MicPermissionGate.requestForController().then((s) => after = s));
    await tester.pump();
    expect(
      after,
      _Rig.realRequestAnswer,
      reason: 'denied devri sonraki başlatmaya sızmaz (devir temizlendi)',
    );

    unawaited(rig.tap());
    await tester.pump();
    expect(rig.statusCalls, 2, reason: 'sonraki dokunuş taze status ile');
    await tester.pump(timeoutPlus); // ikinci sorgu da süre dolunca biter
    expect(rig.starts, 2);
  });
}
