import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_theme.dart';
import 'package:ostinato/app/design/widgets.dart' show NavCardInkWell;

import 'support/focus_indicator_contrast.dart';

/// OST-098 D0 (DEN-AE-14): klavye odağı görünür olmalı (≥ 3:1). Ortak gezinme
/// kartı `NavCardInkWell` yalnız temanın sönük örtüsünü (`focus` α .18) çiziyor;
/// ölçüm bunu yakalar. Her ortak odaklanabilir bileşen açık VE koyu temada
/// ölçülür.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    binding.platformDispatcher.views.first.physicalSize = const Size(390, 844);
    binding.platformDispatcher.views.first.devicePixelRatio = 1.0;
    addTearDown(binding.platformDispatcher.views.first.resetPhysicalSize);
    addTearDown(binding.platformDispatcher.views.first.resetDevicePixelRatio);
  });

  Future<void> pump(WidgetTester t, Brightness b, Widget child) async {
    final p = b == Brightness.dark
        ? OstinatoPalette.dark
        : OstinatoPalette.light;
    await t.pumpWidget(
      MaterialApp(
        theme: OstinatoThemes.forBrightness(b),
        home: Scaffold(
          backgroundColor: p.surface,
          body: Padding(padding: const EdgeInsets.all(32), child: child),
        ),
      ),
    );
    await t.pump();
  }

  for (final b in Brightness.values) {
    testWidgets('NavCardInkWell odak göstergesi ≥ 3:1 [${b.name}]', (t) async {
      final p = b == Brightness.dark
          ? OstinatoPalette.dark
          : OstinatoPalette.light;
      await pump(
        t,
        b,
        Align(
          alignment: Alignment.topCenter,
          child: Material(
            color: p.surface,
            borderRadius: BorderRadius.circular(16),
            child: NavCardInkWell(
              key: const Key('kart'),
              borderRadius: BorderRadius.circular(16),
              onTap: () {},
              child: const SizedBox(
                height: 72,
                width: double.infinity,
                child: Center(child: Text('Kart')),
              ),
            ),
          ),
        ),
      );
      final ratio = await focusIndicatorContrast(
        t,
        find.byKey(const Key('kart')),
      );
      // ignore: avoid_print
      print(
        'OST-098 odak göstergesi NavCardInkWell [${b.name}]: ${ratio.toStringAsFixed(2)}',
      );
      expect(ratio, greaterThanOrEqualTo(3.0), reason: 'odak göstergesi ≥ 3:1');
    });
  }
}
