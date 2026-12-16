// OST-101 (yol: "animasyonlu yüzeyler disableAnimations dinler; kabul: widget
// testi"): ana animasyonlu yüzeyler. MediaQuery.disableAnimations açıkken
// süre sıfır / tek kare; kapalıyken hareket korunur. Mevcut
// a11y_reduced_motion_test ve ost_193_kalan_yuzeyler_test dosyalarını
// tamamlar (yalnız ekleme).
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_theme.dart';
import 'package:ostinato/app/design/busy.dart';
import 'package:ostinato/app/design/glass_layer.dart';

void _features(WidgetTester t, {required bool disableAnimations}) {
  t.platformDispatcher.accessibilityFeaturesTestValue =
      FakeAccessibilityFeatures(disableAnimations: disableAnimations);
  addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
}

Widget _host(Widget home) => MaterialApp(
  theme: OstinatoThemes.forBrightness(Brightness.light),
  home: home,
);

final _animated = RegExp(
  r'Animated[A-Z]\w*\(|TweenAnimationBuilder|AnimationController|'
  r'\banimateTo\(|\banimateToPage\(|\bHero\(',
);

void main() {
  group('motionDuration yardımcısı', () {
    testWidgets('açıkken sıfır, kapalıyken verilen süre', (t) async {
      Duration? seen;
      Widget probe() => _host(
        Builder(
          builder: (c) {
            seen = motionDuration(c, const Duration(milliseconds: 250));
            return const SizedBox();
          },
        ),
      );
      _features(t, disableAnimations: true);
      await t.pumpWidget(probe());
      expect(seen, Duration.zero);
      _features(t, disableAnimations: false);
      await t.pumpWidget(probe());
      expect(seen, const Duration(milliseconds: 250));
    });
  });

  group('cam katman (GlassLayer)', () {
    Future<GlassLayerBudget> mount(WidgetTester t) async {
      final b = GlassLayerBudget();
      addTearDown(b.dispose);
      await t.pumpWidget(
        _host(
          Scaffold(
            body: Stack(
              children: [
                const SizedBox.expand(),
                GlassLayer(budget: b, child: const Text('cam')),
              ],
            ),
          ),
        ),
      );
      return b;
    }

    double opacity(WidgetTester t) => t
        .widget<Opacity>(
          find
              .descendant(
                of: find.byType(GlassLayer),
                matching: find.byType(Opacity),
              )
              .first,
        )
        .opacity;

    testWidgets('disableAnimations açık: ilk karede tam görünür, kare yok', (
      t,
    ) async {
      _features(t, disableAnimations: true);
      await mount(t);
      await t.pump();
      expect(opacity(t), 1);
      await t.pump(const Duration(milliseconds: 16));
      expect(t.binding.hasScheduledFrame, isFalse, reason: 'durağan');
    });

    testWidgets('kontrol: kapalıyken geçiş korunur', (t) async {
      _features(t, disableAnimations: false);
      await mount(t);
      await t.pump();
      expect(opacity(t), lessThan(1), reason: 'şeffaf başlar');
      await t.pump(const Duration(milliseconds: 60));
      expect(opacity(t), inExclusiveRange(0, 1), reason: 'ara kare');
      await t.pumpAndSettle();
      expect(opacity(t), 1);
    });
  });

  group('rota geçişi (uygulama teması)', () {
    Future<void> open(WidgetTester t) async {
      await t.pumpWidget(
        _host(
          Builder(
            builder: (c) => TextButton(
              onPressed: () => Navigator.of(c).push(
                MaterialPageRoute<void>(
                  builder: (_) => const Scaffold(body: Text('ikinci')),
                ),
              ),
              child: const Text('aç'),
            ),
          ),
        ),
      );
      await t.tap(find.text('aç'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 16));
    }

    testWidgets('disableAnimations açık: ilk karede son konum', (t) async {
      _features(t, disableAnimations: true);
      await open(t);
      final early = t.getTopLeft(find.text('ikinci'));
      await t.pumpAndSettle();
      expect(t.getTopLeft(find.text('ikinci')), early);
    });

    testWidgets('kontrol: kapalıyken sayfa kayar', (t) async {
      _features(t, disableAnimations: false);
      await open(t);
      final early = t.getTopLeft(find.text('ikinci'));
      await t.pumpAndSettle();
      expect(t.getTopLeft(find.text('ikinci')), isNot(early));
    });
  });

  test('kaynak: animasyon kuran her dosya hareket tercihini okur', () {
    final offenders = <String>[];
    for (final f
        in Directory('lib')
            .listSync(recursive: true)
            .whereType<File>()
            .where(
              (f) =>
                  f.path.endsWith('.dart') && !f.path.contains('message_ids'),
            )) {
      final code = f
          .readAsLinesSync()
          .where((l) => !l.trimLeft().startsWith('//'))
          .join('\n');
      if (!_animated.hasMatch(code)) continue;
      if (!code.contains('disableAnimationsOf') &&
          !code.contains('motionDuration(')) {
        offenders.add(f.path);
      }
    }
    expect(offenders, isEmpty, reason: 'disableAnimations dinlemeyen yüzey');
  });
}
