// OST-193 (DEN-AE-15 kalanı): OST-101'in dışında bıraktığı pratik ve sahne
// yüzeylerinde hareket / renk tersleme. Yalnız sunum: dinleme-yargı ve
// zamanlama mantığı bu testlerde SABİTLENİR, değiştirilmez.
//
// KIRMIZI (bu commit): `InvertGuard` ve `invertColorMatrix` yok (derleme
// hatası), metronom noktası `disableAnimations`ı dinlemiyor, kamera önizlemesi
// `InvertGuard` kullanmıyor, 5 yerde çıplak belirsiz gösterge var
// (`a11y_reduced_motion_test.dart` taramaları).
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_theme.dart';
import 'package:ostinato/app/design/invert_guard.dart';
import 'package:ostinato/app/practice/loop/metronome.dart';
import 'package:ostinato/app/practice/loop/metronome_beat_view.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';
import 'package:ostinato/app/practice/loop/practice_tab_strip.dart';
import 'package:ostinato/app/practice/loop/practice_visual_theme.dart';

void _features(
  WidgetTester t, {
  bool disableAnimations = false,
  bool invertColors = false,
}) {
  t.platformDispatcher.accessibilityFeaturesTestValue =
      FakeAccessibilityFeatures(
        disableAnimations: disableAnimations,
        invertColors: invertColors,
      );
  addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
}

String _code(String path) => File(
  path,
).readAsLinesSync().where((l) => !l.trimLeft().startsWith('//')).join('\n');

const _timeline = MetronomeTimeline(
  anchorUs: 0,
  sampleRate: 48000,
  framesPerBeat: 48000,
  source: MetronomeAnchorSource.silent,
);

MetronomeBeatState _at(int us) =>
    MetronomeBeatState.at(_timeline, us, beatsPerBar: 4, countInBeats: 4);

Widget _host(Widget child) => MaterialApp(
  theme: OstinatoThemes.light,
  home: Scaffold(body: Center(child: child)),
);

/// O karede ÇİZİLEN dolgu rengi (AnimatedContainer.decoration hedef değerdir;
/// geçiş sürerken çizilen değer içteki DecoratedBox'ta görünür).
Color? _dotColor(WidgetTester t, int b) {
  final box = find
      .descendant(
        of: find.byKey(Key('metronome-dot-$b')),
        matching: find.byType(DecoratedBox),
      )
      .first;
  return (t.widget<DecoratedBox>(box).decoration as BoxDecoration).color;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('InvertGuard', () {
    testWidgets('kapalıyken çocuk olduğu gibi (filtre YOK)', (t) async {
      _features(t);
      // `const` olmayan kurulum: kurucu satırı çalışma zamanında isabet alsın
      // (kapsama; const örnek derleme zamanında kurulur).
      final child = SizedBox(key: Key(['k'].first));
      await t.pumpWidget(_host(InvertGuard(child: child)));
      expect(find.byType(ColorFiltered), findsNothing);
      expect(find.byKey(const Key('k')), findsOneWidget);
    });

    testWidgets('invertColors açıkken çocuk ters matrisli filtrede', (t) async {
      _features(t, invertColors: true);
      await t.pumpWidget(
        _host(const InvertGuard(child: SizedBox(key: Key('k')))),
      );
      expect(find.byType(ColorFiltered), findsOneWidget);
      expect(find.byKey(const Key('k')), findsOneWidget);
    });

    test(
      'ters matris iki kez uygulanınca özdeşlik (çift tersleme geri alınır)',
      () {
        // 4x5 renk matrisi: [r,g,b,a,1] ile çarpılır, 0-255 ölçeğinde.
        List<double> apply(List<double> m, List<double> c) => [
          for (var row = 0; row < 4; row++)
            m[row * 5] * c[0] +
                m[row * 5 + 1] * c[1] +
                m[row * 5 + 2] * c[2] +
                m[row * 5 + 3] * c[3] +
                m[row * 5 + 4],
        ];
        expect(invertColorMatrix, hasLength(20));
        for (final c in const [
          [0.0, 0.0, 0.0, 255.0],
          [255.0, 255.0, 255.0, 255.0],
          [12.0, 200.0, 77.0, 255.0],
          [90.0, 10.0, 240.0, 128.0],
        ]) {
          final twice = apply(invertColorMatrix, apply(invertColorMatrix, c));
          for (var i = 0; i < 4; i++) {
            expect(twice[i], closeTo(c[i], 1e-9), reason: 'kanal $i, renk $c');
          }
        }
        // Alfa korunur: ters çevirme saydamlığı değiştirmez.
        expect(apply(invertColorMatrix, const [10, 20, 30, 128])[3], 128);
      },
    );

    test('kamera önizlemesi InvertGuard ile sarılı (kaynak)', () {
      expect(
        _code('lib/app/practice/camera/mirror_camera.dart'),
        contains('InvertGuard('),
        reason: 'CameraPreview çift terslenir; OST-193',
      );
    });
  });

  group('metronom noktası (yalnız sunum)', () {
    testWidgets(
      'disableAnimations açıkken geçiş süresi sıfır, tek karede dolar',
      (t) async {
        _features(t, disableAnimations: true);
        await t.pumpWidget(
          _host(MetronomeBeatView(beatsPerBar: 4, state: _at(5100000))),
        );
        await t.pumpAndSettle();
        expect(_dotColor(t, 1), isNot(Colors.transparent));
        expect(_dotColor(t, 2), Colors.transparent);

        // Sonraki vuruş: tek pump (60 ms beklemeden) yeterli olmalı.
        await t.pumpWidget(
          _host(MetronomeBeatView(beatsPerBar: 4, state: _at(6100000))),
        );
        await t.pump();
        final dot = t.widget<AnimatedContainer>(
          find.byKey(const Key('metronome-dot-2')),
        );
        expect(dot.duration, Duration.zero);
        expect(_dotColor(t, 2), isNot(Colors.transparent));
        expect(_dotColor(t, 1), Colors.transparent);
      },
    );

    testWidgets('kontrol: kapalıyken 60 ms geçiş korunur', (t) async {
      _features(t);
      await t.pumpWidget(
        _host(MetronomeBeatView(beatsPerBar: 4, state: _at(5100000))),
      );
      await t.pumpAndSettle();
      await t.pumpWidget(
        _host(MetronomeBeatView(beatsPerBar: 4, state: _at(6100000))),
      );
      await t.pump();
      final dot = t.widget<AnimatedContainer>(
        find.byKey(const Key('metronome-dot-2')),
      );
      expect(dot.duration, const Duration(milliseconds: 60));
      expect(
        _dotColor(t, 1),
        isNot(Colors.transparent),
        reason: 'henüz sönmedi',
      );
    });

    testWidgets(
      'ses/vuruş mantığı aynı: bayrak açık da kapalı da aynı vuruş etiketi',
      (t) async {
        final labels = <bool, List<String?>>{};
        for (final reduce in [false, true]) {
          _features(t, disableAnimations: reduce);
          final handle = t.ensureSemantics();
          final seen = <String?>[];
          for (final us in const [
            1200000,
            5100000,
            6100000,
            7100000,
            8100000,
          ]) {
            await t.pumpWidget(
              _host(MetronomeBeatView(beatsPerBar: 4, state: _at(us))),
            );
            await t.pumpAndSettle();
            final state = _at(us);
            seen.add(
              '${state.beat}/${state.beatInBar}/${state.countInRemaining}|'
              '${t.getSemantics(find.byType(MetronomeBeatView)).label}',
            );
          }
          labels[reduce] = seen;
          handle.dispose();
        }
        expect(
          labels[true],
          labels[false],
          reason: 'zamanlama mantığı değişmez',
        );
      },
    );
  });

  group('sekme şeridi etiketi (boldText)', () {
    final score = PracticeScore.parse('E2 F2 G2 F2 E2');
    TabStripPainter painter({required bool bold}) => TabStripPainter(
      score: score,
      displayBeat: 0,
      marks: const {},
      heldEvent: null,
      loop: null,
      pixelsPerBeat: 100,
      nowFraction: .25,
      guitar: true,
      bold: bold,
      theme: const PracticeVisualTheme(),
      ink: Colors.black,
      paper: Colors.white,
      muted: Colors.grey,
      now: Colors.blue,
    );

    test('varsayılan kalın değil; bayrak değişince yeniden çizilir', () {
      expect(painter(bold: false).bold, isFalse);
      expect(painter(bold: true).bold, isTrue);
      expect(
        painter(bold: true).shouldRepaint(painter(bold: false)),
        isTrue,
        reason: 'boldText açılınca şerit yeniden çizilmeli',
      );
      expect(painter(bold: true).shouldRepaint(painter(bold: true)), isFalse);
    });

    test('etiket ağırlığı boldTextOf ile bağlı (kaynak)', () {
      final src = _code('lib/app/practice/loop/practice_tab_strip.dart');
      expect(src, contains('MediaQuery.boldTextOf(context)'));
      expect(src, contains('bold ? FontWeight.w700 : FontWeight.w500'));
    });
  });
}
