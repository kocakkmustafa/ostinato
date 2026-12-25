import 'package:flutter/material.dart';

import '../app_theme.dart';
import 'drill_generator.dart';

/// Staff step from the bottom line (treble E4 = 0, bass G2 = 0); the same
/// numbering as `pianoStaffPosition`.
int drillStaffStep(String pitch, String clef) =>
    'CDEFGAB'.indexOf(pitch[0]) +
    int.parse(pitch.substring(1)) * 7 -
    (clef == 'treble' ? 30 : 18);

/// Key-signature steps per clef, in the order they are written.
const Map<String, List<int>> staffSharpSteps = {
  'treble': [8, 5, 9, 6, 3, 7, 4], // F5 C5 G5 D5 A4 E5 B4
  'bass': [6, 3, 7, 4, 1, 5, 2], // F3 C3 G3 D3 A2 E3 B2
};
const Map<String, List<int>> staffFlatSteps = {
  'treble': [4, 7, 3, 6, 2, 5, 1], // B4 E5 A4 D5 G4 C5 F4
  'bass': [2, 5, 1, 4, 0, 3, -1], // B2 E3 A2 D3 G2 C3 F2
};

/// Five lines, a hand-drawn clef (the contours of the piano lessons), the
/// key signature and whole notes with ledger lines.
class DrillStaffPainter extends CustomPainter {
  DrillStaffPainter({required this.staff, required this.palette});

  final DrillStaff staff;
  final OstinatoPalette palette;

  /// Steps shown: three ledger lines below and above the staff.
  static const int _lowStep = -7, _highStep = 15;

  @override
  void paint(Canvas canvas, Size size) {
    final h = size.height / (_highStep - _lowStep + 2); // half line spacing
    double y(int step) => size.height - (step - _lowStep + 1) * h;
    final ink = Paint()
      ..color = palette.ink
      ..strokeWidth = 1.2;
    final left = 8.0, right = size.width - 8;
    for (var step = 0; step <= 8; step += 2) {
      canvas.drawLine(Offset(left, y(step)), Offset(right, y(step)), ink);
    }
    // Clef contours are drawn for a 10-px line spacing; scale to ours.
    canvas.save();
    canvas.translate(left - 12 * (h / 5), y(0));
    canvas.scale(h / 5);
    paintStaffClef(canvas, palette.ink, treble: staff.clef == 'treble');
    canvas.restore();

    var x = left + 14 * h;
    final sig = staff.keySignature;
    final steps = (sig >= 0 ? staffSharpSteps : staffFlatSteps)[staff.clef]!;
    for (var i = 0; i < sig.abs(); i++) {
      if (sig > 0) {
        paintStaffSharp(canvas, palette.ink, Offset(x, y(steps[i])), h);
      } else {
        paintStaffFlat(canvas, palette.ink, Offset(x, y(steps[i])), h);
      }
      x += 2.2 * h;
    }

    final mark = Paint()..color = palette.primary.withValues(alpha: 0.18);
    final markEdge = Paint()
      ..color = palette.primary
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.35 * h;
    void highlight(Rect r) {
      canvas.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(h)), mark);
      canvas.drawRRect(
        RRect.fromRectAndRadius(r, Radius.circular(h)),
        markEdge,
      );
    }

    if (staff.timeSignature case final ts?) {
      final [top, bottom] = ts.split('/');
      final digitSize = 4.2 * h;
      final style = TextStyle(
        fontFamily: 'Hanken Grotesk',
        color: palette.ink,
        fontSize: digitSize, // boyut-yok: porteye göre ölçekli glif
        fontWeight: FontWeight.w700,
        height: 1,
      );
      final cx = x + 2.5 * h;
      for (final (digit, step) in [(top, 6), (bottom, 2)]) {
        final tp = TextPainter(
          text: TextSpan(text: digit, style: style),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(cx - tp.width / 2, y(step) - tp.height / 2));
      }
      if (staff.highlight == 'time_signature_4_4') {
        highlight(Rect.fromLTRB(cx - 2.2 * h, y(9), cx + 2.2 * h, y(-1)));
      }
      x += 5 * h;
    }

    final notes = staff.notes;
    final barEnd = right - 1.5 * h;
    if (staff.bars > 0) {
      // Bar lines split the space after the clef evenly; the last one is a
      // double bar when the piece ends.
      final barW = (barEnd - x - 2 * h) / staff.bars;
      for (var b = 1; b <= staff.bars; b++) {
        final bx = x + 2 * h + barW * b;
        final last = b == staff.bars;
        if (last && staff.sign != null) {
          _paintSigns(canvas, x + 1.5 * h, bx, h, y, ink, highlight);
        } else if (last && staff.doubleBarEnd) {
          canvas.drawLine(
            Offset(bx - 1.1 * h, y(8)),
            Offset(bx - 1.1 * h, y(0)),
            ink,
          );
          canvas.drawLine(
            Offset(bx, y(8)),
            Offset(bx, y(0)),
            Paint()
              ..color = palette.ink
              ..strokeWidth = 0.8 * h,
          );
          if (staff.highlight == 'double_bar_line') {
            highlight(Rect.fromLTRB(bx - 2.2 * h, y(9), bx + 1.2 * h, y(-1)));
          }
        } else {
          canvas.drawLine(Offset(bx, y(8)), Offset(bx, y(0)), ink);
          if (staff.highlight == 'bar_line' || staff.sign == 'bar_line') {
            highlight(Rect.fromLTRB(bx - 1.2 * h, y(9), bx + 1.2 * h, y(-1)));
          }
        }
      }
    }
    if (notes.isEmpty) return;
    final start = x + 4 * h;
    final gap = notes.length == 1
        ? 0.0
        : ((staff.bars > 0 ? barEnd : right - 4 * h) - start) / notes.length;
    final barsStart = x + 2 * h;
    final barSpan = staff.bars > 0 ? (barEnd - barsStart) / staff.bars : 0.0;
    final perBar = staff.bars > 0 && notes.length % staff.bars == 0
        ? notes.length ~/ staff.bars
        : 0;
    // Heads shrink to fit many notes (a 16-note line on a phone).
    final headW = gap == 0 ? 3.2 * h : (gap * 0.8).clamp(1.6 * h, 3.2 * h);
    final headH = headW * 0.62;
    for (var i = 0; i < notes.length; i++) {
      final nx = perBar > 0
          // Notes sit inside their own bar, evenly.
          ? barsStart +
                barSpan * (i ~/ perBar) +
                barSpan * ((i % perBar) + 0.5) / perBar
          : notes.length == 1
          ? (start + right) / 2
          : start + gap * (i + 0.5);
      final step = drillStaffStep(notes[i], staff.clef);
      for (var l = -2; l >= step; l -= 2) {
        canvas.drawLine(
          Offset(nx - 2.4 * h, y(l)),
          Offset(nx + 2.4 * h, y(l)),
          ink,
        );
      }
      for (var l = 10; l <= step; l += 2) {
        canvas.drawLine(
          Offset(nx - 2.4 * h, y(l)),
          Offset(nx + 2.4 * h, y(l)),
          ink,
        );
      }
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(nx, y(step)),
          width: headW,
          height: headH,
        ),
        Paint()
          ..color = palette.ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.55 * h,
      );
    }
  }

  /// The lines at both ends of a line with [DrillStaff.sign]: two thin lines, a
  /// thin and a thick one, or a pair of repeat signs.
  void _paintSigns(
    Canvas canvas,
    double start,
    double end,
    double h,
    double Function(int step) y,
    Paint ink,
    void Function(Rect) highlight,
  ) {
    final sign = staff.sign;
    final thickInk = Paint()
      ..color = palette.ink
      ..strokeWidth = 0.8 * h;
    void line(double x, Paint paint) =>
        canvas.drawLine(Offset(x, y(8)), Offset(x, y(0)), paint);
    void dots(double x) {
      for (final step in const [3, 5]) {
        canvas.drawCircle(Offset(x, y(step)), 0.42 * h, thickInk);
      }
    }

    void box(double from, double to) =>
        highlight(Rect.fromLTRB(from, y(9), to, y(-1)));
    if (sign == 'repeat_start' || sign == 'repeat_end') {
      line(start, thickInk);
      line(start + 1.1 * h, ink);
      dots(start + 2.2 * h);
      dots(end - 2.2 * h);
    }
    line(end - 1.1 * h, ink);
    line(end, sign == 'double_bar_line' ? ink : thickInk);
    switch (sign) {
      case 'repeat_start':
        box(start - 1.2 * h, start + 3.3 * h);
      case 'repeat_end':
        box(end - 3.3 * h, end + 1.2 * h);
      case 'double_bar_line' || 'final_bar_line':
        box(end - 2.2 * h, end + 1.2 * h);
    }
  }

  @override
  bool shouldRepaint(DrillStaffPainter old) =>
      old.staff != staff || old.palette != palette;
}

/// Origin: x of the staff's left edge minus 12, y of the bottom line,
/// line spacing 10 (as in `piano_notation.dart`).
void paintStaffClef(Canvas c, Color ink, {required bool treble}) {
  final stroke = Paint()
    ..color = ink
    ..style = PaintingStyle.stroke;
  if (treble) {
    const y = -10.0;
    c.drawPath(
      Path()
        ..moveTo(31, y + 28)
        ..cubicTo(47, y + 39, 48, y + 17, 38, y - 8)
        ..cubicTo(19, y - 44, 31, y - 61, 38, y - 43)
        ..cubicTo(48, y - 25, 12, y - 17, 20, y + 2)
        ..cubicTo(25, y + 16, 49, y + 13, 48, y - 1)
        ..cubicTo(46, y - 16, 27, y - 12, 29, y - 2)
        ..cubicTo(30, y + 4, 37, y + 4, 39, y),
      stroke..strokeWidth = 2.2,
    );
  } else {
    const y = -30.0;
    c.drawPath(
      Path()
        ..moveTo(22, y + 1)
        ..cubicTo(18, y - 12, 43, y - 13, 41, y + 2)
        ..cubicTo(39, y + 14, 26, y + 21, 20, y + 23),
      stroke..strokeWidth = 2.3,
    );
    final dot = Paint()..color = ink;
    c.drawCircle(const Offset(24, y), 3, dot);
    c.drawCircle(const Offset(48, y - 5), 2, dot);
    c.drawCircle(const Offset(48, y + 5), 2, dot);
  }
}

/// A sharp centred on [at]; [h] is half a line space.
void paintStaffSharp(Canvas c, Color ink, Offset at, double h) {
  final p = Paint()
    ..color = ink
    ..strokeWidth = 0.35 * h;
  for (final dx in [-0.45 * h, 0.45 * h]) {
    c.drawLine(at + Offset(dx, -1.6 * h), at + Offset(dx, 1.6 * h), p);
  }
  final thick = Paint()
    ..color = ink
    ..strokeWidth = 0.55 * h;
  for (final dy in [-0.55 * h, 0.55 * h]) {
    c.drawLine(
      at + Offset(-0.9 * h, dy + 0.25 * h),
      at + Offset(0.9 * h, dy - 0.25 * h),
      thick,
    );
  }
}

/// A flat whose bowl is centred on [at]; [h] is half a line space.
void paintStaffFlat(Canvas c, Color ink, Offset at, double h) {
  final p = Paint()
    ..color = ink
    ..strokeWidth = 0.35 * h
    ..style = PaintingStyle.stroke;
  c.drawLine(
    at + Offset(-0.5 * h, -2.4 * h),
    at + Offset(-0.5 * h, 0.9 * h),
    p,
  );
  c.drawPath(
    Path()
      ..moveTo(at.dx - 0.5 * h, at.dy - 0.1 * h)
      ..cubicTo(
        at.dx + 0.9 * h,
        at.dy - 1.0 * h,
        at.dx + 1.2 * h,
        at.dy + 0.2 * h,
        at.dx - 0.5 * h,
        at.dy + 0.9 * h,
      ),
    p,
  );
}
