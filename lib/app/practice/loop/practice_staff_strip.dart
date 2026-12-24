import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app_locale.dart';
import '../../app_theme.dart';
import '../../design/ostinato_theme.dart';
import '../../design/ostinato_tokens.dart';
import '../../design/widgets.dart';
import '../../drill/drill_copy.dart';
import '../../drill/drill_staff.dart';
import '../../ui_copy.dart';
import 'practice_marks.dart';
import 'practice_score.dart';
import 'practice_staff.dart';
import 'practice_rhythm_copy.dart';
import 'practice_tab_strip.dart';
import 'practice_visual_theme.dart';

/// O2-143: the notation of a lesson that is read from a staff. The staff
/// stands above the TAB strip and shows the same notes at the same beats;
/// where the lesson hides the TAB, a button opens it. While nothing runs the
/// learner turns the bars, because these lessons are read before they are
/// played.
class PracticeStaffStrip extends StatefulWidget {
  const PracticeStaffStrip({
    super.key,
    required this.score,
    required this.bars,
    required this.displayBeat,
    this.entryBeat = 0,
    required this.moving,
    this.marks = const {},
    this.heldEvent,
    this.loop,
    this.showNoteNames = false,
    this.controls = true,
    this.cover,
  });

  final PracticeScore score;

  /// [engraveStaff] of [score].
  final List<StaffBar> bars;
  final double displayBeat;

  /// First beat the run plays: during the count-in this bar is shown, not the
  /// ones before it.
  final double entryBeat;

  /// A run is on (or paused): the line follows the click, not the learner.
  final bool moving;
  final Map<int, StripMark> marks;
  final int? heldEvent;
  final ({double start, double end})? loop;
  final bool showNoteNames;

  /// The row below the notes: turn the bars, show or hide the TAB.
  final bool controls;

  /// Drawn instead of the notes, in the same space (the help level hides
  /// them).
  final Widget? cover;

  @override
  State<PracticeStaffStrip> createState() => _PracticeStaffStripState();
}

class _PracticeStaffStripState extends State<PracticeStaffStrip> {
  late bool _tab = !widget.score.staff!.tabHidden;

  /// The bar the learner turned to; null = the start of the line or loop.
  int? _turnedTo;

  @override
  void didUpdateWidget(PracticeStaffStrip old) {
    super.didUpdateWidget(old);
    // A new loop or a new run opens at its own bar.
    if (old.loop != widget.loop || (widget.moving && !old.moving)) {
      _turnedTo = null;
    }
  }

  double get _beatsPerBar => widget.score.beatsPerBar.toDouble();

  int _barAt(double beat) =>
      (beat / _beatsPerBar).floor().clamp(0, widget.bars.length - 1);

  @override
  Widget build(BuildContext context) {
    final bar = widget.moving
        ? _barAt(math.max(widget.displayBeat, widget.entryBeat))
        : _turnedTo ?? _barAt(widget.loop?.start ?? 0);
    final beat = widget.moving ? widget.displayBeat : bar * _beatsPerBar;
    final cover = widget.cover;
    // Never lower than the plain strip: the "line is hidden" text needs it.
    final height = math.max(
      OstinatoSize.scoreStrip,
      OstinatoSize.staffStrip +
          (_tab ? OstinatoSpace.xs + OstinatoSize.scoreStrip : 0),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (cover != null)
          SizedBox(height: height, child: cover)
        else
          ConstrainedBox(
            // A preview takes the place of the cover without moving the page.
            constraints: BoxConstraints(
              minHeight: widget.controls ? 0 : height,
            ),
            child: LayoutBuilder(
              builder: (context, box) =>
                  _notes(context, box.maxWidth, bar, beat),
            ),
          ),
        if (widget.controls && cover == null) _controls(context, bar),
      ],
    );
  }

  Widget _notes(BuildContext context, double width, int bar, double beat) {
    final palette = OstinatoPalette.of(context);
    final layout = StaffLayout(
      width: width,
      bars: widget.bars,
      beatsPerBar: widget.score.beatsPerBar,
      moving: widget.moving,
    );
    final radius = BorderRadius.circular(OstinatoRadius.md);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: OstinatoSize.staffStrip,
          child: ClipRRect(
            borderRadius: radius,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Semantics(
                  container: true,
                  // With the TAB hidden the staff also says what comes next;
                  // otherwise the TAB strip below does.
                  label: widget.moving && !_tab
                      ? practiceNowLabel(
                          context,
                          score: widget.score,
                          displayBeat: beat,
                          marks: widget.marks,
                          guitar: false,
                        )
                      : staffBarLabel(context, widget.bars, bar),
                  child: ExcludeSemantics(
                    child: CustomPaint(
                      key: const Key('practice-staff'),
                      size: Size.infinite,
                      painter: PracticeStaffPainter(
                        bars: widget.bars,
                        layout: layout,
                        displayBeat: beat,
                        barNow: widget.bars[bar],
                        marks: widget.marks,
                        heldEvent: widget.heldEvent,
                        loop: widget.loop,
                        theme: PracticeVisualThemeScope.of(context),
                        bold: MediaQuery.boldTextOf(context),
                        ink: palette.notationInk,
                        paper: palette.notationPaper,
                        now: palette.guitar.ink,
                      ),
                    ),
                  ),
                ),
                if (!_tab) LastMarkRegion(marks: widget.marks),
              ],
            ),
          ),
        ),
        if (_tab) ...[
          const SizedBox(height: OstinatoSpace.xs),
          SizedBox(
            height: OstinatoSize.scoreStrip,
            child: ClipRRect(
              borderRadius: radius,
              child: PracticeTabStrip(
                score: widget.score,
                displayBeat: beat,
                marks: widget.marks,
                heldEvent: widget.heldEvent,
                loop: widget.loop,
                pixelsPerBeat: layout.pixelsPerBeat,
                nowFraction: layout.nowX / width,
                showNoteNames: widget.showNoteNames,
                reading: !widget.moving,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _controls(BuildContext context, int bar) {
    final palette = OstinatoPalette.of(context);
    final direction = Directionality.of(context);
    final last = widget.bars.length - 1;
    void turn(int to) => setState(() => _turnedTo = to);
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: OstinatoSpace.sm,
      children: [
        // Music runs left to right in every language, and so do its buttons.
        Directionality(
          textDirection: TextDirection.ltr,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              GlassIconButton(
                key: const Key('practice-staff-previous'),
                icon: '‹',
                semanticLabel: uiText(context, PracticeStaffCopy.previousBar),
                onTap: widget.moving || bar == 0 ? null : () => turn(bar - 1),
              ),
              Flexible(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: OstinatoSpace.xs,
                  ),
                  // Turning a bar is spoken; a run is not read out bar by bar.
                  child: Semantics(
                    liveRegion: !widget.moving,
                    child: Text(
                      uiText(
                        context,
                        PracticeStaffCopy.barOf,
                        values: {'v0': bar + 1, 'v1': last + 1},
                      ),
                      key: const Key('practice-staff-bar'),
                      textDirection: direction,
                      textAlign: TextAlign.center,
                      style: monoText(
                        size: OstinatoType.caption,
                        color: palette.textMuted,
                      ),
                    ),
                  ),
                ),
              ),
              GlassIconButton(
                key: const Key('practice-staff-next'),
                icon: '›',
                semanticLabel: uiText(context, PracticeStaffCopy.nextBar),
                onTap: widget.moving || bar == last
                    ? null
                    : () => turn(bar + 1),
              ),
            ],
          ),
        ),
        TextButton(
          key: const Key('practice-staff-tab-toggle'),
          onPressed: () => setState(() => _tab = !_tab),
          child: Text(
            uiText(
              context,
              _tab ? PracticeStaffCopy.hideTab : PracticeStaffCopy.showTab,
            ),
          ),
        ),
      ],
    );
  }
}

/// What a screen reader hears for one bar: its place, time and key signature,
/// then every note and rest with its length.
String staffBarLabel(BuildContext context, List<StaffBar> bars, int index) {
  final bar = bars[index];
  final parts = [
    uiText(
      context,
      PracticeStaffCopy.staffBar,
      values: {
        'v0': index + 1,
        'v1': bars.length,
        'v2': '${bar.meter.top}/${bar.meter.bottom}',
      },
    ),
    if (bar.sharps > 0)
      uiText(
        context,
        PracticeStaffCopy.keySharps,
        values: {
          'v0': [
            for (final letter in 'FCGDAEB'.split('').take(bar.sharps))
              localizedLetter(context, letter),
          ].join(', '),
        },
      ),
    [
      for (final s in bar.symbols)
        if (s.isRest)
          uiText(
            context,
            s.value == StaffValue.half
                ? DrillCopy.valueHalfRest
                : DrillCopy.valueQuarterRest,
          )
        else
          '${musicPitch(context, s.event!.pitchName!)} '
              '${uiText(context, _valueName(s.value))}',
    ].join(', '),
  ];
  return parts.join('. ');
}

/// `F`, or `F (Fa)` where the language names notes that way.
String localizedLetter(BuildContext context, String letter) =>
    musicPitch(context, '${letter}4').replaceAll('4', '');

UiCopy _valueName(StaffValue value) => switch (value) {
  StaffValue.whole => DrillCopy.valueWhole,
  StaffValue.dottedHalf => PracticeStaffCopy.dottedHalf,
  StaffValue.half => DrillCopy.valueHalf,
  StaffValue.dottedQuarter => DrillCopy.valueDottedQuarter,
  StaffValue.quarter => DrillCopy.valueQuarter,
  StaffValue.eighth => DrillCopy.valueEighth,
};

/// Where the staff and the TAB below it put a beat. One bar fits beside the
/// clef while the learner reads; during a run the line where notes are played
/// moves away from the clef, so that a judged note stays in sight.
final class StaffLayout {
  StaffLayout({
    required this.width,
    required List<StaffBar> bars,
    required int beatsPerBar,
    required this.moving,
  }) : header =
           half *
           (12.2 + 2.2 * bars.fold(0, (most, b) => math.max(most, b.sharps))) {
    final standing = header + 4.6 * half;
    nowX = moving ? header + _pastRoom : standing;
    pixelsPerBeat = ((width - standing) / beatsPerBar).clamp(36.0, 88.0);
  }

  /// Half a line space.
  static const double half = 6.2;
  static const double _pastRoom = 64;

  /// Lane under the staff for the shapes of the judged notes.
  static const double markLane = OstinatoSize.staffStrip - 21 * half;

  final double width;
  final bool moving;

  /// Clef, key and time signature: they stand still, the notes pass by.
  final double header;
  late final double nowX;
  late final double pixelsPerBeat;

  double xOf(double beat, double displayBeat) =>
      nowX + (beat - displayBeat) * pixelsPerBeat;

  /// Bottom line = step 0; three ledger lines fit below, the clef above.
  double yOf(num step) => (12.5 - step) * half;
}

/// Treble staff of a guitar line, written one octave above the sound. Never
/// mirrored: not for right-to-left languages and not for left-handed players.
class PracticeStaffPainter extends CustomPainter {
  PracticeStaffPainter({
    required this.bars,
    required this.layout,
    required this.displayBeat,
    required this.barNow,
    required this.marks,
    required this.heldEvent,
    required this.loop,
    required this.theme,
    required this.bold,
    required this.ink,
    required this.paper,
    required this.now,
  });

  final List<StaffBar> bars;
  final StaffLayout layout;
  final double displayBeat;

  /// Its key and time signature stand beside the clef.
  final StaffBar barNow;
  final Map<int, StripMark> marks;
  final int? heldEvent;
  final ({double start, double end})? loop;
  final PracticeVisualTheme theme;
  final bool bold;
  final Color ink, paper, now;

  static const double _h = StaffLayout.half;
  static const double _headWidth = 2.7 * _h, _headHeight = 1.9 * _h;

  double _x(double beat) => layout.xOf(beat, displayBeat);
  double _y(num step) => layout.yOf(step);

  Paint _line([double width = 1.2]) => Paint()
    ..color = ink
    ..strokeWidth = width;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = paper);
    final l = loop;
    if (l != null) {
      canvas.drawRect(
        Rect.fromLTRB(_x(l.start), 0, _x(l.end), size.height),
        Paint()..color = now.withValues(alpha: .07),
      );
    }
    _staffLines(canvas, size.width);
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(layout.header, 0, size.width, size.height));
    for (final bar in bars) {
      final next = bar.startBeat + bar.meter.top * 4 / bar.meter.bottom;
      // A bar that was turned over leaves nothing at the clef.
      if (!layout.moving && next <= displayBeat) continue;
      // The line and the signs in front of a bar take up to 12 half spaces.
      if (_x(next) < 0 || _x(bar.startBeat) > size.width + 12 * _h) continue;
      _barLine(canvas, bar);
      _bar(canvas, bar, size);
    }
    _endLine(canvas);
    canvas.restore();
    _header(canvas);
    canvas.drawLine(
      Offset(layout.nowX, 0),
      Offset(layout.nowX, size.height),
      Paint()
        ..color = now.withValues(alpha: .55)
        ..strokeWidth = 2.5,
    );
  }

  void _staffLines(Canvas canvas, double to) {
    for (var step = 0; step <= 8; step += 2) {
      canvas.drawLine(Offset(0, _y(step)), Offset(to, _y(step)), _line());
    }
  }

  /// Clef, key and time signature in force at the line where notes are played.
  void _header(Canvas canvas) {
    canvas.drawRect(
      Rect.fromLTRB(0, 0, layout.header, _y(-8)),
      Paint()..color = paper,
    );
    _staffLines(canvas, layout.header);
    canvas.save();
    // The clef contours are drawn for a line space of 10 (`drill_staff.dart`).
    canvas.translate(-11 * _h / 5, _y(0));
    canvas.scale(_h / 5);
    paintStaffClef(canvas, ink, treble: true);
    canvas.restore();
    _sharps(canvas, 8.6 * _h, barNow.sharps, 1);
    _meter(canvas, layout.header - 2 * _h, barNow.meter, 1);
  }

  void _sharps(Canvas canvas, double x, int count, double scale) {
    for (var i = 0; i < count; i++) {
      paintStaffSharp(
        canvas,
        ink,
        Offset(x + 2.2 * _h * scale * i, _y(staffSharpSteps['treble']![i])),
        _h * scale,
      );
    }
  }

  void _meter(
    Canvas canvas,
    double centre,
    ({int top, int bottom}) meter,
    double scale,
  ) {
    final digits = 4.4 * _h * scale;
    for (final (number, step) in [(meter.top, 6), (meter.bottom, 2)]) {
      final tp = TextPainter(
        text: TextSpan(
          text: '$number',
          style: TextStyle(
            fontFamily: 'Hanken Grotesk',
            color: ink,
            fontSize: digits, // boyut-yok: porteye göre ölçekli glif
            fontWeight: FontWeight.w700,
            height: 1,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(centre - tp.width / 2, _y(step) - tp.height / 2));
      tp.dispose();
    }
  }

  /// The line in front of [bar], left of its first note and that note's sign.
  /// Where key or time signature change, a double line and the new signs.
  void _barLine(Canvas canvas, StaffBar bar) {
    if (bar.index == 0) return;
    final before = bars[bar.index - 1];
    final first = _x(bar.startBeat);
    final gap =
        (bar.startBeat - before.symbols.last.startBeat) * layout.pixelsPerBeat;
    final signed = bar.symbols.first.accidental != null;
    final changed = before.sharps != bar.sharps || before.meter != bar.meter;
    // Once the bar is reached, the signs stand beside the clef.
    if (changed && bar.index > barNow.index) {
      // The signs take the room between the two notes, smaller if it is short.
      final newKey = before.sharps != bar.sharps;
      final wanted = newKey ? 2.2 * _h * bar.sharps : 3.6 * _h;
      // 2 behind it for its stem, 2.5 for the lines and the next note head.
      final room = gap - 4.5 * _h - (signed ? 2.6 * _h : 0);
      final scale = (room / wanted).clamp(.3, 1.0);
      final right = first - 1.7 * _h - (signed ? 2.6 * _h : 0);
      final left = right - wanted * scale;
      if (newKey) {
        _sharps(canvas, left + 1.1 * _h * scale, bar.sharps, scale);
      } else {
        _meter(canvas, (left + right) / 2, bar.meter, scale);
      }
      for (final x in [left - .2 * _h, left - .9 * _h]) {
        canvas.drawLine(Offset(x, _y(8)), Offset(x, _y(0)), _line());
      }
      return;
    }
    final x = first - (signed ? 4.2 * _h : math.min(2.6 * _h, gap / 2));
    canvas.drawLine(Offset(x, _y(8)), Offset(x, _y(0)), _line());
    if (changed) {
      final second = x - .7 * _h;
      canvas.drawLine(Offset(second, _y(8)), Offset(second, _y(0)), _line());
    }
  }

  void _endLine(Canvas canvas) {
    final last = bars.last;
    final x =
        _x(last.startBeat + last.meter.top * 4 / last.meter.bottom) - 1.5 * _h;
    canvas.drawLine(
      Offset(x - 1.1 * _h, _y(8)),
      Offset(x - 1.1 * _h, _y(0)),
      _line(),
    );
    canvas.drawLine(Offset(x, _y(8)), Offset(x, _y(0)), _line(.8 * _h));
  }

  void _bar(Canvas canvas, StaffBar bar, Size size) {
    final beamed = {for (final g in bar.beams) ...g};
    for (var i = 0; i < bar.symbols.length; i++) {
      final s = bar.symbols[i];
      final x = _x(s.startBeat);
      if (s.isRest) {
        _rest(canvas, x, s.value);
        continue;
      }
      _head(canvas, x, s);
      if (s.value.stemmed && !beamed.contains(i)) {
        final up = s.step! < 4;
        final end = _stemEnd(s.step!, up);
        _stem(canvas, x, s.step!, end, up);
        if (s.value == StaffValue.eighth) _flag(canvas, x, end, up);
      }
      final mark = marks[s.event!.index]?.mark;
      if (mark == null || mark == PracticeMark.pending) continue;
      final style = theme.style(mark);
      paintPracticeMark(
        canvas,
        Offset(x, size.height - StaffLayout.markLane / 2),
        StaffLayout.markLane * .36,
        style,
        mark == PracticeMark.correct ? style.symbol : '',
        paper: paper,
        bold: bold,
      );
    }
    for (final group in bar.beams) {
      _beam(canvas, [for (final i in group) bar.symbols[i]]);
    }
  }

  void _head(Canvas canvas, double x, StaffSymbol s) {
    final step = s.step!;
    for (var l = -2; l >= step; l -= 2) {
      _ledger(canvas, x, l);
    }
    for (var l = 10; l <= step; l += 2) {
      _ledger(canvas, x, l);
    }
    final at = Offset(x, _y(step));
    final sign = Offset(x - 2.8 * _h, at.dy);
    switch (s.accidental) {
      case StaffAccidental.sharp:
        paintStaffSharp(canvas, ink, sign, _h);
      case StaffAccidental.flat:
        paintStaffFlat(canvas, ink, sign, _h);
      case StaffAccidental.natural:
        _natural(canvas, sign);
      case null:
        break;
    }
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.rotate(-.3);
    final head = Rect.fromCenter(
      center: Offset.zero,
      width: _headWidth,
      height: _headHeight,
    );
    final color = s.event!.index == heldEvent ? now : ink;
    canvas.drawOval(
      s.value.hollow ? head.deflate(.25 * _h) : head,
      Paint()
        ..color = color
        ..style = s.value.hollow ? PaintingStyle.stroke : PaintingStyle.fill
        ..strokeWidth = .5 * _h,
    );
    canvas.restore();
    if (s.value.dotted) {
      // On a line the dot moves up into the space.
      final dot = Offset(x + 2.2 * _h, _y(step.isEven ? step + 1 : step));
      canvas.drawCircle(dot, .42 * _h, Paint()..color = ink);
    }
  }

  void _ledger(Canvas canvas, double x, int step) => canvas.drawLine(
    Offset(x - 2.1 * _h, _y(step)),
    Offset(x + 2.1 * _h, _y(step)),
    _line(),
  );

  /// Seven steps long; from far below the staff up to the middle line.
  double _stemEnd(int step, bool up) =>
      up ? math.max(step + 7, 4) : math.min(step - 7, 4);

  double _stemX(double x, bool up) => x + (up ? 1.22 : -1.22) * _h;

  void _stem(Canvas canvas, double x, int step, double end, bool up) {
    final sx = _stemX(x, up);
    canvas.drawLine(
      Offset(sx, _y(step + (up ? .3 : -.3))),
      Offset(sx, _y(end)),
      _line(1.5),
    );
  }

  void _flag(Canvas canvas, double x, double end, bool up) {
    final at = Offset(_stemX(x, up), _y(end));
    final d = up ? _h : -_h;
    canvas.drawPath(
      Path()
        ..moveTo(at.dx, at.dy)
        ..cubicTo(
          at.dx + .3 * _h,
          at.dy + 1.6 * d,
          at.dx + 2.4 * _h,
          at.dy + 2 * d,
          at.dx + 1.5 * _h,
          at.dy + 4.4 * d,
        )
        ..cubicTo(
          at.dx + 1.7 * _h,
          at.dy + 2.8 * d,
          at.dx + .8 * _h,
          at.dy + 2.2 * d,
          at.dx,
          at.dy + 1.5 * d,
        )
        ..close(),
      Paint()..color = ink,
    );
  }

  void _beam(Canvas canvas, List<StaffSymbol> notes) {
    final steps = [for (final n in notes) n.step!];
    final low = steps.reduce(math.min), high = steps.reduce(math.max);
    // The note farthest from the middle line decides.
    final up = 4 - low > high - 4;
    final end = up ? _stemEnd(high, true) : _stemEnd(low, false);
    for (final n in notes) {
      _stem(canvas, _x(n.startBeat), n.step!, end, up);
    }
    final left = _stemX(_x(notes.first.startBeat), up);
    final right = _stemX(_x(notes.last.startBeat), up);
    final y = _y(end), thick = up ? _h : -_h;
    canvas.drawRect(
      Rect.fromPoints(Offset(left - .7, y), Offset(right + .7, y + thick)),
      Paint()..color = ink,
    );
  }

  void _rest(Canvas canvas, double x, StaffValue value) {
    if (value == StaffValue.half) {
      // Sits on the middle line.
      canvas.drawRect(
        Rect.fromLTRB(x - 1.3 * _h, _y(5), x + 1.3 * _h, _y(4)),
        Paint()..color = ink,
      );
      return;
    }
    final y = _y(4);
    Offset p(double dx, double dy) => Offset(x + dx * _h, y + dy * _h);
    final path = Path()..moveTo(p(-.5, -3).dx, p(-.5, -3).dy);
    for (final o in [p(.7, -1.4), p(-.5, 0), p(.8, 1.5)]) {
      path.lineTo(o.dx, o.dy);
    }
    final a = p(-1.3, .8), b = p(-.8, 2.2), c = p(.2, 3);
    path.cubicTo(a.dx, a.dy, b.dx, b.dy, c.dx, c.dy);
    canvas.drawPath(
      path,
      Paint()
        ..color = ink
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = .5 * _h,
    );
  }

  void _natural(Canvas canvas, Offset at) {
    final thin = _line(.35 * _h), thick = _line(.55 * _h);
    canvas.drawLine(
      at + const Offset(-.6 * _h, -2.4 * _h),
      at + const Offset(-.6 * _h, 1 * _h),
      thin,
    );
    canvas.drawLine(
      at + const Offset(.6 * _h, -1 * _h),
      at + const Offset(.6 * _h, 2.4 * _h),
      thin,
    );
    for (final dy in const [-.7 * _h, .9 * _h]) {
      canvas.drawLine(
        at + Offset(-.6 * _h, dy + .2 * _h),
        at + Offset(.6 * _h, dy - .2 * _h),
        thick,
      );
    }
  }

  @override
  bool shouldRepaint(PracticeStaffPainter old) =>
      old.displayBeat != displayBeat ||
      old.barNow != barNow ||
      !identical(old.marks, marks) ||
      !identical(old.bars, bars) ||
      old.heldEvent != heldEvent ||
      old.loop != loop ||
      old.layout.width != layout.width ||
      old.layout.moving != layout.moving ||
      old.layout.nowX != layout.nowX ||
      old.theme != theme ||
      old.bold != bold ||
      old.ink != ink ||
      old.paper != paper ||
      old.now != now;
}
