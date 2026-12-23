import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app_locale.dart';
import '../app_theme.dart';
import '../design/ostinato_tokens.dart';
import '../drill/drill_generator.dart' show DrillStaff;
import '../drill/drill_staff.dart';
import '../ui_copy.dart';
import 'piano_copy.dart';
import 'piano_notation.dart';
import 'piano_task.dart' show beatsText;

/// O2-166: a made line on the staff of the hand that plays it, both staves when
/// the hands take turns. A screen reader gets the names of the notes, bar by
/// bar.
class PianoStaff extends StatelessWidget {
  const PianoStaff({
    super.key,
    required this.notation,
    this.bar,
    this.leftHidden = false,
  });

  final PianoNotation notation;

  /// The left hand is not shown and not spoken: it is the question.
  final bool leftHidden;

  /// The bar that sounds now. Then only its row and the next one are shown, so
  /// that nobody has to scroll with both hands on the keys.
  final int? bar;

  @override
  Widget build(BuildContext context) {
    final palette = OstinatoPalette.of(context);
    // Larger text draws larger notes.
    final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    final height = OstinatoSize.staff * scale.clamp(1.0, 1.6);
    final hands = [
      for (final left in [false, true])
        if (notation.plays(left: left) && !(left && leftHidden)) left,
    ];
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth / height;
        final perRow = wide >= 6
            ? 4
            : wide >= 2.7
            ? 2
            : 1;
        final count = notation.bars.length;
        final rows = [
          for (var from = 0; from < count; from += perRow)
            (from: from, to: math.min(count, from + perRow)),
        ];
        final now = bar;
        final first = now == null ? 0 : (now ~/ perRow).clamp(0, rows.length);
        final shown = now == null
            ? rows
            : rows.skip(math.min(first, rows.length - 1)).take(2);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final row in shown)
              Padding(
                padding: const EdgeInsets.only(top: OstinatoSpace.sm),
                child: Semantics(
                  label: [
                    for (var b = row.from; b < row.to; b++) _spoken(context, b),
                  ].join(' '),
                  // Music runs from left to right in every language.
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: Column(
                      children: [
                        for (final left in hands)
                          SizedBox(
                            key: Key(
                              'piano-staff-${left ? 'left' : 'right'}-${row.from}',
                            ),
                            height: height,
                            width: double.infinity,
                            child: CustomPaint(
                              painter: PianoStaffPainter(
                                notation: notation,
                                left: left,
                                from: row.from,
                                to: row.to,
                                perRow: perRow,
                                now: now,
                                palette: palette,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  /// `Bar 1. C7. Right hand: C4, E4, beats: 2, rest`.
  String _spoken(BuildContext context, int b) {
    String t(UiCopy copy, [Map<String, Object?> values = const {}]) =>
        uiText(context, copy, values: values);
    final chord = notation.chordOf(b);
    final parts = <String>[];
    bool? hand;
    for (final n in notation.bars[b]) {
      if (n.left && leftHidden) continue;
      final beats = beatsText(n.eighths / 2);
      final length = beats == '1'
          ? ''
          : ', ${t(PianoCopy.spokenBeats, {'v0': beats})}';
      if (n.isRest) {
        parts.add('${t(PianoCopy.spokenRest)}$length');
        continue;
      }
      final who = n.left != hand
          ? '${t(n.left ? PianoCopy.leftHand : PianoCopy.rightHand)}: '
          : '';
      hand = n.left;
      final touch = [
        if (n.staccato) ', ${t(PianoCopy.spokenStaccato)}',
        if (n.accent) ', ${t(PianoCopy.spokenAccent)}',
      ].join();
      parts.add('$who${musicPitch(context, n.name)}$length$touch');
    }
    return '${pianoBarName(context, b, notation: notation)}. '
        '${chord.isEmpty ? '' : '$chord. '}${parts.join(', ')}.';
  }
}

/// `Bar 1`, or `Pickup` for the bar before it. [index] counts from 0.
String pianoBarName(
  BuildContext context,
  int index, {
  PianoNotation? notation,
}) {
  final pickup = notation?.hasPickup ?? false;
  return pickup && index == 0
      ? uiText(context, PianoCopy.pickup)
      : uiText(
          context,
          PianoCopy.bar,
          values: {'v0': pickup ? index : index + 1},
        );
}

/// One hand's staff of one row. Lines, clef and signatures are those of the
/// drills ([DrillStaffPainter]).
class PianoStaffPainter extends CustomPainter {
  const PianoStaffPainter({
    required this.notation,
    required this.left,
    required this.from,
    required this.to,
    required this.perRow,
    required this.now,
    required this.palette,
  });

  final PianoNotation notation;
  final bool left;
  final int from, to, perRow;
  final int? now;
  final OstinatoPalette palette;

  static const _lowStep = -7, _highStep = 15;
  String get _clef => left ? 'bass' : 'treble';

  @override
  void paint(Canvas canvas, Size size) {
    final per = notation.beatsPerBar * 2;
    DrillStaffPainter(
      staff: DrillStaff(
        clef: _clef,
        notes: const [],
        keySignature: notation.fifths,
        timeSignature: from == 0 ? '${notation.beatsPerBar}/4' : null,
      ),
      palette: palette,
    ).paint(canvas, size);
    final h = size.height / (_highStep - _lowStep + 2);
    double y(num step) => size.height - (step - _lowStep + 1) * h;
    // Every row leaves the room of the first one, so the bars stand in columns.
    final start = 8 + 20 * h + 2.2 * h * notation.fifths.abs();
    final barW = (size.width - 8 - start) / perRow;
    final ink = Paint()
      ..color = palette.ink
      ..strokeWidth = .35 * h
      ..strokeCap = StrokeCap.round;
    for (var b = from; b < to; b++) {
      final x0 = start + barW * (b - from);
      if (b == now) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTRB(x0, y(10), x0 + barW, y(-2)),
            Radius.circular(h),
          ),
          Paint()..color = palette.primary.withValues(alpha: .14),
        );
      }
      final end = x0 + barW;
      canvas.drawLine(Offset(end, y(0)), Offset(end, y(8)), ink);
      if (b == notation.bars.length - 1) {
        canvas.drawLine(Offset(end - h, y(0)), Offset(end - h, y(8)), ink);
      }
      if (!left && notation.chordOf(b).isNotEmpty) {
        _chord(canvas, notation.chordOf(b), Offset(x0 + h, y(14.5)), h);
      }
      // Never on the bar line itself.
      double x(num eighth) => x0 + 2.5 * h + eighth / per * (barW - 3 * h);
      final notes = notation.staff(b, left: left);
      final head = (barW / 9).clamp(1.8 * h, 2.6 * h);
      for (final (i, (:at, :note)) in notes.indexed) {
        if (note.isRest) {
          final whole = note.eighths == per;
          _rest(
            canvas,
            whole ? 8 : note.eighths,
            Offset(whole ? x0 + barW / 2 : x(at) + head / 2, y(4)),
            h,
            ink,
          );
          continue;
        }
        // Two eighths in one beat share a beam.
        final next = i + 1 < notes.length ? notes[i + 1] : null;
        final before = i > 0 ? notes[i - 1] : null;
        final pair =
            note.eighths == 1 &&
            at.isEven &&
            next != null &&
            !next.note.isRest &&
            next.note.eighths == 1;
        final second =
            note.eighths == 1 &&
            at.isOdd &&
            before != null &&
            !before.note.isRest &&
            before.note.eighths == 1;
        if (second) continue;
        if (pair) {
          _pair(canvas, note, next.note, x(at), x(at + 1), y, head, h, ink);
        } else {
          _note(canvas, note, x(at), y, head, h, ink);
        }
      }
    }
  }

  int _step(MadeNote n) =>
      drillStaffStep('${n.name[0]}${n.name[n.name.length - 1]}', _clef);

  void _head(
    Canvas canvas,
    MadeNote n,
    double x,
    double Function(num) y,
    double head,
    double h,
    Paint ink, {
    required bool up,
  }) {
    final step = _step(n);
    final o = Offset(x + head / 2, y(step));
    for (var l = -2; l >= step; l -= 2) {
      canvas.drawLine(
        Offset(o.dx - head, y(l)),
        Offset(o.dx + head, y(l)),
        ink,
      );
    }
    for (var l = 10; l <= step; l += 2) {
      canvas.drawLine(
        Offset(o.dx - head, y(l)),
        Offset(o.dx + head, y(l)),
        ink,
      );
    }
    canvas.drawOval(
      Rect.fromCenter(center: o, width: head, height: head * .7),
      Paint()
        ..color = palette.ink
        ..style = n.eighths >= 4 ? PaintingStyle.stroke : PaintingStyle.fill
        ..strokeWidth = .5 * h,
    );
    final fill = Paint()..color = palette.ink;
    if (n.eighths == 6) {
      // On a line the dot moves into the space above it.
      canvas.drawCircle(
        o + Offset(head * .5 + h, step.isEven ? -h : 0),
        .4 * h,
        fill,
      );
    }
    // Touch signs stand on the side of the head without a stem.
    var away = up ? 2.4 * h : -2.4 * h;
    if (n.staccato) {
      canvas.drawCircle(o + Offset(0, away), .45 * h, fill);
      away += up ? 2 * h : -2 * h;
    }
    if (n.accent) {
      canvas.drawPath(
        Path()
          ..moveTo(o.dx - 1.3 * h, o.dy + away - .8 * h)
          ..lineTo(o.dx + 1.3 * h, o.dy + away)
          ..lineTo(o.dx - 1.3 * h, o.dy + away + .8 * h),
        Paint()
          ..color = palette.ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = .4 * h,
      );
    }
  }

  void _note(
    Canvas canvas,
    MadeNote n,
    double x,
    double Function(num) y,
    double head,
    double h,
    Paint ink,
  ) {
    final step = _step(n);
    final up = step < 4;
    _head(canvas, n, x, y, head, h, ink, up: up);
    if (n.eighths == 8) return;
    final sx = up ? x + head : x;
    final top = y(step) + (up ? -6.5 : 6.5) * h;
    canvas.drawLine(Offset(sx, y(step)), Offset(sx, top), ink);
    if (n.eighths == 1) {
      canvas.drawLine(
        Offset(sx, top),
        Offset(sx + 1.6 * h, top + (up ? 2.4 : -2.4) * h),
        Paint()
          ..color = palette.ink
          ..strokeWidth = .6 * h,
      );
    }
  }

  void _pair(
    Canvas canvas,
    MadeNote a,
    MadeNote b,
    double xa,
    double xb,
    double Function(num) y,
    double head,
    double h,
    Paint ink,
  ) {
    final sa = _step(a), sb = _step(b);
    final up = sa + sb < 8;
    _head(canvas, a, xa, y, head, h, ink, up: up);
    _head(canvas, b, xb, y, head, h, ink, up: up);
    final beam = up
        ? y(math.max(sa, sb)) - 6.5 * h
        : y(math.min(sa, sb)) + 6.5 * h;
    final side = up ? head : 0.0;
    canvas
      ..drawLine(Offset(xa + side, y(sa)), Offset(xa + side, beam), ink)
      ..drawLine(Offset(xb + side, y(sb)), Offset(xb + side, beam), ink)
      ..drawLine(
        Offset(xa + side, beam),
        Offset(xb + side, beam),
        Paint()
          ..color = palette.ink
          ..strokeWidth = h,
      );
  }

  void _chord(Canvas canvas, String name, Offset at, double h) {
    final letterSize = 3.6 * h;
    (TextPainter(
      text: TextSpan(
        text: name,
        style: TextStyle(
          fontFamily: 'Hanken Grotesk',
          color: palette.ink,
          fontSize: letterSize, // boyut-yok: porteye göre ölçekli yazı
          fontWeight: FontWeight.w700,
          height: 1,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout()).paint(canvas, at);
  }

  void _rest(Canvas canvas, int eighths, Offset at, double h, Paint ink) {
    final fill = Paint()..color = palette.ink;
    if (eighths >= 4) {
      // The whole rest hangs under its line, the half rest lies on one.
      final top = eighths >= 8 ? -2 * h : -h;
      canvas.drawRect(
        Rect.fromLTWH(at.dx - 1.2 * h, at.dy + top, 2.4 * h, h),
        fill,
      );
    } else if (eighths >= 2) {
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
  bool shouldRepaint(PianoStaffPainter old) =>
      old.notation != notation ||
      old.now != now ||
      old.from != from ||
      old.to != to ||
      old.palette != palette;
}
