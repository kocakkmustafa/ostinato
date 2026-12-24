// OST-205 (DEN-AE-09/20/22): "önerilen yeni sürüm" iletisi
// (`RecommendedUpdateBanner`) büyük yazıda (2,0 ve 3,0) her dilde taşmaz ve
// kırpılmaz; ileti gerçekten çizilir (yanlış-yeşil yok).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motion_account/motion_account.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/recommended_update.dart';

import 'support/localized_widget_ready.dart';
import 'support/overflow_rig.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('onerilen surum iletisi: buyuk yazida tasma/kirpilma yok', (
    t,
  ) async {
    await t.runAsync(() async {
      await loadRealFonts();
      await prepareRootTranslations();
    });
    final repo = (await t.runAsync(() => ContentRepository.load()))!;
    final cue = (await t.runAsync(() => CueTextResolver.load()))!;
    addTearDown(() {
      resetViewport();
      RecommendedUpdateNotice.resetForTest();
    });
    pinViewport360x640();

    final failures = <String>[];
    for (final lang in overflowLanguages) {
      for (final (scale, width) in overflowCases) {
        final id = '[$lang]/${scale}x$width';
        RecommendedUpdateNotice.resetForTest();
        RecommendedUpdateNotice.consider(
          const MotionMembershipStatus(
            active: true,
            anyActive: true,
            recommendedMinVersion: MotionRecommendedMinVersion(
              ios: '9.0.0',
              android: '9.0.0',
            ),
          ),
          platform: TargetPlatform.iOS,
        );
        await pumpOverflowScreen(
          t,
          // Both places that show it scroll (the stage and the library): in
          // the largest text it is higher than this phone.
          screen: const Scaffold(
            body: SafeArea(
              child: SingleChildScrollView(child: RecommendedUpdateBanner()),
            ),
          ),
          repo: repo,
          cue: cue,
          language: lang,
          scale: scale,
          width: width,
        );
        if (find.byType(RecommendedUpdateBanner).evaluate().length != 1 ||
            find.byIcon(Icons.close).evaluate().length != 1) {
          failures.add('$id: ileti çizilmedi');
        }
        final error = t.takeException();
        if (error != null) failures.add('$id: taşma/istisna: $error');
        final clipped = clippedParagraphs(t);
        if (clipped.isNotEmpty) failures.add('$id: kırpılan metin: $clipped');
        await t.pumpWidget(const SizedBox());
        await t.pump();
      }
    }
    expect(failures, isEmpty, reason: failures.join('\n'));
  });
}
