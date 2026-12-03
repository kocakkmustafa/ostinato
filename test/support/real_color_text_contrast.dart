// OST-192: gradyan/cam zeminde küçük metin kontrastını GERÇEK renkle ölçer.
//
// Kök neden (Flutter `MinimumTextContrastGuideline`): düğümün `inflate(4)`
// dikdörtgenindeki piksel histogramını iki gruba (açık/koyu) bölüp her
// grubun en sık rengini alır. Gradyan/yarı saydam cam zeminde zemin yüzlerce
// yakın tona bölünür, küçük metnin piksel sayısı az kalır; iki "mod" da zemin
// tonu olur ve oran ≈1,12 çıkar: örnekleyici metin rengini hiç görmez.
//
// Bu yardımcı:
//  - ön plan = çizilen metnin GERÇEK rengi (DefaultTextStyle birleşimi; alfa
//    zemin üstüne bileşik),
//  - zemin = metin kutusunun 4 px'lik HALKASI (kutu dışı, glif içermez;
//    gradyan/cam bileşik gerçek piksel),
//  - oran = halkadaki EN KÖTÜ örnek (ortalama/mod yok; kasıtlı muhafazakâr),
//  - eşik = Flutter'la AYNI (4,5; büyük/kalın metinde 3,0; tolerans −0,01).
//
// KAPI GEVŞEMEZ:
//  - çözümlenemeyen metin (karışık renkli `Text.rich`, renksiz stil, Opacity/
//    ShaderMask/ColorFiltered altında, halka ekran dışı) → null; yardımcı
//    "geçti" diyemez, karar Flutter'ın örnekleyicisinde kalır (fail-closed),
//  - gerçek oran eşik altıysa Flutter geçirse bile KIRMIZI (daha sıkı),
//  - Flutter'ın kararı yalnız şu durumda geçersiz kılınır: Flutter KIRMIZI ve
//    o kırmızıların tümü, gerçek renkle ölçülüp eşik üstü bulunmuş metinlere
//    ait. Bir de gerçek-renk doğrulamasız düğüm kırmızıysa Flutter'ın kararı
//    AYNEN geçer. Sabit etiket / muaf liste YOK.
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

final class RealColorTextContrastGuideline extends AccessibilityGuideline {
  const RealColorTextContrastGuideline();

  static const double _tolerance = -0.01;
  static const double _ring = 4.0;
  static const double _guard = 1.0;

  @override
  String get description =>
      'Text contrast from real text colour vs. the 4 px ring around the text';

  /// [finder]'ın eşleştirdiği metinlerin halka örneğindeki EN KÖTÜ oranı.
  /// Herhangi biri çözümlenemezse null (fail-closed).
  static Future<double?> worstRatio(WidgetTester tester, Finder finder) async {
    final List<Element> elements = finder.evaluate().toList();
    if (elements.isEmpty) return null;
    final _Shot shot = await _capture(tester);
    double? worst;
    for (final Element e in elements) {
      final _Measured? m = _measure(e, shot);
      if (m == null) return null;
      worst = worst == null ? m.ratio : math.min(worst, m.ratio);
    }
    return worst;
  }

  @override
  Future<Evaluation> evaluate(WidgetTester tester) async {
    final _Shot shot = await _capture(tester);
    var own = const Evaluation.pass();
    // Metin → (hepsi gerçek renkle doğrulandı mı).
    final Map<String, bool> verified = <String, bool>{};
    final List<Element> elements = <Element>[
      ...find.byType(Text).hitTestable().evaluate(),
      ...find.byType(EditableText).hitTestable().evaluate(),
    ];
    for (final Element e in elements) {
      final String text = _textOf(e);
      if (text.trim().isEmpty) continue;
      final _Measured? m = _measure(e, shot);
      if (m == null) {
        verified[text] = false;
        continue;
      }
      if (m.ratio - m.target < _tolerance) {
        own += Evaluation.fail(
          'Gerçek renk oranı ${m.ratio.toStringAsFixed(2)} < ${m.target} '
          '("$text", punto ${m.fontSize}); en kötü halka örneği.',
        );
      } else {
        verified[text] = verified[text] ?? true;
      }
    }
    if (!own.passed) return own;

    final Evaluation flutter = await const MinimumTextContrastGuideline()
        .evaluate(tester);
    if (flutter.passed) return flutter;

    final Set<String> proven = <String>{
      for (final MapEntry<String, bool> e in verified.entries)
        if (e.value) e.key,
    };
    final Evaluation rest = await _FlutterMinusProven(proven).evaluate(tester);
    return rest; // Flutter'ın başka düğümde kırmızısı varsa AYNEN geçer.
  }
}

/// Flutter'ın örnekleyicisi; yalnız gerçek renkle ÖLÇÜLÜP eşik üstü bulunmuş
/// metinlerin düğümlerini dışarıda bırakır (hepsi `verified`, elle liste yok).
final class _FlutterMinusProven extends MinimumTextContrastGuideline {
  const _FlutterMinusProven(this.proven);

  final Set<String> proven;

  @override
  bool shouldSkipNode(SemanticsData data) =>
      super.shouldSkipNode(data) ||
      proven.contains(data.label) ||
      proven.contains(data.value);
}

final class _Shot {
  _Shot(this.bytes, this.width, this.height);
  final ByteData bytes;
  final int width;
  final int height;
}

final class _Measured {
  _Measured(this.ratio, this.target, this.fontSize);
  final double ratio;
  final double target;
  final double? fontSize;
}

Future<_Shot> _capture(WidgetTester tester) async {
  final RenderView renderView = tester.binding.renderViews.first;
  final OffsetLayer layer = renderView.debugLayer! as OffsetLayer;
  late int width;
  late int height;
  final ByteData? data = await tester.binding.runAsync<ByteData?>(() async {
    // Flutter'ın örnekleyicisiyle AYNI piksel oranı.
    final double ratio = 1 / renderView.flutterView.devicePixelRatio;
    final ui.Image image = await layer.toImage(
      renderView.paintBounds,
      pixelRatio: ratio,
    );
    width = image.width;
    height = image.height;
    final ByteData? bytes = await image.toByteData();
    image.dispose();
    return bytes;
  });
  return _Shot(data!, width, height);
}

String _textOf(Element e) {
  final Widget w = e.widget;
  if (w is Text) return w.data ?? w.textSpan?.toPlainText() ?? '';
  if (w is EditableText) return w.controller.text;
  return '';
}

/// Çözümlenmiş ön plan stili; çözümlenemezse null.
TextStyle? _effectiveStyle(Element e) {
  final Widget w = e.widget;
  if (w is Text) {
    final TextStyle? own = w.style;
    final TextStyle base = (own == null || own.inherit)
        ? DefaultTextStyle.of(e).style.merge(own)
        : own;
    final InlineSpan? span = w.textSpan;
    if (span != null && !_uniformColor(span, base.color)) return null;
    return base;
  }
  if (w is EditableText) return w.style;
  return null;
}

bool _uniformColor(InlineSpan span, Color? color) {
  var ok = true;
  span.visitChildren((InlineSpan s) {
    if (s is WidgetSpan) {
      ok = false;
    } else if (s is TextSpan) {
      final Color? c = s.style?.color;
      if (c != null && c != color) ok = false;
    }
    return ok;
  });
  return ok;
}

/// Rengi değiştirebilen üst öğeler altında ön plan gerçek renk değildir.
bool _paintedAltered(Element e) {
  var altered = false;
  e.visitAncestorElements((Element a) {
    final Widget w = a.widget;
    if ((w is Opacity && w.opacity < 1) ||
        w is ShaderMask ||
        w is ColorFiltered) {
      altered = true;
      return false;
    }
    return true;
  });
  return altered;
}

_Measured? _measure(Element e, _Shot shot) {
  final TextStyle? style = _effectiveStyle(e);
  final Color? fg = style?.color;
  if (style == null || fg == null || _paintedAltered(e)) return null;
  final RenderObject? ro = e.renderObject;
  if (ro is! RenderBox || !ro.hasSize) return null;

  final Matrix4 t = ro.getTransformTo(null);
  final Rect outer = MatrixUtils.transformRect(
    t,
    ro.paintBounds.inflate(RealColorTextContrastGuideline._ring),
  );
  // En iç 1 px atlanır: glif kenar yumuşatması (kesirli konum) kutu kenarının
  // hemen dışındaki piksele taşar; o piksel zemin değil, metinle karışıktır.
  final Rect inner = MatrixUtils.transformRect(
    t,
    ro.paintBounds.inflate(RealColorTextContrastGuideline._guard),
  );

  var worst = double.infinity;
  var samples = 0;
  final int x0 = math.max(0, outer.left.floor());
  final int x1 = math.min(shot.width, outer.right.ceil());
  final int y0 = math.max(0, outer.top.floor());
  final int y1 = math.min(shot.height, outer.bottom.ceil());
  for (var y = y0; y < y1; y++) {
    for (var x = x0; x < x1; x++) {
      if (inner.contains(Offset(x + .5, y + .5))) continue;
      final int i = (y * shot.width + x) * 4;
      final Color bg = Color.fromARGB(
        shot.bytes.getUint8(i + 3),
        shot.bytes.getUint8(i),
        shot.bytes.getUint8(i + 1),
        shot.bytes.getUint8(i + 2),
      );
      final Color composed = Color.alphaBlend(fg, bg);
      worst = math.min(worst, _ratio(composed, bg));
      samples++;
    }
  }
  // Halka ekran dışında/boş: ölçülemedi (fail-closed).
  if (samples == 0) return null;

  final double? size = style.fontSize;
  final bool bold = style.fontWeight == FontWeight.bold;
  final double effective = size ?? 12.0;
  final double target =
      (bold &&
              effective >= MinimumTextContrastGuideline.kBoldTextMinimumSize) ||
          effective >= MinimumTextContrastGuideline.kLargeTextMinimumSize
      ? MinimumTextContrastGuideline.kMinimumRatioLargeText
      : MinimumTextContrastGuideline.kMinimumRatioNormalText;
  return _Measured(worst, target, size);
}

double _ratio(Color a, Color b) {
  final double l1 = a.computeLuminance();
  final double l2 = b.computeLuminance();
  final double hi = math.max(l1, l2);
  final double lo = math.min(l1, l2);
  return (hi + .05) / (lo + .05);
}
