import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_theme.dart';
import 'package:ostinato/app/practice/setup/setup_audio_controller.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';
import 'package:ostinato/app/stage/device_layer.dart';
import 'package:ostinato/app/stage/stage_copy.dart';
import 'package:permission_handler/permission_handler.dart';

import 'support/localized_widget_ready.dart';

/// OST-278: cihaz katmanı bilgi kartında mikrofon DURUM sorgusu hiç dönmezse.
///
/// `DeviceLayer._read` önce `await micStatus()`, sonra profili okur ve
/// `setState`'i ikisinden sonra yapar. Sorular:
///  A. Kilit/yükleme/bekleyen ekran var mı? (dokunma, satırlar, gösterge)
///  B. Profil (gürültü) satırı, kayıtlı veri olduğu halde, status'a bağlı mı?
/// Sahte saat: `testWidgets` + `tester.pump(süre)`; status `Completer`ı hiç
/// tamamlanmaz (testin sonunda tamamlanır: bekleyen iş kalmasın).
void main() {
  late Completer<PermissionStatus> status;
  var latencyOpened = 0;
  var settingsOpened = 0;

  final store = MemorySetupProfileStore(
    SetupProfile(
      room: RoomCheck(floorDb: -60, heard: true, at: DateTime.utc(2026, 11, 1)),
    ),
  );

  Future<void> boot(WidgetTester tester) async {
    status = Completer<PermissionStatus>();
    latencyOpened = 0;
    settingsOpened = 0;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        supportedLocales: appSupportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        theme: OstinatoThemes.forBrightness(Brightness.light),
        home: Scaffold(
          body: DeviceLayer(
            micStatus: () => status.future,
            profile: store.load,
            openAppSettings: () async {},
            openLatency: () async => latencyOpened++,
            openSettings: () async => settingsOpened++,
          ),
        ),
      ),
    );
    await waitForLocalizedFixture(
      tester,
      languageTag: 'en',
      anchor: find.byKey(const Key('stage-device-layer')),
      reason: 'device layer',
    );
  }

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
    status.complete(PermissionStatus.granted);
    await tester.pump();
  });

  testWidgets('B: kayıtlı profil varken gürültü satırı status dönmese de '
      'görünmeli', (tester) async {
    await boot(tester);
    await tester.pump(const Duration(seconds: 30));
    expect(
      find.text(StageCopy.noiseQuiet.$1),
      findsOneWidget,
      reason: 'profil okunabilir; mikrofon sorgusunu beklememeli',
    );
    status.complete(PermissionStatus.granted);
    await tester.pump();
  });

  testWidgets('kontrol: status dönerse iki satır da dolar (eski yol)', (
    tester,
  ) async {
    await boot(tester);
    status.complete(PermissionStatus.granted);
    await tester.pump();
    await tester.pump();
    expect(find.text(StageCopy.micAllowed.$1), findsOneWidget);
    expect(find.text(StageCopy.noiseQuiet.$1), findsOneWidget);
  });
}
