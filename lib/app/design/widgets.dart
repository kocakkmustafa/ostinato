import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show BoxParentData, RenderShiftedBox;

import 'large_text.dart';
import 'ostinato_theme.dart';
import 'ostinato_tokens.dart';
import '../app_theme.dart';

export 'busy.dart';

/// Camsı/yarı-saydam kart — Ostinato'nun malzeme imzası (Lissom'un mat kili
/// DEĞİL). FLAG #25: kart başına BackdropFilter YOK; kart yarı saydam düz
/// dolgudur. Ekrandaki tek blur katmanı `glass_layer.dart` yolundan gelir.
class GlassCard extends StatelessWidget {
  /// Varsayılan cam gradyanı — ADLANDIRILDI ki kontrast kapısı
  /// (`test/contrast_test.dart`) onu ELLE kopyalamak zorunda kalmasın.
  /// Elle kopyalanan bir zemin, temanın rengi değişince sessizce bayatlar
  /// ve kapı ölçmediği bir pikseli ölçmeye devam eder.
  static const List<Color> defaultGradient = <Color>[
    OstinatoColors.glassStart,
    OstinatoColors.glassEnd,
  ];

  const GlassCard({
    super.key,
    required this.child,
    this.gradientColors,
    this.padding = const EdgeInsets.all(OstinatoSpace.lgPlus),
    this.borderRadius = OstinatoRadius.xl,
  });

  final Widget child;
  final List<Color>? gradientColors;
  final EdgeInsetsGeometry padding;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final BorderRadius radius = BorderRadius.circular(borderRadius);
    return ClipRRect(
      borderRadius: radius,
      child: Container(
        padding: switch (padding) {
          final EdgeInsets room => textRoom(context, room),
          final room => room,
        },
        decoration: BoxDecoration(
          borderRadius: radius,
          gradient: LinearGradient(
            begin: AlignmentDirectional.topStart,
            end: AlignmentDirectional.bottomEnd,
            colors:
                gradientColors ??
                [
                  OstinatoPalette.of(context).glassStart,
                  OstinatoPalette.of(context).glassEnd,
                ],
          ),
          border: Border.all(color: OstinatoPalette.of(context).glassBorder),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: OstinatoPalette.of(context).glassShadow,
              blurRadius: 30,
              offset: const Offset(0, 14),
            ),
          ],
        ),
        child: child,
      ),
    );
  }
}

/// Dokuz-nokta üst-gövde iskeleti — tasarım panelinin SVG şeması (viewBox
/// 200×216) Flutter'a birebir taşındı. `tiltDeg`: gövde `(100,200)` etrafında
/// döner (Live ekranı). `bandLowDeg/bandHighDeg` dolu olduğunda arkada
/// eğitmen bandının kama-dilimi çizilir; `markerDeg` doluysa kesik çizgiyle
/// bir açı imlenir (eşik ya da "sen" çizgisi).
class SkeletonFigurePainter extends CustomPainter {
  const SkeletonFigurePainter({
    this.tiltDeg = 0,
    this.color = OstinatoColors.ink,
    this.bandLowDeg,
    this.bandHighDeg,
    this.bandColor,
    this.markerDeg,
    this.markerColor = OstinatoColors.inkMarker,
    this.dim = false,
  });

  final double tiltDeg;
  final Color color;
  final double? bandLowDeg;
  final double? bandHighDeg;
  final Color? bandColor;
  final double? markerDeg;
  final Color markerColor;

  /// Kadraj-hatası hâlinde kalça noktaları soluklaşır (setup check).
  final bool dim;

  static const double _viewW = 200, _viewH = 216, _wedgeR = 150;
  static const Offset _hipMid = Offset(100, 200);

  Offset _angle(double deg, double radius) {
    final double r = deg * math.pi / 180;
    return Offset(100 + radius * math.sin(r), 200 - radius * math.cos(r));
  }

  // Kesikli çizgi — duruş işareti ve kol segmentleri için (aşağıya bkz.).
  // Düz `drawLine`dan BİLEREK farklı bir çizgi STİLİ, yalnız daha soluk bir
  // ton değil: "izleniyor" ile "izlenmiyor" arasındaki fark opaklıkla
  // karışabilir, çizgi TÜRÜyle karışmaz.
  static void _dashedLine(Canvas canvas, Offset a, Offset b, Paint p) {
    const double dash = 3.4;
    const double gap = 3;
    final double total = (b - a).distance;
    if (total == 0) return;
    final Offset dir = (b - a) / total;
    double covered = 0;
    while (covered < total) {
      final double segEnd = math.min(covered + dash, total);
      canvas.drawLine(a + dir * covered, a + dir * segEnd, p);
      covered = segEnd + gap;
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / _viewW, size.height / _viewH);

    if (bandLowDeg != null && bandHighDeg != null) {
      final Paint wedge = Paint()
        ..color = bandColor ?? OstinatoColors.inkWedge
        ..style = PaintingStyle.fill;
      final Path path = Path()..moveTo(_hipMid.dx, _hipMid.dy);
      final Offset p1 = _angle(bandLowDeg!, _wedgeR);
      final Offset p2 = _angle(bandHighDeg!, _wedgeR);
      path.lineTo(p1.dx, p1.dy);
      path.arcToPoint(p2, radius: const Radius.circular(_wedgeR));
      path.close();
      canvas.drawPath(path, wedge);
    }

    // Dikey referans çizgisi.
    final Paint dash = Paint()
      ..color = color.withValues(alpha: .55)
      ..strokeWidth = 1;
    canvas.drawLine(const Offset(100, 200), const Offset(100, 60), dash);

    if (markerDeg != null) {
      final Offset m = _angle(markerDeg!, 148);
      // Dashed, as the lesson text says ("dashed line").
      _dashedLine(
        canvas,
        const Offset(100, 200),
        m,
        Paint()
          ..color = markerColor
          ..strokeWidth = 1.4,
      );
    }

    canvas.translate(100, 200);
    canvas.rotate(tiltDeg * math.pi / 180);
    canvas.translate(-100, -200);

    final Paint limb = Paint()
      ..color = color
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;
    final Paint limbFaint = Paint()
      ..color = color.withValues(alpha: .32)
      ..strokeWidth = 2.1
      ..strokeCap = StrokeCap.round;

    void line(Offset a, Offset b, Paint p) => canvas.drawLine(a, b, p);
    void dot(Offset c, double r, Paint p) => canvas.drawCircle(c, r, p);

    void dashedLine(Offset a, Offset b, Paint p) =>
        _dashedLine(canvas, a, b, p);

    const Offset neck = Offset(100, 78);
    const Offset ls = Offset(72, 92), rs = Offset(128, 92);
    Offset lh = const Offset(82, 200), rh = const Offset(118, 200);
    // Dirsek/bilek noktaları — koordinatör hükmü (2026-08-06): gövde
    // ÇİZGİSİ (hipMid→neck, omuz-omuz, kalça-kalça) `tiltDeg` ile CANLI
    // döner; bu dört nokta İSE motor tarafından hiç ölçülmez, yalnız
    // gövdeyle birlikte RİJİT taşınır. Kullanıcı gövdenin canlı döndüğünü
    // görünce figürün TAMAMINI canlı okur — kollar SESSİZCE donuk kalırsa
    // bu, ailenin "yokluk kendi anlatısını taşır" kuralının ihlalidir
    // (kısmi canlılık, tam sahtelikten daha ikna edici olduğu için daha
    // tehlikelidir). Çözüm B uygulandı: kollar KESİKLİ çizilir ve
    // eklem-noktası (dot) TAŞIMAZ — dot bu figürde "bulunan gerçek
    // landmark" anlamına gelir (kalça/boyun/omuz), kollar bunu hak
    // etmiyor. Canlı dirsek-açısı ölçümü hâlâ YOK (bkz.
    // lesson_demo_screen.dart aynı sınır, `data` kaydı) — o gelirse Çözüm
    // A'ya (gerçek açıyla pozlamak) geçilir; o güne dek bu render kendi
    // yokluğunu SÖYLER, gizlemez.
    const Offset le = Offset(56, 142), re = Offset(144, 142);
    const Offset lw = Offset(76, 180), rw = Offset(124, 180);

    line(_hipMid, neck, limb);
    line(ls, rs, limb);
    line(lh, rh, limb);
    dashedLine(ls, le, limbFaint);
    dashedLine(le, lw, limbFaint);
    dashedLine(rs, re, limbFaint);
    dashedLine(re, rw, limbFaint);

    final Paint hipPaint = dim
        ? (Paint()
            ..color = color.withValues(alpha: .3)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6)
        : (Paint()..color = color);
    if (dim) {
      canvas.drawCircle(lh, 4.4, hipPaint);
      canvas.drawCircle(rh, 4.4, hipPaint);
    } else {
      dot(lh, 4.4, Paint()..color = color);
      dot(rh, 4.4, Paint()..color = color);
    }

    dot(neck, 4.4, Paint()..color = color);
    dot(ls, 4.4, Paint()..color = color);
    dot(rs, 4.4, Paint()..color = color);
    // Dirsek/bilek landmark NOKTASI taşımaz (bkz. yukarıdaki şerh) — bir
    // dot bu figürde "burada gerçek bir nokta bulundu" der, kollar için
    // bu doğru değil.

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant SkeletonFigurePainter old) =>
      old.tiltDeg != tiltDeg ||
      old.color != color ||
      old.markerDeg != markerDeg ||
      old.markerColor != markerColor ||
      old.bandLowDeg != bandLowDeg ||
      old.bandHighDeg != bandHighDeg ||
      old.bandColor != bandColor ||
      old.dim != dim;
}

/// Yatay bant şeridi — Live ekranının alt izleyicisi (eğitmen aralığı + "sen"
/// imleyicisi). Sayı değil KONUM gösterir; puanlamaz.
class HorizontalBandTrack extends StatelessWidget {
  const HorizontalBandTrack({
    super.key,
    required this.lowDeg,
    required this.highDeg,
    required this.maxDeg,
    this.youDeg,
    required this.color,
    this.height = OstinatoSize.bandTrackThin,
  });

  final double lowDeg;
  final double highDeg;
  final double maxDeg;

  /// "Sen" imleyicisi — NULL olabilir. Kütüphane kartında canlı bir ölçüm
  /// YOKTUR; oraya bir imleyici çizmek, olmayan bir ölçümü ima ederdi.
  final double? youDeg;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext ctx, BoxConstraints c) {
        double x(double deg) => (deg.clamp(0, maxDeg) / maxDeg) * c.maxWidth;
        return SizedBox(
          height: height,
          child: Stack(
            children: <Widget>[
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: OstinatoPalette.of(context).controlSurface,
                    borderRadius: BorderRadius.circular(OstinatoRadius.smMinus),
                    border: Border.all(
                      color: OstinatoPalette.of(context).controlBorder,
                    ),
                  ),
                ),
              ),
              Positioned(
                left: x(lowDeg), // fiziksel-yön: ölçek ekseni soldan sağa
                top: 0,
                bottom: 0,
                width: (x(highDeg) - x(lowDeg)).clamp(2, c.maxWidth),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: .75),
                    borderRadius: BorderRadius.circular(OstinatoRadius.smMinus),
                  ),
                ),
              ),
              if (youDeg != null)
                Positioned(
                  key: const Key('you-marker'),
                  // fiziksel-yön: ölçek ekseni soldan sağa
                  left: (x(youDeg!) - OstinatoSize.bar / 2).clamp(
                    0,
                    c.maxWidth - OstinatoSize.bar,
                  ),
                  top: -OstinatoSpace.xs,
                  bottom: -OstinatoSpace.xs,
                  width: OstinatoSize.bar,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: OstinatoPalette.of(context).ink,
                      borderRadius: BorderRadius.circular(OstinatoRadius.xs),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// Original 38px glass visual inside a 48px native button target.
/// IconButton retains keyboard focus and one accessible action.
class GlassIconButton extends StatelessWidget {
  const GlassIconButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.semanticLabel,
  });
  final String icon;
  final VoidCallback? onTap;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final label = semanticLabel ?? icon;
    return FocusRing(
      borderRadius: OstinatoRadius.all(OstinatoRadius.lg),
      child: SizedBox(
        width: OstinatoSize.touch,
        height: OstinatoSize.touch,
        child: Tooltip(
          message: label,
          excludeFromSemantics: true,
          child: IconButton(
            onPressed: onTap,
            iconSize: OstinatoSize.iconButton,
            padding: EdgeInsets.zero,
            visualDensity: VisualDensity.standard,
            constraints: const BoxConstraints.tightFor(
              width: OstinatoSize.touch,
              height: OstinatoSize.touch,
            ),
            style: const ButtonStyle(
              minimumSize: WidgetStatePropertyAll(
                Size.square(OstinatoSize.touch),
              ),
              maximumSize: WidgetStatePropertyAll(
                Size.square(OstinatoSize.touch),
              ),
              padding: WidgetStatePropertyAll(EdgeInsets.zero),
              visualDensity: VisualDensity.standard,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            // IconButton owns the single tap/focus/disabled semantics action.
            // Only its label is contributed here; the glyph is decorative.
            icon: Semantics(
              label: label,
              excludeSemantics: true,
              child: SizedBox(
                width: OstinatoSize.iconButton,
                height: OstinatoSize.iconButton,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: onTap == null
                        ? OstinatoPalette.of(context).disabledBackground
                        : OstinatoPalette.of(context).controlSurface,
                    borderRadius: BorderRadius.circular(OstinatoRadius.md),
                    border: Border.all(
                      color: OstinatoPalette.of(context).controlBorder,
                    ),
                  ),
                  child: Center(
                    // O2-080: the sign grows with the text as far as its box
                    // allows; a taller line was clipped and hid the arrow.
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        icon,
                        style: hankenText(
                          size: OstinatoType.leadPlus,
                          color: onTap == null
                              ? OstinatoPalette.of(context).disabledForeground
                              : OstinatoPalette.of(context).inkSoft,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Gezinme kartı dokunuşu: `InkWell` kendi başına `button` rolü vermez, ekran
/// okuyucu kartı "düğme" diye söylemez (DEN-AE-13). Kartın metinleri tek
/// etikette birleşir; rol `button`. Yerleşimi ve dokunuş davranışı `InkWell`
/// ile aynıdır; üstünde `Material` bulunmalıdır.
class NavCardInkWell extends StatelessWidget {
  const NavCardInkWell({
    super.key,
    required this.onTap,
    required this.child,
    this.borderRadius,
  });

  final VoidCallback onTap;
  final Widget child;
  final BorderRadius? borderRadius;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      button: true,
      child: FocusRing(
        borderRadius: borderRadius,
        child: InkWell(borderRadius: borderRadius, onTap: onTap, child: child),
      ),
    ),
  );
}

/// Klavye odağı halkası (OST-098, DEN-AE-14): altındaki odaklanabilir öğe
/// (örn. `InkWell`) klavyeyle odak alınca 3 px'lik `focus` renkli halka çizer.
/// Temanın `focusColor`ı (α .18) tek başına ≥ 3:1 vermez; halka onu tamamlar.
///
/// Yalnız klavye/uzaktan gezinme kipinde (`FocusHighlightMode.traditional`)
/// görünür: dokunmayla halka çıkmaz. Yerleşimi değiştirmez (ön plan dekorasyonu,
/// kenar içeride çizilir); odak sırasına katılmaz (`skipTraversal`).
class FocusRing extends StatefulWidget {
  const FocusRing({super.key, required this.child, this.borderRadius});

  final Widget child;
  final BorderRadius? borderRadius;

  @override
  State<FocusRing> createState() => _FocusRingState();
}

class _FocusRingState extends State<FocusRing> {
  bool _focused = false;
  bool _keyboard =
      FocusManager.instance.highlightMode == FocusHighlightMode.traditional;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addHighlightModeListener(_modeChanged);
  }

  @override
  void dispose() {
    FocusManager.instance.removeHighlightModeListener(_modeChanged);
    super.dispose();
  }

  void _modeChanged(FocusHighlightMode mode) {
    if (!mounted) return;
    setState(() => _keyboard = mode == FocusHighlightMode.traditional);
  }

  @override
  Widget build(BuildContext context) {
    final show = _focused && _keyboard;
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      // Anlamsal ağaca ek `focusable` katmanı koymaz (InkWell'inki geçerli).
      includeSemantics: false,
      onFocusChange: (focused) {
        if (mounted) setState(() => _focused = focused);
      },
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: widget.borderRadius,
          border: show
              ? Border.all(color: OstinatoPalette.of(context).focus, width: 3)
              : null,
        ),
        child: widget.child,
      ),
    );
  }
}

/// OST-274: odak halkası komşu metni örtmesin. [FocusRing] 3 px'i öğenin
/// İÇİNDE çizer; öğe kenarında içerik 0 px'teyse halka ilk/son harfi örter.
/// Çözüm yalnız YATAY ve yerleşimi kaydırmaz: `FocusBleed(child: FocusRing(
/// child: InkWell(child: FocusBleed.inset(içerik))))` — öğe (InkWell + halka)
/// sağa ve sola [extent] px dışa büyür, içerik [extent] px dolguyla AYNI piksel
/// konumunda kalır. Halka hâlâ öğenin içindedir (D5 ölçüsü aynı); metinle halka
/// iç kenarı arası `extent − 3` px olur.
///
/// Kendi boyutu çocuğun boyutundan yatayda 2 × [extent] küçüktür: üst öğe için
/// düzen eskisiyle aynıdır. Dokunma alanı eski dikdörtgenle aynıdır (dışa taşan
/// bant dokunmaya katılmaz, yani küçülme de büyüme de yok); anlam (semantics)
/// dikdörtgeni yatayda en çok 2 × [extent] genişler. Dikeyde hiçbir şey
/// değişmez (satırlar bitişik; dikey taşma komşunun üstüne biner). Çizim
/// kırpılmaz: taşan bant için üst öğede en az [extent] px boşluk bulunmalıdır.
class FocusBleed extends StatelessWidget {
  const FocusBleed({super.key, required this.child});

  final Widget child;

  /// Taşma payı: halka (3 px) + ≥ 2 px boşluk.
  static const double extent = OstinatoSpace.xsNudge;

  /// [FocusBleed] içindeki öğenin (`InkWell`) çocuğuna yatay dolgu: içerik
  /// eski konumunda kalır.
  static Widget inset(Widget content) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: extent),
    child: content,
  );

  @override
  Widget build(BuildContext context) => _FocusBleedBox(child: child);
}

class _FocusBleedBox extends SingleChildRenderObjectWidget {
  const _FocusBleedBox({required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderFocusBleed();
}

class _RenderFocusBleed extends RenderShiftedBox {
  _RenderFocusBleed() : super(null);

  static const double _b = FocusBleed.extent;

  /// Çocuğa verilen kısıt: yatayda 2 × [FocusBleed.extent] geniş, dikeyde aynı.
  static BoxConstraints _inner(BoxConstraints c) => BoxConstraints(
    minWidth: c.minWidth + 2 * _b,
    maxWidth: c.hasBoundedWidth ? c.maxWidth + 2 * _b : double.infinity,
    minHeight: c.minHeight,
    maxHeight: c.maxHeight,
  );

  @override
  void performLayout() {
    final c = constraints;
    final child = this.child!;
    child.layout(_inner(c), parentUsesSize: true);
    size = c.constrain(Size(child.size.width - 2 * _b, child.size.height));
    (child.parentData! as BoxParentData).offset = const Offset(-_b, 0);
  }

  @override
  double computeMinIntrinsicWidth(double height) =>
      math.max(0, (child?.getMinIntrinsicWidth(height) ?? 0) - 2 * _b);

  @override
  double computeMaxIntrinsicWidth(double height) =>
      math.max(0, (child?.getMaxIntrinsicWidth(height) ?? 0) - 2 * _b);

  @override
  double computeMinIntrinsicHeight(double width) =>
      child?.getMinIntrinsicHeight(width + 2 * _b) ?? 0;

  @override
  double computeMaxIntrinsicHeight(double width) =>
      child?.getMaxIntrinsicHeight(width + 2 * _b) ?? 0;

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final s = child!.getDryLayout(_inner(constraints));
    return constraints.constrain(Size(s.width - 2 * _b, s.height));
  }

  @override
  double? computeDryBaseline(
    BoxConstraints constraints,
    TextBaseline baseline,
  ) => child?.getDryBaseline(_inner(constraints), baseline);
}

/// Birincil eylem düğmesi — koyu, tam-genişlik.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.dim = false,
  });
  final String label;
  final VoidCallback? onPressed;
  final bool dim;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: FilledButton(
      onPressed: onPressed,
      style:
          FilledButton.styleFrom(
            backgroundColor: dim
                ? OstinatoPalette.of(context).controlSurface
                : OstinatoPalette.of(context).primary,
            foregroundColor: dim
                ? OstinatoPalette.of(context).ink
                : OstinatoPalette.of(context).onPrimary,
            disabledBackgroundColor: OstinatoPalette.of(
              context,
            ).disabledBackground,
            disabledForegroundColor: OstinatoPalette.of(
              context,
            ).disabledForeground,
            // The sides: a label that fills the button must not touch its edge.
            padding: const EdgeInsets.symmetric(
              horizontal: OstinatoSpace.sm,
              vertical: OstinatoSpace.lg,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(OstinatoRadius.lgNudge),
            ),
          ).copyWith(
            side: WidgetStateProperty.resolveWith(
              (states) => BorderSide(
                color: states.contains(WidgetState.focused)
                    ? dim
                          ? OstinatoPalette.of(context).focus
                          : OstinatoPalette.of(context).onPrimary
                    : Colors.transparent,
                width: OstinatoSize.focusBorder,
              ),
            ),
          ),
      child: Text(
        label,
        style: hankenText(
          size: OstinatoType.lead,
          weight: FontWeight.w500,
          color: onPressed == null
              ? OstinatoPalette.of(context).disabledForeground
              : dim
              ? OstinatoPalette.of(context).ink
              : OstinatoPalette.of(context).onPrimary,
        ),
      ),
    ),
  );
}
