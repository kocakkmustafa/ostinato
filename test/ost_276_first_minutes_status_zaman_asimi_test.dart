import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_theme.dart';
import 'package:ostinato/app/audio/mic_permission_gate.dart';
import 'package:ostinato/app/design/widgets.dart';
import 'package:ostinato/app/first_minutes/first_minutes_controller.dart';
import 'package:ostinato/app/first_minutes/first_minutes_copy.dart';
import 'package:ostinato/app/first_minutes/first_three_minutes_screen.dart';
import 'package:permission_handler/permission_handler.dart';

import 'support/localized_widget_ready.dart';

/// OST-276: ilk dakikalar akışında mikrofon izin DURUMU sorgusu takılmamalı.
///
/// Hata: `FirstMinutesController.requestVoice` `MicPermissionGate.status()`
/// çağrısını süresiz bekler. Platform kanalı hiç dönmezse `voiceBusy` hep true
/// kalır: "Use your voice" düğmesi devre dışı, sonuç yok, tekrar deneme yok
/// (ekran bekler). Düzeltme: aynı `MicPermissionGate.statusTimeout` (OST-271,
/// 3 sn, tek yerde) süresi dolunca akış `denied` ile biter (ASLA "izin
/// verildi" değil), `request()` ÇAĞRILMAZ (ikinci pencere yok), `voiceBusy`
/// bırakılır (tekrar dokunuş taze sorgu açar), geç yanıt yok sayılır. Var
/// olan `denied` yüzeyi kullanılır, yeni metin yok.
///
/// Sahte saat: `testWidgets` + `tester.pump(süre)`; sahte `Completer`lar.
class _Rig {
  int statusCalls = 0;
  int requestCalls = 0;
  final List<Completer<PermissionStatus>> statuses =
      <Completer<PermissionStatus>>[];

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
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _Rig rig;
  late FirstMinutesController c;

  setUp(() {
    rig = _Rig();
    MicPermissionGate.resetForTest();
    MicPermissionGate.status = rig.status;
    MicPermissionGate.request = rig.request;
    c = FirstMinutesController();
    addTearDown(() {
      c.dispose();
      MicPermissionGate.resetForTest();
    });
  });

  final justBefore =
      MicPermissionGate.statusTimeout - const Duration(milliseconds: 1);
  final timeoutPlus =
      MicPermissionGate.statusTimeout + const Duration(milliseconds: 1);

  testWidgets(
    'dönmeyen status: süre dolunca voiceBusy bırakılır, sonuç denied, '
    'request 0',
    (tester) async {
      unawaited(c.requestVoice());
      await tester.pump();
      expect(c.voiceBusy, isTrue);
      await tester.pump(justBefore);
      expect(c.voiceBusy, isTrue, reason: 'süre dolmadan bekler');
      expect(c.voiceOutcome, VoiceOutcome.none);
      await tester.pump(timeoutPlus - justBefore);
      expect(c.voiceBusy, isFalse, reason: 'takılı kalmamalı');
      expect(c.voiceOutcome, VoiceOutcome.denied, reason: 'ASLA granted değil');
      expect(rig.requestCalls, 0, reason: 'ikinci pencere AÇILMAZ');
    },
  );

  testWidgets('zaman aşımından sonra tekrar dokunuş taze status sorar', (
    tester,
  ) async {
    unawaited(c.requestVoice());
    await tester.pump(timeoutPlus);
    expect(c.voiceBusy, isFalse);
    expect(rig.statusCalls, 1);
    c.chooseVoice(); // ekran: Geri → "Use your voice" (sonuç none)
    unawaited(c.requestVoice());
    await tester.pump();
    expect(rig.statusCalls, 2, reason: 'kilit yok: taze sorgu');
    rig.statuses[1].complete(PermissionStatus.permanentlyDenied);
    await tester.pump();
    expect(c.voiceOutcome, VoiceOutcome.permanent);
  });

  testWidgets('geç dönen granted yok sayılır', (tester) async {
    unawaited(c.requestVoice());
    await tester.pump(timeoutPlus);
    expect(c.voiceOutcome, VoiceOutcome.denied);
    rig.statuses[0].complete(PermissionStatus.granted);
    await tester.pump();
    await tester.pump(timeoutPlus);
    expect(c.voiceOutcome, VoiceOutcome.denied, reason: 'geç yanıt okunmaz');
    expect(c.voiceBusy, isFalse);
    expect(rig.requestCalls, 0);
    expect(rig.statusCalls, 1);
  });

  testWidgets('süre dolmadan dönen granted eski yolu izler', (tester) async {
    unawaited(c.requestVoice());
    await tester.pump(justBefore);
    rig.statuses[0].complete(PermissionStatus.granted);
    await tester.pump();
    expect(c.voiceOutcome, VoiceOutcome.granted);
    expect(c.voiceBusy, isFalse);
    expect(rig.requestCalls, 0);
    await tester.pump(timeoutPlus); // zamanlayıcı kalmadı
  });

  testWidgets('status hata verirse eski yol: denied (zaman aşımı değil)', (
    tester,
  ) async {
    MicPermissionGate.status = () =>
        Future<PermissionStatus>.error(StateError('x'));
    await c.requestVoice();
    expect(c.voiceOutcome, VoiceOutcome.denied);
    expect(c.voiceBusy, isFalse);
  });

  testWidgets(
    'açık sistem penceresi zaman aşımsız kalır: yavaş okuyan beklenir',
    (tester) async {
      final dialog = Completer<PermissionStatus>();
      MicPermissionGate.status = () async => PermissionStatus.denied;
      MicPermissionGate.request = () {
        rig.requestCalls++;
        // Pencere uygulamayı öne çıkmış olmaktan alır (O2-067: süre yalnız
        // uygulama öndeyken, yani pencere YOKKEN işler).
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        return dialog.future;
      };
      unawaited(c.requestVoice());
      await tester.pump(const Duration(seconds: 60));
      expect(
        c.voiceBusy,
        isTrue,
        reason: 'kullanıcı pencerede sınırsız bekleyebilir',
      );
      dialog.complete(PermissionStatus.granted);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(c.voiceOutcome, VoiceOutcome.granted);
      expect(rig.requestCalls, 1);
    },
  );
  testWidgets(
    'ekran: zaman aşımında mevcut "reddedildi" metni + devam düğmesi, '
    'Geri ile taze sorgu',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          supportedLocales: appSupportedLocales,
          localizationsDelegates: appLocalizationsDelegates,
          theme: OstinatoThemes.forBrightness(Brightness.light),
          home: FirstThreeMinutesScreen(
            onDone: () {},
            portBuilder: (_) => null,
          ),
        ),
      );
      await waitForLocalizedFixture(
        tester,
        languageTag: 'en',
        anchor: find.byKey(const Key('fm-choice-title')),
        reason: 'first minutes',
      );
      await tester.tap(find.byKey(const Key('fm-choice-voice')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('fm-voice-allow')));
      await tester.pump();
      expect(rig.statusCalls, 1);
      await tester.pump(timeoutPlus);
      expect(find.byKey(const Key('fm-voice-fallback')), findsOneWidget);
      expect(
        find.text(FirstMinutesCopy.voiceDenied.$1),
        findsOneWidget,
        reason: 'ret metni (O2-065: izin eksik, nasıl verilir)',
      );
      expect(rig.requestCalls, 0);
      await tester.tap(find.byKey(const Key('first-minutes-back')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('fm-choice-voice')));
      await tester.pump();
      final allow = tester.widget<PrimaryButton>(
        find.byKey(const Key('fm-voice-allow')),
      );
      expect(allow.onPressed, isNotNull, reason: 'düğme kilitli kalmadı');
    },
  );
}
