// OST-099 (DEN-AE-09, 20, 22): kurulum kontrolü (kamera) ekranının ölçek matrisi.
// Kamera sahte yerel uç (OwnedCameraNativeFixture) ile; ekran ve kamera yaşam
// döngüsü kodu gerçektir. Temizlik, `a11y_guideline_setup_check_test` ile aynı
// sırayı izler. Donanım ve bekçiler `a11y_overflow_scale_test.dart` ile aynı.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/camera_pose_source.dart';
import 'package:ostinato/app/camera_session.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/design/ostinato_theme.dart';
import 'package:ostinato/app/screens/setup_check_screen.dart';
import 'package:permission_handler/permission_handler.dart';

import 'fixtures/owned_camera_native_fixture.dart';
import 'support/localized_widget_ready.dart';
import 'support/overflow_rig.dart';

/// Bilinen taşmalar: 'ekran [dil]/ölçek' -> açıklama. Boş.
const Map<String, String> _findings = <String, String>{};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ContentRepository repo;
  late CueTextResolver cue;
  late Discipline guitar;
  late OwnedCameraNativeFixture native;
  late List<CameraPoseSource> sources;

  setUpAll(() async {
    await loadRealFonts();
    await prepareRootTranslations();
    repo = await ContentRepository.load();
    cue = await CueTextResolver.load();
    guitar = repo.disciplines.firstWhere((d) => d.id == 'guitar');
  });

  setUp(() {
    resetCameraSessionForTesting();
    native = OwnedCameraNativeFixture();
    sources = <CameraPoseSource>[];
    pinViewport360x640();
    addTearDown(resetViewport);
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

  for (final lang in overflowLanguages) {
    for (final scale in overflowScales) {
      final id = 'kurulum-kontrolu [$lang]/${scale}x';
      testWidgets('$id${_findings.containsKey(id) ? ' [BULGU]' : ''}', (
        t,
      ) async {
        try {
          final live = CameraPoseSource(
            controller: native.controller,
            resolveModelPath: () async => '/synthetic/setup.task',
            requestPermission: () async => PermissionStatus.granted,
          );
          sources.add(live);
          await pumpOverflowScreen(
            t,
            screen: SetupCheckScreenRoute(
              discipline: guitar,
              lesson: guitar.starterLesson ?? guitar.lessons.first,
              hue: InstrumentHues.guitar,
              controller: native.controller,
              resolveModelPath: () async => '/synthetic/setup.task',
              requestPermission: () async => PermissionStatus.granted,
              liveSource: live,
            ),
            repo: repo,
            cue: cue,
            language: lang,
            scale: scale,
          );
          await drain(t);
          final error = t.takeException();
          final clipped = clippedParagraphs(t);
          expect(error, isNull, reason: '$id: taşma/istisna: $error');
          expect(clipped, isEmpty, reason: '$id: kırpılan metin: $clipped');
        } finally {
          await cleanup(t);
        }
      }, skip: _findings.containsKey(id));
    }
  }
}
