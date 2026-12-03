// OST-099 (DEN-AE-09/20/22): kütüphane kartındaki "sıradaki ders" satırı
// (`_MeasuredNextLine`) gerçek ders başlığıyla çizilirken de kırpılmaz.
// Ana matris (a11y_overflow_scale_test) bu satırı yalnız düz "açık" metniyle
// görür: başlık asenkron (katalog + ilerleme deposu) yüklenir ve depo,
// `getApplicationSupportDirectory` kanalı yanıtsız olduğundan sessizce düşer.
// Burada kanal yanıtlanır, yükleme gerçek/sahte zaman döngüsüyle beklenir ve
// başlıklı metnin gerçekten çizildiği doğrulanır (yanlış-yeşil yok).
// Bekçiler: taşma istisnası yok + `RenderParagraph.didExceedMaxLines` yok.
//
// Tek `testWidgets`: ardışık testlerde asset/dizin önbelleklerinin sahte
// bölgeleri karışıp ikinci yüklemeyi bitirmiyordu; dil × ölçek burada döngüdür,
// ihlaller 'dil/ölçek' etiketiyle toplanır.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/screens/library_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/localized_widget_ready.dart';
import 'support/overflow_rig.dart';

const MethodChannel _pathProvider = MethodChannel(
  'plugins.flutter.io/path_provider',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('kutuphane sıradaki-ders satırı başlıklı: taşma/kırpılma yok', (
    t,
  ) async {
    await t.runAsync(() async {
      await loadRealFonts();
      await prepareRootTranslations();
    });
    final repo = (await t.runAsync(() => ContentRepository.load()))!;
    final cue = (await t.runAsync(() => CueTextResolver.load()))!;
    SharedPreferences.setMockInitialValues(<String, Object>{});
    // İlerleme/kontrol depoları `getApplicationSupportDirectory` ister; kanal
    // yanıtsızsa yükleme sessizce düşer ve satır hep düz "açık" metni kalır.
    final dir = Directory.systemTemp.createTempSync('ost099_next_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_pathProvider, (call) async => dir.path);
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_pathProvider, null);
      dir.deleteSync(recursive: true);
      resetViewport();
    });
    pinViewport360x640();

    final failures = <String>[];
    for (final lang in overflowLanguages) {
      for (final scale in overflowScales) {
        final id = '[$lang]/${scale}x';
        await pumpOverflowScreen(
          t,
          screen: LibraryScreen(repo: repo, cueText: cue),
          repo: repo,
          cue: cue,
          language: lang,
          scale: scale,
        );
        final line = find.byKey(const Key('guitar-card-measured'));
        if (line.evaluate().length != 1) {
          failures.add('$id: satır çizilmedi');
          continue;
        }

        // Widget'ın kendi yüklemesi: gerçek IO penceresi + sahte-zaman pump'ı.
        final initial = t.widget<Text>(line).data ?? '';
        var shown = initial;
        for (var i = 0; i < 120 && shown == initial; i++) {
          await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)),
          );
          await t.pump();
          shown = t.widget<Text>(line).data ?? '';
        }

        // Beklenen başlık: boş ilerleme/kontrol ile ilk açık ders (üretimle
        // aynı seçim).
        final catalog = (await t.runAsync(() => V1CourseCatalog.load()))!;
        final next = V1CourseState(
          catalog,
          <String, V1PracticeRecord>{},
          <String, V1LessonCheck>{},
        ).next?.lesson;
        final title = next?.title.of(t.element(line));
        if (title == null || !shown.contains(title)) {
          failures.add(
            '$id: başlıklı satır çizilmedi: "$shown" (beklenen: $title)',
          );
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
