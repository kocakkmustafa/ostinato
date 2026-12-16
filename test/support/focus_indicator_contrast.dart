import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// OST-098 (DEN-AE-14): odak göstergesinin görünürlüğünü ÖLÇER (WCAG 2.4.11 /
/// 1.4.11 mantığı: odak göstergesi ile komşu renkler arasında ≥ 3:1).
///
/// Yöntem: öğe odaksızken ve gerçek yoldan (Tab tuşu; vurgu kipi klavyeye
/// geçer) odaklıyken iki ekran görüntüsü alınır. Öğenin kenarının iç tarafındaki
/// 2 px'lik şerit (köşe bölgeleri hariç) incelenir:
///  - değişim oranı: odaklı piksel ↔ AYNI pikselin odaksız hâli,
///  - komşu oranı: odaklı piksel ↔ öğenin hemen dışındaki (3 px) odaksız zemin.
/// İkisinin MEDYANI alınır, sonuç ikisinin küçüğüdür. Medyan: tek piksel uç
/// değeri sonucu belirlemez (OST-192 dersi). Gösterge çizilmediyse ≈1 çıkar.
///
/// Yalnız `test/`; ekran görüntüsü cihaz piksel oranı 1 varsayar.
Future<double> focusIndicatorContrast(
  WidgetTester tester,
  Finder finder,
) async {
  final _Shot before = await _capture(tester);
  final Rect rect = tester.getRect(finder);
  await tester.sendKeyEvent(LogicalKeyboardKey.tab);
  await tester.pump();
  // Vurgu animasyonlarının bitmesi için (InkWell örtüsü ~200 ms).
  await tester.pump(const Duration(milliseconds: 400));
  final _Shot after = await _capture(tester);
  return _contrast(before, after, rect);
}

/// OST-098 D5: [focusIndicatorContrast]'ın, hedefe birden çok Tab ile gidilen
/// ya da kaydırmalı yüzeylerde kullanılan türü. Önce [focus] ile hedef
/// odaklanır; "odaklı" görüntü klavye vurgu kipinde, "odaksız" görüntü AYNI
/// odak ve kaydırma konumunda dokunma vurgu kipinde alınır (odak yerinde
/// kalır). Böylece odaklanınca olan kaydırma iki görüntüyü kaydırmaz.
///
/// [outerSkip]: öğenin KENDİ çerçevesi varsa (ör. 1 px kontur) halkanın en dış
/// [outerSkip] piksel satırı o konturun üstüne biner ve "odaksız" kıyas rengi
/// kontur olur; bu satırlar ölçüm şeridinden çıkarılır (şerit hep 2 px; komşu
/// kıyası öğenin dışındaki zeminle aynen sürer). Varsayılan 0 = D0 ile aynı.
Future<double> focusIndicatorContrastFocused(
  WidgetTester tester,
  Finder finder, {
  required Future<void> Function() focus,
  int outerSkip = 0,
}) async {
  await focus();
  addTearDown(
    () => FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.automatic,
  );
  FocusManager.instance.highlightStrategy =
      FocusHighlightStrategy.alwaysTraditional;
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  final _Shot after = await _capture(tester);
  final Rect rect = tester.getRect(finder);
  // Odak yerinde kalır (kaydırma değişmez); vurgu kipi dokunmaya çevrilince
  // halka ve temanın örtüsü çizilmez.
  FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTouch;
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  final _Shot before = await _capture(tester);
  return _contrast(before, after, rect, outerSkip: outerSkip);
}

/// Tab'a, birincil odak [finder]'ın öğesinin içine düşene dek basar (en çok
/// [max] kez). Ulaşılamazsa başarısız olur: hedef Tab ile erişilemezdir.
Future<void> tabUntilFocusIn(
  WidgetTester tester,
  Finder finder, {
  int max = 80,
}) async {
  final Element target = tester.element(finder);
  for (var i = 0; i < max; i++) {
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    final BuildContext? ctx = FocusManager.instance.primaryFocus?.context;
    if (ctx == null) continue;
    var inside = false;
    (ctx as Element).visitAncestorElements((Element e) {
      if (identical(e, target)) inside = true;
      return !inside;
    });
    if (inside) return;
  }
  fail('Tab $max basışta hedefe ulaşmadı: $finder');
}

double _contrast(_Shot before, _Shot after, Rect rect, {int outerSkip = 0}) {
  const int depth = 2; // iç şerit kalınlığı
  const int outside = 3; // dış komşu uzaklığı
  const double corner = 20; // yuvarlak köşe bölgesi hariç
  final List<double> change = <double>[];
  final List<double> neighbour = <double>[];

  void sample(int x, int y, int ox, int oy) {
    final Color f = after.at(x, y);
    change.add(_ratio(f, before.at(x, y)));
    neighbour.add(_ratio(f, before.at(ox, oy)));
  }

  final int l = rect.left.round();
  final int r = rect.right.round();
  final int t = rect.top.round();
  final int b = rect.bottom.round();
  for (var x = l + corner.round(); x < r - corner.round(); x++) {
    for (var d = outerSkip; d < outerSkip + depth; d++) {
      sample(x, t + d, x, t - outside);
      sample(x, b - 1 - d, x, b - 1 + outside);
    }
  }
  for (var y = t + corner.round(); y < b - corner.round(); y++) {
    for (var d = outerSkip; d < outerSkip + depth; d++) {
      sample(l + d, y, l - outside, y);
      sample(r - 1 - d, y, r - 1 + outside, y);
    }
  }
  return _median(change) < _median(neighbour)
      ? _median(change)
      : _median(neighbour);
}

double _median(List<double> v) {
  final List<double> s = List<double>.of(v)..sort();
  return s[(s.length - 1) ~/ 2];
}

double _ratio(Color a, Color b) {
  final double l1 = a.computeLuminance();
  final double l2 = b.computeLuminance();
  final double hi = l1 > l2 ? l1 : l2;
  final double lo = l1 > l2 ? l2 : l1;
  return (hi + .05) / (lo + .05);
}

final class _Shot {
  _Shot(this.bytes, this.width);
  final ByteData bytes;
  final int width;

  /// Görüntü dışına taşan koordinat en yakın kenar pikseline sıkıştırılır
  /// (tam genişlikteki satırların dış komşusu ekran dışında kalır).
  Color at(int x, int y) {
    final int height = bytes.lengthInBytes ~/ 4 ~/ width;
    final int cx = x < 0 ? 0 : (x >= width ? width - 1 : x);
    final int cy = y < 0 ? 0 : (y >= height ? height - 1 : y);
    final int i = (cy * width + cx) * 4;
    return Color.fromARGB(
      bytes.getUint8(i + 3),
      bytes.getUint8(i),
      bytes.getUint8(i + 1),
      bytes.getUint8(i + 2),
    );
  }
}

Future<_Shot> _capture(WidgetTester tester) async {
  final RenderView renderView = tester.binding.renderViews.first;
  final OffsetLayer layer = renderView.debugLayer! as OffsetLayer;
  late int width;
  final ByteData? data = await tester.binding.runAsync<ByteData?>(() async {
    final double ratio = 1 / renderView.flutterView.devicePixelRatio;
    final ui.Image image = await layer.toImage(
      renderView.paintBounds,
      pixelRatio: ratio,
    );
    width = image.width;
    final ByteData? bytes = await image.toByteData();
    image.dispose();
    return bytes;
  });
  return _Shot(data!, width);
}
