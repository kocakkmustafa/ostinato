import 'package:flutter/material.dart';

import '../app_theme.dart';

/// K8 fretting-hand diagram: a palm with the thumb and four fingers, one
/// finger filled with the primary colour and dotted (the mark reads without
/// colour too). No numbers are drawn: the number is the question.
///
/// It is a left hand as its owner sees it, thumb on the right; [mirrored]
/// makes it the right hand.
class DrillHandPainter extends CustomPainter {
  DrillHandPainter({
    required this.marked,
    required this.palette,
    this.mirrored = false,
  });

  /// 0 thumb, 1 index … 4 little.
  final int marked;
  final bool mirrored;
  final OstinatoPalette palette;

  // Finger centre x (share of width) and length (share of height), index to
  // little; the thumb sits on the right, as a left hand seen from its back.
  static const _x = [0.62, 0.48, 0.34, 0.22];
  static const _len = [0.50, 0.56, 0.52, 0.40];

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    canvas.save();
    if (mirrored) {
      canvas
        ..translate(w, 0)
        ..scale(-1, 1);
    }
    final fill = Paint()..color = palette.controlSurface;
    final edge = Paint()
      ..color = palette.outline
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final mark = Paint()..color = palette.primary;
    final fingerW = w * 0.11;
    final fingerRadius = fingerW / 2;
    final palmRadius = w * 0.08;
    final fingerTip = Radius.circular(fingerRadius);
    final palmTop = h * 0.52;

    // The thumb goes first so the palm covers its base; it leans out to
    // the right from the lower palm.
    final thumbBase = Offset(w * 0.64, h * 0.86);
    final thumb = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        thumbBase.dx - fingerW / 2,
        thumbBase.dy - h * 0.40,
        fingerW,
        h * 0.40,
      ),
      fingerTip,
    );
    canvas
      ..save()
      ..translate(thumbBase.dx, thumbBase.dy)
      ..rotate(0.75)
      ..translate(-thumbBase.dx, -thumbBase.dy)
      ..drawRRect(thumb, marked == 0 ? mark : fill)
      ..drawRRect(thumb, edge);
    if (marked == 0) {
      canvas.drawCircle(
        Offset(thumbBase.dx, thumb.top + fingerW * 0.7),
        fingerW * 0.22,
        Paint()..color = palette.onPrimary,
      );
    }
    canvas.restore();

    final palm = RRect.fromRectAndRadius(
      Rect.fromLTRB(w * 0.15, palmTop, w * 0.70, h * 0.96),
      Radius.circular(palmRadius),
    );
    canvas
      ..drawRRect(palm, fill)
      ..drawRRect(palm, edge);

    for (var i = 0; i < 4; i++) {
      final top = palmTop - h * _len[i] + h * 0.08;
      final r = RRect.fromRectAndRadius(
        Rect.fromLTWH(w * _x[i] - fingerW / 2, top, fingerW, palmTop - top + 8),
        fingerTip,
      );
      final isMarked = marked == i + 1;
      canvas
        ..drawRRect(r, isMarked ? mark : fill)
        ..drawRRect(r, edge);
      if (isMarked) {
        canvas.drawCircle(
          Offset(w * _x[i], top + fingerW * 0.7),
          fingerW * 0.22,
          Paint()..color = palette.onPrimary,
        );
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(DrillHandPainter old) =>
      old.marked != marked ||
      old.mirrored != mirrored ||
      old.palette != palette;
}
