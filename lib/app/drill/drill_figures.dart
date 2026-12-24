// O2-143: the drawings of the six lessons whose questions come from Rust.
// They are drawn left to right in every language (string 6 on the left, the
// headstock on the left, music from left to right). What a sighted learner
// sees is said in words that do not name the answer.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app_theme.dart';
import '../design/ostinato_theme.dart';
import '../design/ostinato_tokens.dart';
import '../ui_copy.dart';
import 'drill_copy.dart';

/// Text drawn on a canvas does not follow the bold setting by itself, and a
/// very large size would leave the drawing: it grows up to 1.6 times.
TextStyle _figureText(BuildContext context, double size, Color color) {
  final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.6);
  return monoText(
    size: scaler.scale(size),
    weight: MediaQuery.boldTextOf(context) ? FontWeight.w700 : FontWeight.w500,
    color: color,
  );
}

void _paintText(Canvas canvas, String text, TextStyle style, Offset centre) {
  final tp = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
  )..layout();
  tp.paint(canvas, centre - Offset(tp.width / 2, tp.height / 2));
}

/// The name of a guitar part, in the learner's language.
UiCopy guitarPartCopy(String part) => switch (part) {
  'headstock' => DrillCopy.partHeadstock,
  'tuning_peg' => DrillCopy.partTuningPeg,
  'nut' => DrillCopy.partNut,
  'neck' => DrillCopy.partNeck,
  'fret_wire' => DrillCopy.partFretWire,
  'body' => DrillCopy.partBody,
  _ => DrillCopy.partBridge,
};

UiCopy _pointCopy(String part) => switch (part) {
  'headstock' => DrillCopy.pointHeadstock,
  'tuning_peg' => DrillCopy.pointTuningPeg,
  'nut' => DrillCopy.pointNut,
  'neck' => DrillCopy.pointNeck,
  'fret_wire' => DrillCopy.pointFretWire,
  'body' => DrillCopy.pointBody,
  _ => DrillCopy.pointBridge,
};

/// A chord diagram: six strings down, four frets, a dot per finger, `x` and
/// `o` above the strings that are not played or open.
class ChordDiagram extends StatelessWidget {
  const ChordDiagram({super.key, required this.frets});

  /// String 6 to string 1.
  final String frets;

  @override
  Widget build(BuildContext context) {
    final palette = OstinatoPalette.of(context);
    final strings = [
      for (var i = 0; i < frets.length; i++)
        uiText(
          context,
          switch (frets[i]) {
            'x' => DrillCopy.shapeMuted,
            '0' => DrillCopy.shapeOpen,
            _ => DrillCopy.shapeFret,
          },
          values: {
            'v0': frets.length - i,
            if (frets[i] != 'x' && frets[i] != '0') 'v1': frets[i],
          },
        ),
    ];
    return Semantics(
      label: strings.join('. '),
      child: Center(
        child: SizedBox(
          width: OstinatoSize.figureWidth,
          height: OstinatoSize.figureHeight,
          child: CustomPaint(
            key: const Key('drill-chord-diagram'),
            painter: ChordDiagramPainter(
              frets: frets,
              palette: palette,
              markStyle: _figureText(context, OstinatoType.lead, palette.ink),
            ),
          ),
        ),
      ),
    );
  }
}

class ChordDiagramPainter extends CustomPainter {
  ChordDiagramPainter({
    required this.frets,
    required this.palette,
    required this.markStyle,
  });

  final String frets;
  final OstinatoPalette palette;
  final TextStyle markStyle;

  @override
  void paint(Canvas canvas, Size size) {
    const rows = 4;
    final left = size.width * 0.12, right = size.width * 0.88;
    final top = size.height * 0.16, bottom = size.height * 0.96;
    final stringGap = (right - left) / (frets.length - 1);
    final fretGap = (bottom - top) / rows;
    final line = Paint()
      ..color = palette.inkSoft
      ..strokeWidth = 1.4;
    for (var r = 1; r <= rows; r++) {
      final y = top + r * fretGap;
      canvas.drawLine(Offset(left, y), Offset(right, y), line);
    }
    canvas.drawLine(
      Offset(left, top),
      Offset(right, top),
      Paint()
        ..color = palette.ink
        ..strokeWidth = 5,
    );
    final dot = Paint()..color = palette.primary;
    final open = Paint()
      ..color = markStyle.color ?? palette.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    for (var i = 0; i < frets.length; i++) {
      final x = left + i * stringGap;
      canvas.drawLine(Offset(x, top), Offset(x, bottom), line);
      final fret = int.tryParse(frets[i]);
      if (fret == null) {
        _paintText(canvas, '×', markStyle, Offset(x, top / 2));
      } else if (fret == 0) {
        // Drawn: the app's fonts have no circle sign.
        canvas.drawCircle(Offset(x, top / 2), 4.5, open);
      } else {
        canvas.drawCircle(
          Offset(x, top + (fret - 0.5) * fretGap),
          math.min(stringGap, fretGap) * 0.42,
          dot,
        );
      }
    }
  }

  @override
  bool shouldRepaint(ChordDiagramPainter old) =>
      old.frets != frets ||
      old.palette != palette ||
      old.markStyle != markStyle;
}

/// The guitar lying on its side with a numbered point per part. The points
/// are the answers: full touch targets above and below the drawing, each with
/// a line to its part.
class GuitarPartsAnswer extends StatelessWidget {
  const GuitarPartsAnswer({
    super.key,
    required this.parts,
    required this.expected,
    required this.chosen,
    required this.onChoose,
  });

  final List<String> parts;
  final int expected;

  /// The chosen point once answered, else null.
  final int? chosen;
  final ValueChanged<int> onChoose;

  @override
  Widget build(BuildContext context) {
    final palette = OstinatoPalette.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        final width = math.min(box.maxWidth, 560.0);
        final drawing = width * 0.42;
        const half = OstinatoSize.touch / 2;
        double x(GuitarSpot s) =>
            (s.button * width).clamp(half, width - half).toDouble();
        double top(GuitarSpot s) => s.above ? 0 : drawing + OstinatoSize.touch;
        return Center(
          child: SizedBox(
            width: width,
            height: OstinatoSize.touch + drawing + OstinatoSize.touch,
            child: Stack(
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    key: const Key('drill-guitar'),
                    painter: GuitarPainter(
                      palette: palette,
                      band: OstinatoSize.touch,
                      spots: [
                        for (final p in parts)
                          (guitarSpots[p]!, x(guitarSpots[p]!)),
                      ],
                    ),
                  ),
                ),
                for (var i = 0; i < parts.length; i++)
                  Positioned(
                    // fiziksel-yön: the drawing is not mirrored, its points follow it
                    left: x(guitarSpots[parts[i]]!) - half,
                    top: top(guitarSpots[parts[i]]!),
                    width: OstinatoSize.touch,
                    height: OstinatoSize.touch,
                    child: _point(context, palette, i),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _point(BuildContext context, OstinatoPalette palette, int i) {
    final answered = chosen != null;
    final (Color edge, IconData? icon) = !answered
        ? (palette.outline, null)
        : i == expected
        ? (palette.success, Icons.check)
        : i == chosen
        ? (palette.warnInk, Icons.change_history)
        : (palette.outline, null);
    return Semantics(
      button: true,
      enabled: !answered,
      label: uiText(
        context,
        DrillCopy.pointLabel,
        values: {'v0': i + 1, 'v1': uiText(context, _pointCopy(parts[i]))},
      ),
      onTap: answered ? null : () => onChoose(i),
      excludeSemantics: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkResponse(
          key: Key('drill-option-$i'),
          onTap: answered ? null : () => onChoose(i),
          radius: OstinatoSize.touch / 2,
          child: Center(
            child: Container(
              width: OstinatoSize.iconButton,
              height: OstinatoSize.iconButton,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: palette.surface,
                border: Border.all(
                  color: edge,
                  width: OstinatoSize.focusBorder,
                ),
              ),
              child: icon != null
                  ? Icon(icon, size: OstinatoSize.icon, color: edge)
                  : FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '${i + 1}',
                        style: monoText(
                          size: OstinatoType.body,
                          color: palette.textBody,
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

/// Where a part is: the place of its button (share of the width, above or
/// below) and the spot on the drawing its line ends at (shares of the drawing).
typedef GuitarSpot = ({double button, bool above, Offset end});

const Map<String, GuitarSpot> guitarSpots = {
  'tuning_peg': (button: 0.07, above: true, end: Offset(0.07, 0.27)),
  'nut': (button: 0.26, above: true, end: Offset(0.18, 0.42)),
  'fret_wire': (button: 0.46, above: true, end: Offset(0.46, 0.43)),
  'body': (button: 0.72, above: true, end: Offset(0.72, 0.18)),
  'headstock': (button: 0.12, above: false, end: Offset(0.12, 0.54)),
  'neck': (button: 0.38, above: false, end: Offset(0.383, 0.55)),
  'bridge': (button: 0.86, above: false, end: Offset(0.86, 0.58)),
};

class GuitarPainter extends CustomPainter {
  GuitarPainter({
    required this.palette,
    required this.band,
    required this.spots,
  });

  final OstinatoPalette palette;

  /// Height of the button rows above and below the drawing.
  final double band;

  /// Each spot with the x of its button's centre.
  final List<(GuitarSpot, double)> spots;

  /// The fret wires, as shares of the width; 0.46 carries the point
  /// and the neck's point lies between two of them.
  static const _wires = [0.24, 0.30, 0.355, 0.41, 0.46, 0.505];

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height - 2 * band;
    canvas
      ..save()
      ..translate(0, band);
    Offset at(double x, double y) => Offset(x * w, y * h);
    final fill = Paint()..color = palette.controlSurface;
    final edge = Paint()
      ..color = palette.inkSoft
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    final ink = Paint()..color = palette.ink;
    void shape(Path p) => canvas
      ..drawPath(p, fill)
      ..drawPath(p, edge);

    // Body: the wide lower part on the right, a waist, the upper part.
    shape(
      Path()
        ..moveTo(0.56 * w, 0.5 * h)
        ..cubicTo(0.54 * w, 0.06 * h, 0.68 * w, 0.06 * h, 0.74 * w, 0.16 * h)
        ..cubicTo(0.80 * w, 0.02 * h, 0.99 * w, 0.0, 0.99 * w, 0.5 * h)
        ..cubicTo(0.99 * w, 1.0 * h, 0.80 * w, 0.98 * h, 0.74 * w, 0.84 * h)
        ..cubicTo(0.68 * w, 0.94 * h, 0.54 * w, 0.94 * h, 0.56 * w, 0.5 * h)
        ..close(),
    );
    canvas.drawCircle(at(0.68, 0.5), 0.13 * h, ink);
    // Neck, then the headstock with three pegs on each side.
    shape(Path()..addRect(Rect.fromPoints(at(0.18, 0.41), at(0.61, 0.59))));
    for (final x in const [0.05, 0.09, 0.13]) {
      for (final (from, to) in const [(0.36, 0.27), (0.64, 0.73)]) {
        canvas
          ..drawLine(at(x + 0.02, from), at(x + 0.02, to), edge)
          ..drawCircle(at(x + 0.02, to), 0.04 * h, ink);
      }
    }
    shape(
      Path()
        ..moveTo(0.18 * w, 0.41 * h)
        ..lineTo(0.15 * w, 0.35 * h)
        ..lineTo(0.03 * w, 0.33 * h)
        ..lineTo(0.03 * w, 0.67 * h)
        ..lineTo(0.15 * w, 0.65 * h)
        ..lineTo(0.18 * w, 0.59 * h)
        ..close(),
    );
    final wire = Paint()
      ..color = palette.inkSoft
      ..strokeWidth = 2;
    for (final x in _wires) {
      canvas.drawLine(at(x, 0.41), at(x, 0.59), wire);
    }
    // Strings from the nut to the bridge, then both bars over them.
    final string = Paint()
      ..color = palette.outline
      ..strokeWidth = 0.8;
    for (var i = 0; i < 6; i++) {
      final y = 0.435 + i * 0.026;
      canvas.drawLine(at(0.18, y), at(0.86, y), string);
    }
    final bar = Paint()
      ..color = palette.ink
      ..strokeWidth = 4;
    canvas
      ..drawLine(at(0.18, 0.40), at(0.18, 0.60), bar)
      ..drawLine(at(0.86, 0.36), at(0.86, 0.64), bar..strokeWidth = 6);

    // Lines from the buttons to the parts.
    final lead = Paint()
      ..color = palette.primary
      ..strokeWidth = 1.6;
    final end = Paint()..color = palette.primary;
    for (final (spot, x) in spots) {
      final to = at(spot.end.dx, spot.end.dy);
      canvas
        ..drawLine(Offset(x, spot.above ? 0 : h), to, lead)
        ..drawCircle(to, 3.5, end);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(GuitarPainter old) =>
      old.palette != palette || !_sameSpots(old.spots, spots);

  static bool _sameSpots(
    List<(GuitarSpot, double)> a,
    List<(GuitarSpot, double)> b,
  ) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// The chart of the lesson, `|: G | Em | C | 1. D :| 2. G ||`, with one sign
/// highlighted (colour and a box behind it).
class ChordChart extends StatelessWidget {
  const ChordChart({super.key, required this.sign});

  final String sign;

  @override
  Widget build(BuildContext context) {
    final palette = OstinatoPalette.of(context);
    final label = switch (sign) {
      'repeat_start' => uiText(context, DrillCopy.chartRepeatStart),
      'repeat_end' => uiText(context, DrillCopy.chartRepeatEnd),
      'double_bar_line' => uiText(context, DrillCopy.chartDoubleBar),
      _ => uiText(
        context,
        DrillCopy.chartEnding,
        values: {'v0': sign == 'first_ending' ? 1 : 2},
      ),
    };
    return Semantics(
      label: label,
      child: AspectRatio(
        aspectRatio: 2.8,
        child: CustomPaint(
          key: const Key('drill-chart'),
          painter: ChordChartPainter(
            sign: sign,
            palette: palette,
            textStyle: _figureText(context, OstinatoType.lead, palette.ink),
          ),
        ),
      ),
    );
  }
}

class ChordChartPainter extends CustomPainter {
  ChordChartPainter({
    required this.sign,
    required this.palette,
    required this.textStyle,
  });

  final String sign;
  final OstinatoPalette palette;
  final TextStyle textStyle;

  static const _chords = ['G', 'Em', 'C', 'D', 'G'];

  @override
  void paint(Canvas canvas, Size size) {
    final left = size.width * 0.04, right = size.width * 0.96;
    final top = size.height * 0.42, bottom = size.height * 0.86;
    final bar = (right - left) / _chords.length;
    final middle = (top + bottom) / 2;
    Color of(String s) => s == sign ? palette.primary : palette.ink;
    void box(double from, double to, double upper, double lower) =>
        canvas.drawRRect(
          RRect.fromLTRBR(
            from,
            upper,
            to,
            lower,
            const Radius.circular(OstinatoRadius.xs),
          ),
          Paint()..color = palette.selection,
        );
    void line(double x, double width, Color color) => canvas.drawLine(
      Offset(x, top),
      Offset(x, bottom),
      Paint()
        ..color = color
        ..strokeWidth = width,
    );
    void dots(double x, Color color) {
      for (final dy in const [-7.0, 7.0]) {
        canvas.drawCircle(Offset(x, middle + dy), 2.6, Paint()..color = color);
      }
    }

    // The box goes first, behind its sign.
    switch (sign) {
      case 'repeat_start':
        box(left - 5, left + 19, top - 6, bottom + 6);
      case 'repeat_end':
        box(left + 4 * bar - 19, left + 4 * bar + 5, top - 6, bottom + 6);
      case 'double_bar_line':
        box(right - 11, right + 6, top - 6, bottom + 6);
      case 'first_ending':
        box(left + 3 * bar, left + 4 * bar, size.height * 0.04, top - 4);
      default:
        box(left + 4 * bar, right, size.height * 0.04, top - 4);
    }
    for (var i = 1; i < 4; i++) {
      line(left + i * bar, 1.4, palette.ink);
    }
    line(left, 4, of('repeat_start'));
    line(left + 6, 1.4, of('repeat_start'));
    dots(left + 13, of('repeat_start'));
    final end = left + 4 * bar;
    line(end, 4, of('repeat_end'));
    line(end - 6, 1.4, of('repeat_end'));
    dots(end - 13, of('repeat_end'));
    line(right, 1.4, of('double_bar_line'));
    line(right - 5, 1.4, of('double_bar_line'));
    for (var i = 0; i < _chords.length; i++) {
      _paintText(
        canvas,
        _chords[i],
        textStyle,
        Offset(left + (i + 0.5) * bar, middle),
      );
    }
    for (final (s, i) in const [('first_ending', 3), ('second_ending', 4)]) {
      final from = left + i * bar + 3, to = left + (i + 1) * bar - 3;
      final y = size.height * 0.08;
      canvas.drawPath(
        Path()
          ..moveTo(from, top - 7)
          ..lineTo(from, y)
          ..lineTo(to, y),
        Paint()
          ..color = of(s)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
      _paintText(
        canvas,
        '${i - 2}.',
        textStyle.copyWith(color: of(s)),
        Offset(from + bar * 0.3, (y + top - 5) / 2),
      );
    }
  }

  @override
  bool shouldRepaint(ChordChartPainter old) =>
      old.sign != sign || old.palette != palette || old.textStyle != textStyle;
}
