import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/audio/audio_capture_channel.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/audio/mic_permission_gate.dart';
import 'package:ostinato/app/first_minutes/first_minutes_controller.dart';
import 'package:ostinato_audio/ostinato_audio.dart';
import 'package:permission_handler/permission_handler.dart';

/// OST-223 KARAKTERİZASYON testleri (kırmızı sayılmaz): permission_handler
/// 13.0.2 / permission_handler_android >=14.1.0 sözleşmesinde mikrofon izni
/// akışı. Android'in yerel mantığı (diyalog, bayraklar) burada KANITLANMAZ;
/// eklentinin gerçek Dart katmanı + bizim gerçek kapımız/denetleyicilerimiz,
/// platform kanalındaki taklit bir Android 14.1 cihazına karşı koşar. Gerçek
/// cihaz kanıtı H1'dedir (🧪 6 tur).
///
/// Taklit sözleşmesi (rehber §2): `status` ASLA permanentlyDenied vermez;
/// ilk red -> denied; ikinci red -> request() sonucu permanentlyDenied;
/// kalıcı redde request() diyaloğsuz ve anında permanentlyDenied döner;
/// "Her seferinde sor" kalıcılığı siler (diyalog yeniden çıkar).
class _AndroidMic {
  bool granted = false;
  bool permanent = false;
  int denials = 0;
  int dialogs = 0;
  int settingsOpened = 0;
  final List<bool> answers = <bool>[];

  /// Kullanıcı ayarlarda "Her seferinde sor" seçti: kalıcı red silinir.
  void askEveryTime() {
    permanent = false;
    denials = 0;
    granted = false;
  }

  void grantInSettings() {
    granted = true;
    permanent = false;
  }

  Future<Object?> handle(MethodCall call) async {
    switch (call.method) {
      case 'checkPermissionStatus':
        return granted ? PermissionStatus.granted.index : 0;
      case 'requestPermissions':
        const int mic = 7; // Permission.microphone.value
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
      case 'openAppSettings':
        settingsOpened++;
        return true;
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
  Future<List<AudioSurfaceState>> tapStart(
    FakeAudioCaptureChannel channel,
  ) async {
    final controller = AudioInputController(channel: channel);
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

  test(
    'karakterizasyon · status Android sözleşmesinde asla kalıcı vermez',
    () async {
      expect(await Permission.microphone.status, PermissionStatus.denied);
      device
        ..answers.addAll(<bool>[false, false])
        ..denials = 0;
      expect(await Permission.microphone.request(), PermissionStatus.denied);
      expect(
        await Permission.microphone.request(),
        PermissionStatus.permanentlyDenied,
      );
      expect(device.permanent, isTrue);
      // Kalıcı red sonrası bile status denied: hüküm status'tan okunamaz.
      expect(await Permission.microphone.status, PermissionStatus.denied);
      expect((await Permission.microphone.status).isPermanentlyDenied, isFalse);
    },
  );

  test(
    'karakterizasyon · verildi: ilk dokunuşta başlar, ikincisi diyaloğsuz',
    () async {
      device.answers.add(true);
      final channel = FakeAudioCaptureChannel();
      final states = await tapStart(channel);
      expect(device.dialogs, 1);
      expect(states.whereType<AudioPermissionDeniedRetriable>(), isEmpty);
      expect(states.whereType<AudioPermissionDeniedPermanent>(), isEmpty);
      expect(MicPermissionGate.knownGranted, isTrue);
      await tapStart(FakeAudioCaptureChannel());
      expect(device.dialogs, 1, reason: 'izin verildikten sonra diyalog yok');
    },
  );

  /// Denetleyicinin kendi başına start'ı (kapı yok): tek istek.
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
    'karakterizasyon · ilk red (tek istek): yeniden denenebilir, ayarlara yönlendirmez, sonraki istek diyalog açar',
    () async {
      device.answers.addAll(<bool>[false, true]);
      final first = await startDirect();
      expect(first.whereType<AudioPermissionDeniedRetriable>(), isNotEmpty);
      expect(first.whereType<AudioPermissionDeniedPermanent>(), isEmpty);
      expect(device.dialogs, 1);
      expect(device.settingsOpened, 0);
      // Sonraki istek: status denied, request() diyalog açar, izin verilir.
      final second = await startDirect();
      expect(device.dialogs, 2);
      expect(second.whereType<AudioPermissionDeniedPermanent>(), isEmpty);
      expect(device.granted, isTrue);
    },
  );

  // KEŞFEDİLEN MEVCUT DAVRANIŞ (yükseltmeden bağımsız; Dart kodu aynı): kapı
  // reddi görünce `start`'ı çağırır (yorumu "no prompt now" der), denetleyici
  // kendi isteğini yeniden açar. Android'de ilk reddden sonraki istek diyaloğu
  // GÖSTERİR; yani tek dokunuşta iki diyalog açılır ve iki "izin verme" aynı
  // dokunuşta kalıcı reddi üretir. Bu test davranışı olduğu gibi kaydeder;
  // düzeltme bu PR'ın kapsamı dışında (ayrı bilet OST-263); bu bir düzeltme
  // beklentisi DEĞİL, mevcut davranışın kaydıdır.
  test(
    'karakterizasyon (mevcut davranış, OST-263) · kapı + denetleyici: Android ilk reddinde tek dokunuşta İKİ diyalog',
    () async {
      device.answers.addAll(<bool>[false, false]);
      final states = await tapStart(FakeAudioCaptureChannel());
      expect(device.dialogs, 2);
      expect(states.last, isA<AudioPermissionDeniedPermanent>());
      expect(device.permanent, isTrue);
    },
  );

  test(
    'karakterizasyon · ikinci red: kalıcı durum; saklanan hüküm yok (ayarlar/izin sıfırlanınca yeniden diyalog)',
    () async {
      device.answers.addAll(<bool>[false, false]);
      final first = await startDirect();
      expect(first.whereType<AudioPermissionDeniedPermanent>(), isEmpty);
      final second = await startDirect();
      expect(second.whereType<AudioPermissionDeniedPermanent>(), isNotEmpty);
      expect(device.permanent, isTrue);

      // Ayarlardan "Her seferinde sor": yeniden başlatmadan, sonraki dokunuş
      // diyalog gösterir ve verilen izin çalışır.
      final dialogsBefore = device.dialogs;
      device
        ..askEveryTime()
        ..answers.add(true);
      final again = await tapStart(FakeAudioCaptureChannel());
      expect(device.dialogs, dialogsBefore + 1);
      expect(again.whereType<AudioPermissionDeniedPermanent>(), isEmpty);
      expect(device.granted, isTrue);
    },
  );

  test(
    'karakterizasyon · ayarlardan izin verilerek dönüş: status granted, diyalog yok',
    () async {
      device.answers.addAll(<bool>[false, false]);
      await tapStart(FakeAudioCaptureChannel());
      await tapStart(FakeAudioCaptureChannel());
      final dialogsBefore = device.dialogs;
      device.grantInSettings();
      expect(await Permission.microphone.status, PermissionStatus.granted);
      final states = await tapStart(FakeAudioCaptureChannel());
      expect(device.dialogs, dialogsBefore);
      expect(states.whereType<AudioPermissionDeniedPermanent>(), isEmpty);
    },
  );

  test(
    'karakterizasyon · YENİDEN AÇILIŞ, kalıcı red sonrası: ilk durum denied, '
    '"izin ver"e basınca request() anında kalıcı -> engelli/ayarlar akışı, '
    'yanıltıcı tekrar-iste döngüsü yok',
    () async {
      // Önceki oturumda iki red: kalıcı.
      device
        ..permanent = true
        ..denials = 2;
      // Uygulama yeniden açıldı: kapı durumu taze.
      MicPermissionGate.resetForTest();
      expect(
        await MicPermissionGate.status(),
        PermissionStatus.denied,
        reason: 'Android status kalıcıyı göstermez: ilk durum "reddedildi"',
      );
      final states = await tapStart(FakeAudioCaptureChannel());
      expect(
        device.dialogs,
        0,
        reason: 'kalıcı redde diyalog açılmaz (request anında döner)',
      );
      expect(
        states.last,
        isA<AudioPermissionDeniedPermanent>(),
        reason: 'ilk dokunuşta engelli/ayarlar durumuna geçer',
      );
      expect(states.whereType<AudioPermissionDeniedRetriable>(), isEmpty);
      // Ek dokunuşlar aynı sonucu verir ve hiçbir zaman diyalog açmaz.
      final repeat = await tapStart(FakeAudioCaptureChannel());
      expect(repeat.last, isA<AudioPermissionDeniedPermanent>());
      expect(device.dialogs, 0);
    },
  );

  test(
    'karakterizasyon · ilk dakikalar sesli yol: verildi / reddedildi / kalıcı',
    () async {
      // verildi
      device.answers.add(true);
      var c = FirstMinutesController();
      await c.requestVoice();
      expect(c.voiceOutcome, VoiceOutcome.granted);
      c.dispose();

      // reddedildi (ilk) sonra kalıcı (ikinci)
      device = _AndroidMic()..answers.addAll(<bool>[false, false]);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('flutter.baseflow.com/permissions/methods'),
            device.handle,
          );
      MicPermissionGate.resetForTest();
      c = FirstMinutesController();
      await c.requestVoice();
      expect(c.voiceOutcome, VoiceOutcome.denied);
      await c.requestVoice();
      expect(c.voiceOutcome, VoiceOutcome.permanent);
      // Kalıcıdan sonra (status denied görünse de) yeniden istek diyaloğ açmaz,
      // sonuç kalıcı kalır.
      final dialogs = device.dialogs;
      await c.requestVoice();
      expect(c.voiceOutcome, VoiceOutcome.permanent);
      expect(device.dialogs, dialogs);
      c.dispose();
    },
  );

  test(
    'karakterizasyon · red sonrası kapı "izin verildi" diye işaretlenmez',
    () async {
      device.answers.addAll(<bool>[false, false]);
      await tapStart(FakeAudioCaptureChannel());
      expect(MicPermissionGate.knownGranted, isFalse);
      expect(device.granted, isFalse);
    },
  );

  test('karakterizasyon · aynı (uzun ömürlü) denetleyici: kalıcı red yapışmaz, '
      'ayarlardan izin verilince yeniden başlar', () async {
    final controller = AudioInputController(channel: FakeAudioCaptureChannel());
    final states = <AudioSurfaceState>[];
    final sub = controller.status.listen(states.add);
    device.answers.addAll(<bool>[false, false]);
    await controller.start(sampleRate: 44100);
    await controller.start(sampleRate: 44100);
    await pumpEventQueue();
    expect(states.last, isA<AudioPermissionDeniedPermanent>());
    device.grantInSettings();
    states.clear();
    await controller.start(sampleRate: 44100);
    await pumpEventQueue();
    expect(states.whereType<AudioPermissionDeniedPermanent>(), isEmpty);
    expect(states.whereType<AudioPermissionDeniedRetriable>(), isEmpty);
    await sub.cancel();
    await controller.dispose();
  });

  test(
    'karakterizasyon · aynı ilk dakikalar denetleyicisi: kalıcıdan sonra '
    'ayarlardan izin verilince (ya da "Her seferinde sor") yeniden denenir',
    () async {
      device.answers.addAll(<bool>[false, false]);
      final c = FirstMinutesController();
      await c.requestVoice();
      await c.requestVoice();
      expect(c.voiceOutcome, VoiceOutcome.permanent);
      device.grantInSettings();
      await c.requestVoice();
      expect(c.voiceOutcome, VoiceOutcome.granted);

      // "Her seferinde sor": kalıcı silinir, aynı örnekte diyalog yeniden çıkar.
      device
        ..askEveryTime()
        ..answers.add(true);
      final dialogs = device.dialogs;
      await c.requestVoice();
      expect(device.dialogs, dialogs + 1);
      expect(c.voiceOutcome, VoiceOutcome.granted);
      c.dispose();
    },
  );

  test(
    'karakterizasyon · iOS: status gerçekten kalıcı verir, kapı istek açmadan başlatır',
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
