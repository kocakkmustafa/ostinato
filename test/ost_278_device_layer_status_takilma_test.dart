import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_theme.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';
import 'package:ostinato/app/stage/device_layer.dart';
import 'package:ostinato/app/stage/stage_copy.dart';
import 'package:permission_handler/permission_handler.dart';

import 'support/localized_widget_ready.dart';

/// OST-278: cihaz katmanı bilgi kartında mikrofon DURUM sorgusu hiç dönmezse.
///
/// Hata: `DeviceLayer._read` önce `await micStatus()`, sonra profili okuyup
/// `setState`'i ikisinden sonra yapıyordu. Kilit/yükleme/bekleyen ekran YOKTUR
/// (A), ama kayıtlı profil (gürültü satırı) status dönmeyince görünmüyordu
/// (B). Düzeltme: iki okuma ayrı, ayrı `setState`; ZAMAN AŞIMI YOK; geç yanıt
/// yalnız mikrofon satırını tazeler; hiçbir yoldan "granted" üretilmez; ikinci
/// `micStatus` sorgusu yok; profil hatasında satır "ölçülmedi" kalır.
///
/// Sahte saat: `testWidgets` + `tester.pump(süre)`; status `Completer`ları.
void main() {
  late List<Completer<PermissionStatus>> statuses;
  late Future<SetupProfile> Function() profile;
  var latencyOpened = 0;
  var settingsOpened = 0;

  final store = MemorySetupProfileStore(
    SetupProfile(
      room: RoomCheck(floorDb: -60, heard: true, at: DateTime.utc(2026, 11, 1)),
    ),
  );

  Widget layer() => MaterialApp(
    locale: const Locale('en'),
    supportedLocales: appSupportedLocales,
    localizationsDelegates: appLocalizationsDelegates,
    theme: OstinatoThemes.forBrightness(Brightness.light),
    home: Scaffold(
      body: DeviceLayer(
        micStatus: () {
          final c = Completer<PermissionStatus>();
          statuses.add(c);
          return c.future;
        },
        profile: () => profile(),
        openAppSettings: () async {},
        openLatency: () async => latencyOpened++,
        openSettings: () async => settingsOpened++,
      ),
    ),
  );

  Future<void> boot(WidgetTester tester) async {
    await tester.pumpWidget(layer());
    await waitForLocalizedFixture(
      tester,
      languageTag: 'en',
      anchor: find.byKey(const Key('stage-device-layer')),
      reason: 'device layer',
    );
  }

  setUp(() {
    statuses = <Completer<PermissionStatus>>[];
    profile = store.load;
    latencyOpened = 0;
    settingsOpened = 0;
  });

  testWidgets('A: status hiç dönmezse kilit YOK: satırlar var, dokunulur, '
      'yükleme göstergesi yok', (tester) async {
    await boot(tester);
    await tester.pump(const Duration(seconds: 30));
    expect(find.byKey(const Key('stage-device-mic')), findsOneWidget);
    expect(find.byKey(const Key('stage-device-noise')), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    await tester.tap(find.byKey(const Key('stage-device-latency')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('stage-device-settings')));
    await tester.pump();
    expect(latencyOpened, 1);
    expect(settingsOpened, 1);
  });

  testWidgets('B: kayıtlı profil varken gürültü satırı status dönmese de '
      'görünür; mikrofon satırı nötr kalır (granted DEĞİL)', (tester) async {
    await boot(tester);
    await tester.pump(const Duration(seconds: 30));
    expect(find.text(StageCopy.noiseQuiet.$1), findsOneWidget);
    expect(find.text(StageCopy.micAllowed.$1), findsNothing);
    expect(find.text(StageCopy.microphone.$1), findsOneWidget);
    expect(statuses, hasLength(1), reason: 'tek sorgu, ikinci yok');
  });

  testWidgets('geç yanıt YALNIZ mikrofon satırını tazeler, ek sorgu yok', (
    tester,
  ) async {
    await boot(tester);
    await tester.pump(const Duration(seconds: 30));
    statuses.single.complete(PermissionStatus.granted);
    await tester.pump();
    await tester.pump();
    expect(find.text(StageCopy.micAllowed.$1), findsOneWidget);
    expect(find.text(StageCopy.noiseQuiet.$1), findsOneWidget);
    await tester.pump(const Duration(seconds: 30));
    expect(statuses, hasLength(1), reason: 'ikinci micStatus çağrısı yok');
  });

  testWidgets('kontrol: status dönerse iki satır da dolar (eski yol)', (
    tester,
  ) async {
    await boot(tester);
    statuses.single.complete(PermissionStatus.denied);
    await tester.pump();
    await tester.pump();
    expect(find.text(StageCopy.micDenied.$1), findsOneWidget);
    expect(find.text(StageCopy.noiseQuiet.$1), findsOneWidget);
  });

  testWidgets('profil okuması hata verirse satır "ölçülmedi" kalır, çökmez, '
      'mikrofon satırı yine dolar', (tester) async {
    profile = () => Future<SetupProfile>.error(StateError('disk'));
    await boot(tester);
    statuses.single.complete(PermissionStatus.granted);
    await tester.pump();
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text(StageCopy.noiseUnknown.$1), findsOneWidget);
    expect(find.text(StageCopy.micAllowed.$1), findsOneWidget);
  });

  testWidgets('mikrofon sorgusu hata verirse nötr etiket kalır (granted '
      'değil), gürültü satırı dolar', (tester) async {
    await boot(tester);
    statuses.single.completeError(StateError('kanal yok'));
    await tester.pump();
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text(StageCopy.micAllowed.$1), findsNothing);
    expect(find.text(StageCopy.microphone.$1), findsOneWidget);
    expect(find.text(StageCopy.noiseQuiet.$1), findsOneWidget);
  });

  testWidgets('eski (takılı) okuma sonradan dönse de daha yeni cevabı '
      'ezmez', (tester) async {
    await boot(tester); // okuma 1: takılı
    await tester.tap(find.byKey(const Key('stage-device-latency')));
    await tester.pump(); // çıkış döndü → okuma 2
    await tester.pump();
    expect(statuses, hasLength(2));
    statuses[1].complete(PermissionStatus.denied);
    await tester.pump();
    await tester.pump();
    expect(find.text(StageCopy.micDenied.$1), findsOneWidget);
    statuses[0].complete(PermissionStatus.granted); // geç ve ESKİ
    await tester.pump();
    await tester.pump();
    expect(find.text(StageCopy.micDenied.$1), findsOneWidget);
    expect(find.text(StageCopy.micAllowed.$1), findsNothing);
  });

  testWidgets('dispose sonrası gelen geç yanıt hata vermez', (tester) async {
    await boot(tester);
    await tester.pumpWidget(const SizedBox());
    statuses.single.complete(PermissionStatus.granted);
    await tester.pump();
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
