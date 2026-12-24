import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app_theme.dart';
import '../design/ostinato_tokens.dart';
import '../drill/drill_generator.dart';
import '../drill/drill_staff.dart';
import '../practice/loop/practice_score.dart';

/// The major keys that module s3-m13 reads on the treble staff.
enum VoiceStaffKey {
  c(-2, 0),
  g(2, 1),
  f(1, -1);

  const VoiceStaffKey(this.home, this.signature);

  /// The staff step of do; 0 is the bottom line.
  final int home;

  /// Sharps, or flats below zero.
  final int signature;

  int step(PracticeEvent e) => home + e.degree! - 1 + 7 * e.degreeOctave;
}

/// `♭3`, `5,`: the number of a note.
String voiceDegree(PracticeEvent e) => [
  if (e.degreeShift < 0) '♭' * -e.degreeShift,
  if (e.degreeShift > 0) '♯' * e.degreeShift,
  '${e.degree}',
  if (e.degreeOctave > 0) "'" * e.degreeOctave,
  if (e.degreeOctave < 0) ',' * -e.degreeOctave,
].join();

/// The written line on a treble staff, two bars in a row (O2-158). It is read
/// in degrees: the voice sings it in its own key.
class VoiceStaff extends StatelessWidget {
  const VoiceStaff({
    super.key,
    required this.score,
    required this.staffKey,
    required this.label,
  });

  final PracticeScore score;
  final VoiceStaffKey staffKey;
  final String label;

  static const int barsInRow = 2;

  @override
  Widget build(BuildContext context) {
    final p = OstinatoPalette.of(context);
    final bars = (score.totalBeats / score.beatsPerBar).ceil();
    return Semantics(
      label: label,
      value: [for (final e in score.events) voiceDegree(e)].join(' '),
      child: Column(
        children: [
          for (var from = 0; from < bars; from += barsInRow)
            SizedBox(
              height: OstinatoSize.gauge,
              width: double.infinity,
              child: CustomPaint(
                painter: _StaffPainter(
                  score: score,
                  staffKey: staffKey,
                  from: from,
                  last: from + barsInRow >= bars,
                  palette: p,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

final class _StaffPainter extends CustomPainter {
  _StaffPainter({
    required this.score,
    required this.staffKey,
    required this.from,
    required this.last,
    required this.palette,
  });

  final PracticeScore score;
  final VoiceStaffKey staffKey;

  /// The first bar of this row, and whether it is the last row.
  final int from;
  final bool last;
  final OstinatoPalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    final per = score.beatsPerBar;
    // Lines, clef, signature and time signature are those of the drills.
    DrillStaffPainter(
      staff: DrillStaff(
        clef: 'treble',
        notes: const [],
        keySignature: staffKey.signature,
        timeSignature: from == 0 ? '$per/4' : null,
      ),
      palette: palette,
    ).paint(canvas, size);
    final h = size.height / 24;
    double y(num step) => size.height - (step + 8) * h;
    final left =
        8 +
        16 * h +
        2.2 * h * staffKey.signature.abs() +
        (from == 0 ? 5 * h : 0);
    final right = size.width - 8;
    final barW = (right - left) / VoiceStaff.barsInRow;
    final ink = Paint()
      ..color = palette.ink
      ..strokeWidth = .35 * h
      ..strokeCap = StrokeCap.round;
    for (var b = 1; b <= VoiceStaff.barsInRow; b++) {
      final x = left + barW * b;
      canvas.drawLine(Offset(x, y(0)), Offset(x, y(8)), ink);
      if (last && b == VoiceStaff.barsInRow) {
        canvas.drawLine(Offset(x - h, y(0)), Offset(x - h, y(8)), ink);
      }
    }
    // The first note of a bar keeps clear of the bar line.
    double x(double beat) {
      final bar = (beat / per + 1e-6).floor();
      return left +
          (bar - from) * barW +
          3 * h +
          (beat / per - bar) * (barW - 3 * h);
    }

    var at = from * per.toDouble();
    final end = (from + VoiceStaff.barsInRow) * per.toDouble();
    void restsUntil(double to) {
      while (at < to - 1e-6) {
        final barEnd = ((at / per + 1e-6).floor() + 1) * per;
        final free = math.min(to, barEnd.toDouble()) - at;
        final value = const [
          4.0,
          2.0,
          1.0,
          .5,
        ].firstWhere((v) => v <= free + 1e-6, orElse: () => free);
        _rest(canvas, value, Offset(x(at + (value - .5) / 2), y(4)), h, ink);
        at += value;
      }
    }

    final head = (barW / 9).clamp(1.8 * h, 2.6 * h);
    for (final e in score.events) {
      if (e.startBeat < at - 1e-6 || e.startBeat >= end - 1e-6) continue;
      restsUntil(e.startBeat);
      at = e.endBeat;
      _note(canvas, e, Offset(x(e.startBeat), y(staffKey.step(e))), head, h);
    }
    restsUntil(math.min(end, score.totalBeats));
  }

  void _note(Canvas canvas, PracticeEvent e, Offset o, double head, double h) {
    final step = staffKey.step(e);
    final value = e.durationBeats;
    final ink = Paint()
      ..color = palette.ink
      ..strokeWidth = .35 * h;
    for (var l = -2; l >= step; l -= 2) {
      final ly = o.dy + (step - l) * h;
      canvas.drawLine(Offset(o.dx - head, ly), Offset(o.dx + head, ly), ink);
    }
    canvas.drawOval(
      Rect.fromCenter(center: o, width: head, height: head * .7),
      Paint()
        ..color = palette.ink
        ..style = value >= 2 ? PaintingStyle.stroke : PaintingStyle.fill
        ..strokeWidth = .5 * h,
    );
    if (value < 4) {
      final up = step < 4;
      final sx = o.dx + (up ? head / 2 : -head / 2);
      final top = o.dy + (up ? -6.5 : 6.5) * h;
      canvas.drawLine(Offset(sx, o.dy), Offset(sx, top), ink);
      if (value < 1) {
        canvas.drawLine(
          Offset(sx, top),
          Offset(sx + 1.6 * h, top + (up ? 2.4 : -2.4) * h),
          Paint()
            ..color = palette.ink
            ..strokeWidth = .6 * h,
        );
      }
    }
    if (const [.75, 1.5, 3.0].contains(value)) {
      // On a line the dot moves into the space above it.
      canvas.drawCircle(
        o + Offset(head * .5 + h, step.isEven ? -h : 0),
        .4 * h,
        Paint()..color = palette.ink,
      );
    }
  }

  void _rest(Canvas canvas, double value, Offset at, double h, Paint ink) {
    final fill = Paint()..color = palette.ink;
    if (value >= 2) {
      // The whole rest hangs under its line, the half rest lies on one.
      final top = value >= 4 ? -2 * h : -h;
      canvas.drawRect(
        Rect.fromLTWH(at.dx - 1.2 * h, at.dy + top, 2.4 * h, h),
        fill,
      );
    } else if (value >= 1) {
      canvas.drawPath(
        Path()
          ..moveTo(at.dx - .5 * h, at.dy - 3 * h)
          ..lineTo(at.dx + .7 * h, at.dy - 1.4 * h)
          ..lineTo(at.dx - .5 * h, at.dy)
          ..lineTo(at.dx + .8 * h, at.dy + 1.6 * h)
          ..quadraticBezierTo(
            at.dx - 1.2 * h,
            at.dy + 1.2 * h,
            at.dx + .1 * h,
            at.dy + 3 * h,
          ),
        Paint()
          ..color = palette.ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = .6 * h,
      );
    } else {
      canvas
        ..drawCircle(at + Offset(-.6 * h, -h), .5 * h, fill)
        ..drawLine(at + Offset(-.6 * h, -.7 * h), at + Offset(.8 * h, -h), ink)
        ..drawLine(at + Offset(.8 * h, -h), at + Offset(-.1 * h, 2 * h), ink);
    }
  }

  @override
  bool shouldRepaint(_StaffPainter old) =>
      old.score != score || old.staffKey != staffKey || old.palette != palette;
}
