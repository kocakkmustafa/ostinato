// YENI-21: "Mikrofon sagligi" ekrani, erisilebilirlik kilavuzlari. Uretim
// temasi (`OstinatoThemes`), acik VE koyu. Sahte probe ve izin (ag yok, kayit
// yok); ekran gercek. Izin kapali durumu da dener (ayar dugmesi gorunur).
// Iddia: "kilavuzlar bu durumlarda yesil", baska bir sey degil.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_theme.dart';
import 'package:ostinato/app/practice/setup/audio_environment.dart';
import 'package:ostinato/app/practice/setup/mic_health_screen.dart';
import 'package:permission_handler/permission_handler.dart';

import 'support/labeled_control_guideline.dart';
import 'support/localized_widget_ready.dart';

/// Bilinen urun bulgulari: 'ekran/kilavuz' -> aciklama (skip nedeni).
const Map<String, String> _findings = <String, String>{};

final Map<String, AccessibilityGuideline Function()> _guidelines =
    <String, AccessibilityGuideline Function()>{
      'android-hedef': () => androidTapTargetGuideline,
      'ios-hedef': () => iOSTapTargetGuideline,
      'etiketli-hedef': () => labeledTapTargetGuideline,
      'metin-kontrast': () => textContrastGuideline,
      'etiketli-kontrol': () => labeledControlGuideline,
    };

final class _Probe extends AudioEnvironmentProbe {
  const _Probe(this.env);
  final AudioEnvironment env;
  @override
  Future<AudioEnvironment> read() async => env;
}

const _calm = AudioEnvironment(
  platform: 'ios',
  inputPorts: ['BuiltInMic'],
  micMode: MicMode.standard,
);
const _warned = AudioEnvironment(
  platform: 'ios',
  inputPorts: ['BluetoothHFP'],
  micMode: MicMode.voiceIsolation,
);

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await prepareRootTranslations();
  });

  // durum adi -> (ortam, izin)
  const states = <String, (AudioEnvironment, PermissionStatus)>{
    'izin-acik-sakin': (_calm, PermissionStatus.granted),
    'izin-kapali-uyarili': (_warned, PermissionStatus.permanentlyDenied),
  };

  for (final b in Brightness.values) {
    for (final s in states.entries) {
      for (final g in _guidelines.entries) {
        final id = 'mikrofon-sagligi/${b.name}/${s.key}/${g.key}';
        testWidgets('$id${_findings.containsKey(id) ? ' [BULGU]' : ''}', (
          t,
        ) async {
          final handle = t.ensureSemantics();
          try {
            // Uzun görünüm: ipucu kartları da kılavuza girer (ekran dışı kalmaz).
            t.view.physicalSize = const Size(375, 4000);
            t.view.devicePixelRatio = 1.0;
            addTearDown(t.view.resetPhysicalSize);
            addTearDown(t.view.resetDevicePixelRatio);
            await t.pumpWidget(
              MaterialApp(
                theme: OstinatoThemes.forBrightness(b),
                home: MicrophoneHealthScreen(
                  probe: _Probe(s.value.$1),
                  readPermission: () async => s.value.$2,
                  openSettings: () async => true,
                ),
              ),
            );
            await t.pump();
            await t.pump();
            expect(t.takeException(), isNull, reason: '$id: istisnasiz');
            expect(
              find.byKey(const Key('mic-health-title')),
              findsOneWidget,
              reason: '$id: cizildi',
            );
            // Duruma özgü anahtarlar: kılavuz, doğru yüzeyi denetliyor.
            expect(
              find.byKey(const Key('mic-health-permission')),
              findsOneWidget,
            );
            expect(
              find.byKey(const Key('mic-health-open-settings')),
              s.value.$2 == PermissionStatus.granted
                  ? findsNothing
                  : findsOneWidget,
              reason: '$id: Ayarlar düğmesi yalnız izin kapalıyken',
            );
            if (s.value.$1 == _warned) {
              expect(
                find.byKey(const Key('mic-health-warning-bluetoothMic')),
                findsOneWidget,
              );
            }
            await expectLater(t, meetsGuideline(g.value()));
          } finally {
            handle.dispose();
          }
        }, skip: _findings.containsKey(id));
      }
    }
  }
}
