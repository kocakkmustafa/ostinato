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
//  - oran = halka 4 kenar şeridine bölünür (derinlik 3 px), kenar başına
//    MEDYAN, 4 kenarın EN KÖTÜSÜ (ortalama/mod yok). İlk sürüm halkadaki tek
//    en kötü pikseli alıyordu; komşu 1 px kenarlık/ikon yanlış alarm verdi
//    (Yönetim kararı 2026-12-03: kenar-medyanı; kenarın TAMAMI düşük
//    karşıtlıksa yine kırmızı),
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
import 'package:flutter_test/flutter_test.dart';

final class RealColorTextContrastGuideline extends AccessibilityGuideline {
  const RealColorTextContrastGuideline();

  static const double _tolerance = -0.01;
  static const double _ring = 4.0;
  static const double _guard = 1.0;

  @override
  String get description =>
      'Text contrast from real text colour vs. the 4 px ring around the text';

  /// [finder]'ın eşleştirdiği metinlerin KARAR oranı: halkanın 4 kenar
  /// şeridinin medyanlarının EN KÖTÜSÜ. Herhangi biri çözümlenemezse null
  /// (fail-closed).
  static Future<double?> worstRatio(WidgetTester tester, Finder finder) =>
      _worst(tester, finder, (_Measured m) => m.ratio);

  /// ESKİ ölçüm (halkadaki tek en kötü piksel). Karar için KULLANILMAZ;
  /// yöntem değişikliğini yan yana raporlamak içindir.
  static Future<double?> worstPixelRatio(WidgetTester tester, Finder finder) =>
      _worst(tester, finder, (_Measured m) => m.pixelWorst);

  static Future<double?> _worst(
    WidgetTester tester,
    Finder finder,
    double Function(_Measured) pick,
  ) async {
    final List<Element> elements = finder.evaluate().toList();
    if (elements.isEmpty) return null;
    final _Shot shot = await _capture(tester);
    double? worst;
    for (final Element e in elements) {
      final _Measured? m = _measure(e, shot);
      if (m == null) return null;
      worst = worst == null ? pick(m) : math.min(worst, pick(m));
    }
    return worst;
  }

  @override
  Future<Evaluation> evaluate(WidgetTester tester) async {
    final _Shot shot = await _capture(tester);
    var own = const Evaluation.pass();
    // Metin → (hepsi gerçek renkle doğrulandı mı).
    final Map<String, bool> verified = <String, bool>{};
    // H-34: kanıtlı metnin ölçülen kutu boyutları; atlama yalnız o boyuttaki
    // anlamsal düğümle sınırlı (aynı etiketli başka boyutlu düğüm yutulmaz).
    final Map<String, List<Size>> provenSizes = <String, List<Size>>{};
    final List<Element> elements = <Element>[
      ...find.byType(Text).hitTestable().evaluate(),
      ...find.byType(EditableText).hitTestable().evaluate(),
    ];
    var measured = 0;
    var unresolved = 0;
    var oldRedNewGreen = 0;
    var newRed = 0;
    for (final Element e in elements) {
      final String text = _textOf(e);
      if (text.trim().isEmpty) continue;
      final _Measured? m = _measure(e, shot);
      if (m == null) {
        unresolved++;
        verified[text] = false;
        continue;
      }
      measured++;
      if (m.ratio - m.target < _tolerance) {
        newRed++;
        own += Evaluation.fail(
          'Gerçek renk oranı ${m.ratio.toStringAsFixed(2)} < ${m.target} '
          '("$text", punto ${m.fontSize}); 4 kenarın en kötü kenar-medyanı '
          '(eski tek-piksel ölçümü: ${m.pixelWorst.toStringAsFixed(2)}).',
        );
      } else {
        verified[text] = verified[text] ?? true;
        final RenderObject? ro = e.renderObject;
        if (ro is RenderBox) {
          (provenSizes[text] ??= <Size>[]).add(ro.size);
        }
        if (m.pixelWorst - m.target < _tolerance) {
          // Yöntem farkı raporu: eski ölçüm kırmızı verirdi, yeni geçer.
          oldRedNewGreen++;
          // ignore: avoid_print
          print(
            'OST-192 yöntem farkı: "$text" punto ${m.fontSize} '
            'eski(piksel-en-kötü)=${m.pixelWorst.toStringAsFixed(2)} '
            'yeni(kenar-medyanı)=${m.ratio.toStringAsFixed(2)} '
            'eşik ${m.target}',
          );
        }
      }
    }
    // ignore: avoid_print
    print(
      'OST-192 ekran özeti: ölçülen=$measured çözümlenemeyen=$unresolved '
      'eski-kırmızı→yeni-yeşil=$oldRedNewGreen yeni-kırmızı=$newRed',
    );
    if (!own.passed) return own;

    final Evaluation flutter = await const MinimumTextContrastGuideline()
        .evaluate(tester);
    if (flutter.passed) return flutter;

    final Map<String, List<Size>> proven = <String, List<Size>>{
      for (final MapEntry<String, bool> e in verified.entries)
        if (e.value) e.key: provenSizes[e.key] ?? const <Size>[],
    };
    final Evaluation rest = await _FlutterMinusProven(proven).evaluate(tester);
    return rest; // Flutter'ın başka düğümde kırmızısı varsa AYNEN geçer.
  }
}

/// Flutter'ın örnekleyicisi; yalnız gerçek renkle ÖLÇÜLÜP eşik üstü bulunmuş
/// metinlerin düğümlerini dışarıda bırakır (hepsi `verified`, elle liste yok).
final class _FlutterMinusProven extends MinimumTextContrastGuideline {
  const _FlutterMinusProven(this.proven);

  final Map<String, List<Size>> proven;

  /// Anlamsal düğüm kutusu ile ölçülen metin kutusu arasındaki boyut payı (px).
  static const double _sizeSlack = 1.0;

  @override
  bool shouldSkipNode(SemanticsData data) {
    if (super.shouldSkipNode(data)) return true;
    // Flutter da yalnız `label.isEmpty ? value : label` metnini sınar; etiket
    // doluyken `value` ile eşleşme kırmızı bir düğümü yutmasın.
    final List<Size>? sizes =
        proven[data.label.isEmpty ? data.value : data.label];
    if (sizes == null) return false;
    // H-34: yalnız ölçülmüş metnin kutusuyla aynı boyuttaki düğüm atlanır.
    final Size n = data.rect.size;
    return sizes.any(
      (Size s) =>
          (s.width - n.width).abs() <= _sizeSlack &&
          (s.height - n.height).abs() <= _sizeSlack,
    );
  }
}

final class _Shot {
  _Shot(this.bytes, this.width, this.height);
  final ByteData bytes;
  final int width;
  final int height;
}

final class _Measured {
  _Measured(this.ratio, this.target, this.fontSize, this.pixelWorst);

  /// Karar oranı: 4 kenarın kenar-medyanlarının EN KÖTÜSÜ.
  final double ratio;

  /// ESKİ ölçüm (halkadaki tek en kötü piksel); yalnız raporlama içindir.
  final double pixelWorst;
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
        (w is AnimatedOpacity && w.opacity < 1) ||
        (w is FadeTransition && w.opacity.value < 1) ||
        w is SliverOpacity ||
        w is SliverFadeTransition ||
        w is ImageFiltered ||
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

  final double? size = style.fontSize;
  final bool bold = style.fontWeight == FontWeight.bold;
  final double effective = size ?? 12.0;
  final double target =
      (bold &&
              effective >= MinimumTextContrastGuideline.kBoldTextMinimumSize) ||
          effective >= MinimumTextContrastGuideline.kLargeTextMinimumSize
      ? MinimumTextContrastGuideline.kMinimumRatioLargeText
      : MinimumTextContrastGuideline.kMinimumRatioNormalText;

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

  // Halka 4 kenar şeridine bölünür (üst, alt [köşeler dahil], sol, sağ; derinlik
  // = halka − koruma = 3 px). Kenar başına MEDYAN, karar 4 kenarın EN KÖTÜSÜ:
  // tek çizgi/piksel uç değeri (komşu kenarlık) medyanı bozmaz, kenarın
  // TAMAMI düşük karşıtlıksa medyan da düşer. Eski ölçüm (halkadaki tek en kötü
  // piksel) yalnız raporlama için `pixelWorst`te tutulur.
  final List<List<double>> strips = <List<double>>[
    <double>[],
    <double>[],
    <double>[],
    <double>[],
  ];
  final List<Map<int, List<double>>> byPos = <Map<int, List<double>>>[
    <int, List<double>>{},
    <int, List<double>>{},
    <int, List<double>>{},
    <int, List<double>>{},
  ];
  var pixelWorst = double.infinity;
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
      final double rr = _ratio(composed, bg);
      pixelWorst = math.min(pixelWorst, rr);
      final double cx = x + .5;
      final double cy = y + .5;
      final int side = cy < inner.top
          ? 0
          : cy >= inner.bottom
          ? 1
          : cx < inner.left
          ? 2
          : 3;
      strips[side].add(rr);
      // Kenar-hizalı konum (üst/alt: x, sol/sağ: y). Köşe kareleri (kutunun
      // x/y aralığı dışı) konum kümesine GİRMEZ: yuvarlak köşede görünen sayfa
      // zemini "kesintisiz bölge" sayılmasın; yine de kenar medyanına girer.
      final bool horizontal = side < 2;
      final bool inSpan = horizontal
          ? cx >= inner.left && cx < inner.right
          : cy >= inner.top && cy < inner.bottom;
      if (inSpan) {
        (byPos[side].putIfAbsent(horizontal ? x : y, () => <double>[])).add(rr);
      }
      samples++;
    }
  }
  // Halka ekran dışında/boş: ölçülemedi (fail-closed).
  if (samples == 0) return null;
  double? worst;
  for (var side = 0; side < 4; side++) {
    final List<double> s = strips[side];
    if (s.isEmpty) continue;
    s.sort();
    final double median = s[(s.length - 1) ~/ 2]; // alt medyan (muhafazakâr)
    double sideRatio = median;
    // Ek kural (H-33): kenar uzunluğunun ≥%25'ini KESİNTİSİZ kaplayan düşük
    // karşıtlık bölgesi KIRMIZI. Konum "düşük": derinlik boyunca (3 px) alt
    // medyanı eşik altı (1 px'lik çizgi konumu düşürmez, bölge olamaz).
    final double? run = _longRunRatio(byPos[side], target);
    if (run != null) sideRatio = math.min(sideRatio, run);
    worst = worst == null ? sideRatio : math.min(worst, sideRatio);
  }
  if (worst == null) return null;

  return _Measured(worst, target, size, pixelWorst);
}

/// Kenar boyunca ardışık "düşük" konumların en uzun serisi kenar uzunluğunun
/// [_minRunShare] oranına ulaşıyorsa serinin en kötü konum oranını, yoksa null.
double? _longRunRatio(Map<int, List<double>> positions, double target) {
  if (positions.isEmpty) return null;
  final List<int> keys = positions.keys.toList()..sort();
  final int span = keys.length;
  var runLen = 0;
  var runWorst = double.infinity;
  int? prev;
  var lowTotal = 0; // H-34: kenardaki TOPLAM düşük konum (seri bölünse de)
  var lowWorst = double.infinity;
  double? best; // şartı sağlayan en kötü seri/toplam oranı
  void close() {
    if (runLen > 0 && runLen >= _minRunShare * span) {
      best = best == null ? runWorst : math.min(best!, runWorst);
    }
    runLen = 0;
    runWorst = double.infinity;
  }

  for (final int k in keys) {
    final List<double> v = positions[k]!..sort();
    final double med = v[(v.length - 1) ~/ 2];
    final bool low = med - target < RealColorTextContrastGuideline._tolerance;
    if (prev != null && k != prev + 1) close();
    if (low) {
      runLen++;
      lowTotal++;
      runWorst = math.min(runWorst, med);
      lowWorst = math.min(lowWorst, med);
    } else {
      close();
    }
    prev = k;
  }
  close();
  // Toplam kural: kesintisiz olmasa da düşük konumlar kenarın ≥%25'iyse KIRMIZI.
  if (lowTotal > 0 && lowTotal >= _minRunShare * span) {
    best = best == null ? lowWorst : math.min(best!, lowWorst);
  }
  return best;
}

/// Kenarın bu oranı ve üstünü (kesintisiz seri YA DA toplam) kaplayan düşük
/// karşıtlık = KIRMIZI.
const double _minRunShare = 0.25;

double _ratio(Color a, Color b) {
  final double l1 = a.computeLuminance();
  final double l2 = b.computeLuminance();
  final double hi = math.max(l1, l2);
  final double lo = math.min(l1, l2);
  return (hi + .05) / (lo + .05);
}
