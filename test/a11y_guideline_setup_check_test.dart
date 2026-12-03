// OST-100 (DEN-AE-16): kurulum kontrolü (kamera) ekranı, dört erişilebilirlik
// kılavuzu. Kamera sahte yerel uç (OwnedCameraNativeFixture) ile; ekran ve kamera
// yaşam döngüsü kodu gerçektir. Temizlik, `camera_owned_routes_test` ile aynı
// sırayı izler. İddia: "kılavuzlar bu durumda yeşil", "kamera çalışıyor" değil.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_theme.dart';
import 'package:ostinato/app/camera_pose_source.dart';
import 'package:ostinato/app/camera_session.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/design/app_scope.dart';
import 'package:ostinato/app/design/ostinato_theme.dart';
import 'package:ostinato/app/screens/setup_check_screen.dart';
import 'package:permission_handler/permission_handler.dart';

import 'fixtures/owned_camera_native_fixture.dart';
import 'support/labeled_control_guideline.dart';

/// Bilinen ürün bulguları: 'ekran/kılavuz' -> açıklama (skip nedeni).
const Map<String, String> _findings = <String, String>{};

final Map<String, AccessibilityGuideline Function()> _guidelines =
    <String, AccessibilityGuideline Function()>{
      'android-hedef': () => androidTapTargetGuideline,
      'ios-hedef': () => iOSTapTargetGuideline,
      'etiketli-hedef': () => labeledTapTargetGuideline,
      'metin-kontrast': () => textContrastGuideline,
      'etiketli-kontrol': () => labeledControlGuideline,
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ContentRepository repo;
  late CueTextResolver cue;
  late Discipline guitar;
  late OwnedCameraNativeFixture native;
  late List<CameraPoseSource> sources;

  setUpAll(() async {
    repo = await ContentRepository.load();
    cue = await CueTextResolver.load();
    guitar = repo.disciplines.firstWhere((d) => d.id == 'guitar');
  });

  setUp(() {
    resetCameraSessionForTesting();
    native = OwnedCameraNativeFixture();
    sources = <CameraPoseSource>[];
    final view = TestWidgetsFlutterBinding.ensureInitialized()
        .platformDispatcher
        .views
        .first;
    view.physicalSize = const Size(375, 812);
    view.devicePixelRatio = 1.0;
    addTearDown(view.resetPhysicalSize);
    addTearDown(view.resetDevicePixelRatio);
  });

  tearDown(() {
    native.releaseGates();
    native.dispose();
    resetCameraSessionForTesting();
  });

  Future<void> drain(WidgetTester t) async {
    for (var turn = 0; turn < 6; turn++) {
      await t.runAsync(() async {
        await Future<void>.delayed(Duration.zero);
      });
      await t.pump();
    }
  }

  Future<void> cleanup(WidgetTester t) async {
    native.releaseGates();
    await t.pumpWidget(const SizedBox());
    await drain(t);
    for (final owner in sources) {
      final closing = owner.stop();
      unawaited(closing.catchError((Object _) {}));
      await settleWidgetCameraWork(
        t,
        (owner.startSettlementForTesting ?? Future<void>.value()).catchError(
          (Object _) {},
        ),
        label: 'pending source start',
      );
      await settleWidgetCameraWork(
        t,
        closing.catchError((Object _) {}),
        label: 'first source stop',
      );
      await settleWidgetCameraWork(
        t,
        owner.stop().catchError((Object _) {}),
        label: 'late source stop',
      );
      owner.captureLease.retire();
      await settleWidgetCameraWork(
        t,
        owner.captureLease.close().catchError((Object _) {}),
        label: 'exact lease cleanup',
      );
      await settleWidgetCameraWork(
        t,
        cleanupAfterCameraFault(owner.dispose()),
        label: 'source buses',
      );
    }
    await settleWidgetCameraWork(
      t,
      awaitPendingClose().catchError((Object _) {}),
      label: 'legacy close barrier cleanup',
    );
    resetCameraSessionForTesting();
  }

  // Üretim teması (`OstinatoThemes`), açık VE koyu.
  for (final b in Brightness.values) {
    for (final g in _guidelines.entries) {
      final id = 'kurulum-kontrolu/${b.name}/${g.key}';
      testWidgets('$id${_findings.containsKey(id) ? ' [BULGU]' : ''}', (
        t,
      ) async {
        final handle = t.ensureSemantics();
        try {
          final live = CameraPoseSource(
            controller: native.controller,
            resolveModelPath: () async => '/synthetic/setup.task',
            requestPermission: () async => PermissionStatus.granted,
          );
          sources.add(live);
          await t.pumpWidget(
            ContentRepositoryScope(
              repo: repo,
              cueText: cue,
              child: MaterialApp(
                theme: OstinatoThemes.forBrightness(b),
                home: SetupCheckScreenRoute(
                  discipline: guitar,
                  lesson: guitar.starterLesson ?? guitar.lessons.first,
                  hue: InstrumentHues.guitar,
                  controller: native.controller,
                  resolveModelPath: () async => '/synthetic/setup.task',
                  requestPermission: () async => PermissionStatus.granted,
                  liveSource: live,
                ),
              ),
            ),
          );
          await drain(t);
          expect(t.takeException(), isNull, reason: '$id: kurulum istisnasız');
          expect(find.byType(Scaffold), findsWidgets, reason: '$id: çizildi');
          await expectLater(t, meetsGuideline(g.value()));
        } finally {
          handle.dispose();
          await cleanup(t);
        }
      }, skip: _findings.containsKey(id));
    }
  }
}
