import 'dart:math' as math;

import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/material.dart';

import '../../app_locale.dart';
import '../../app_theme.dart';
import '../../design/ostinato_theme.dart';
import '../../design/ostinato_tokens.dart';
import '../../ui_copy.dart';
import '../display/practice_display_copy.dart';
import 'practice_marks.dart';
import 'practice_score.dart';
import 'practice_visual_theme.dart';

/// What the strip shows for one played note.
final class StripMark {
  const StripMark(this.mark, {this.observedMidi});
  final PracticeMark mark;

  /// "Heard" pitch for a different note: drawn as a ghost on its own string.
  final int? observedMidi;
}

/// F2.3 flowing notation: a fixed NOW line, notes move towards it.
/// Guitar: six TAB lines (string 1 on top, as written TAB); other lessons:
/// one rhythm line with degree/onset heads (base for voice/piano rolls).
class PracticeTabStrip extends StatelessWidget {
  const PracticeTabStrip({
    super.key,
    required this.score,
    required this.displayBeat,
    this.marks = const {},
    this.heldEvent,
    this.loop,
    this.pixelsPerBeat = 88,
    this.nowFraction = .28,
    this.guitar = true,
    this.showNoteNames = false,
    this.reading = false,
  });

  final PracticeScore score;

  /// Lesson beat under the NOW line (negative during the count-in).
  final double displayBeat;
  final Map<int, StripMark> marks;
  final int? heldEvent;
  final ({double start, double end})? loop;
  final double pixelsPerBeat;
  final double nowFraction;
  final bool guitar;

  /// OST-UX-05g3: note-name label above each mark (Learning step only).
  final bool showNoteNames;

  /// O2-143: the learner turns the bars, nothing runs. The spoken note is then
  /// the one at the line, also when an earlier run judged it.
  final bool reading;

  /// Localized note names by event index (Learning step label).
  Map<int, String> _noteNames(BuildContext context) => {
    for (final e in score.events)
      if (e.kind == PracticeEventKind.pitch &&
          (e.pitchName != null || e.midi != null))
        e.index: _fitting(
          musicPitch(context, e.pitchName ?? midiName(e.midi!)),
        ),
  };

  /// `F♯4 (Fa♯4)` needs the full beat width; on the closer beats under a staff
  /// it is `Fa♯`, and the staff shows the octave.
  String _fitting(String name) {
    if (pixelsPerBeat >= 88) return name;
    final local = RegExp(r'\((.*)\)$').firstMatch(name)?[1] ?? name;
    final short = local.replaceFirst(RegExp(r'-?\d+$'), '');
    // Where B is called H (German, Polish), B♭ is called B.
    return short == 'H♭' || short == 'Hb' ? 'B' : short;
  }

  @override
  Widget build(BuildContext context) {
    final palette = OstinatoPalette.of(context);
    final theme = PracticeVisualThemeScope.of(context);
    final strip = Semantics(
      label: practiceNowLabel(
        context,
        score: score,
        displayBeat: displayBeat,
        marks: reading ? const {} : marks,
        guitar: guitar,
      ),
      container: true,
      child: ExcludeSemantics(
        child: ClipRect(
          child: CustomPaint(
            key: const Key('practice-tab-strip'),
            size: Size.infinite,
            painter: TabStripPainter(
              score: score,
              displayBeat: displayBeat,
              marks: marks,
              heldEvent: heldEvent,
              loop: loop,
              pixelsPerBeat: pixelsPerBeat,
              nowFraction: nowFraction,
              guitar: guitar,
              showNoteNames: showNoteNames,
              noteNames: showNoteNames ? _noteNames(context) : const {},
              bold: MediaQuery.boldTextOf(context),
              theme: theme,
              ink: palette.notationInk,
              paper: palette.notationPaper,
              muted: palette.textMuted,
              now: palette.guitar.ink,
            ),
          ),
        ),
      ),
    );
    // FK4: the newest mark is spoken as a state ("Correct", "Different
    // note", "Couldn't hear"), never "wrong". A live region of its own so the
    // NOW label is not re-read on every note. One stable tree shape.
    return Stack(
      fit: StackFit.expand,
      children: [
        strip,
        LastMarkRegion(marks: marks),
      ],
    );
  }
}

/// What a screen reader hears for the note that comes next. With [guitar] the
/// string and fret are named; without it (a hidden TAB) only the note.
String practiceNowLabel(
  BuildContext context, {
  required PracticeScore score,
  required double displayBeat,
  required Map<int, StripMark> marks,
  required bool guitar,
}) {
  PracticeEvent? e;
  for (final next in score.events) {
    if (next.endBeat > displayBeat && !marks.containsKey(next.index)) {
      e = next;
      break;
    }
  }
  if (e == null) return localized(context, 'End of the line', 'Dizinin sonu');
  if (e.kind == PracticeEventKind.pitch && e.midi != null) {
    final tab = guitar ? guitarTabPosition(e.midi!) : null;
    final name = musicPitch(context, e.pitchName ?? midiName(e.midi!));
    if (tab != null) {
      return localized(
        context,
        'Now: {v0}, fret {v1}, string {v2}',
        'Şimdi: {v0}, {v1}. perde, {v2}. tel',
        values: {'v0': name, 'v1': tab.fret, 'v2': tab.string},
      );
    }
    return localized(
      context,
      'Now: {v0}',
      'Şimdi: {v0}',
      values: {'v0': name},
    );
  }
  if (e.degree != null) {
    return localized(
      context,
      'Now: degree {v0}',
      'Şimdi: {v0}. derece',
      values: {'v0': e.degree},
    );
  }
  return localized(context, 'Now: a beat', 'Şimdi: bir vuruş');
}

/// FK4: speaks the newest mark ("Correct", "Different note", "Couldn't hear")
/// in a live region of its own; draws nothing.
class LastMarkRegion extends StatelessWidget {
  const LastMarkRegion({super.key, required this.marks});

  final Map<int, StripMark> marks;

  @override
  Widget build(BuildContext context) {
    final last = lastMarkedEvent(marks);
    if (last == null) return const SizedBox.shrink();
    return Align(
      alignment: AlignmentDirectional.bottomCenter,
      child: Semantics(
        key: const Key('practice-tab-strip-last-mark'),
        container: true,
        liveRegion: true,
        label: uiText(
          context,
          PracticeDisplayCopy.lastNote,
          values: {'v0': practiceMarkLabel(context, marks[last]!.mark)},
        ),
        child: const SizedBox(
          width: double.infinity,
          height: OstinatoSpace.xl,
        ),
      ),
    );
  }
}

/// Index of the most recently judged note (the highest marked index).
int? lastMarkedEvent(Map<int, StripMark> marks) {
  int? last;
  for (final entry in marks.entries) {
    if (entry.value.mark == PracticeMark.pending) continue;
    if (last == null || entry.key > last) last = entry.key;
  }
  return last;
}

class TabStripPainter extends CustomPainter {
  /// Ink alpha of the string lines and the bar lines. OST-023: 0.45/0.35 →
  /// 0.55/0.52 so both reach WCAG 1.4.11's 3:1 on the notation paper (they
  /// measured 2.67 and 2.07 in light); the dark paper was already above 3.
  /// Public so `test/contrast_pairs_test.dart` measures the real value.
  static const double stringAlpha = .55;
  static const double barAlpha = .52;

  TabStripPainter({
    required this.score,
    required this.displayBeat,
    required this.marks,
    required this.heldEvent,
    required this.loop,
    required this.pixelsPerBeat,
    required this.nowFraction,
    required this.guitar,
    this.showNoteNames = false,
    this.noteNames = const {},
    this.bold = false,
    required this.theme,
    required this.ink,
    required this.paper,
    required this.muted,
    required this.now,
  });

  final PracticeScore score;
  final double displayBeat;
  final Map<int, StripMark> marks;
  final int? heldEvent;
  final ({double start, double end})? loop;
  final double pixelsPerBeat, nowFraction;
  final bool guitar;
  final bool showNoteNames;

  /// OST-193: the OS "bold text" setting (`MediaQuery.boldTextOf`); the labels
  /// are drawn on a canvas, so they do not follow it by themselves.
  final bool bold;

  /// Localized names by event index; falls back to the raw pitch name.
  final Map<int, String> noteNames;
  final PracticeVisualTheme theme;
  final Color ink, paper, muted, now;

  StripGeometry geometry(double width) => StripGeometry(
    width: width,
    displayBeat: displayBeat,
    pixelsPerBeat: pixelsPerBeat,
    nowFraction: nowFraction,
    leftHanded: theme.leftHanded,
  );

  /// X of lesson beat [beat] for a strip of [width] (mirrored when left-handed).
  double xOf(double beat, double width) => geometry(width).xOf(beat);

  int get _lines => guitar ? 6 : 1;

  double yOfString(int string, Size size) {
    final top = size.height * .16, bottom = size.height * .84;
    if (_lines == 1) return size.height / 2;
    return top + (string - 1) * (bottom - top) / (_lines - 1);
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = paper);
    final line = Paint()
      ..color = ink.withValues(alpha: stringAlpha)
      ..strokeWidth = 1;
    final l = loop;
    if (l != null) {
      final a = xOf(l.start, size.width), b = xOf(l.end, size.width);
      canvas.drawRect(
        Rect.fromLTRB(math.min(a, b), 0, math.max(a, b), size.height),
        Paint()..color = now.withValues(alpha: .07),
      );
    }
    for (var s = 1; s <= _lines; s++) {
      final y = yOfString(s, size);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
    }
    final bar = Paint()
      ..color = ink.withValues(alpha: barAlpha)
      ..strokeWidth = 1.2;
    for (var b = 0; b <= score.barCount; b++) {
      final x = xOf(b * score.beatsPerBar.toDouble(), size.width);
      if (x < -2 || x > size.width + 2) continue;
      canvas.drawLine(
        Offset(x, yOfString(1, size)),
        Offset(x, yOfString(_lines, size)),
        bar,
      );
    }
    // Neighbouring eighths never cover each other, however close the beats are.
    final radius = math.min(
      math.min(13.0, size.height / (_lines * 2.4)),
      pixelsPerBeat / 4,
    );
    for (final e in score.events) {
      final x = xOf(e.startBeat, size.width);
      if (x < -radius * 2 || x > size.width + radius * 2) continue;
      final tab = guitar && e.midi != null ? guitarTabPosition(e.midi!) : null;
      final y = tab != null
          ? yOfString(tab.string, size)
          : yOfString(guitar ? 6 : 1, size);
      // Duration tail.
      final tailEnd = xOf(e.endBeat, size.width);
      canvas.drawLine(
        Offset(x, y),
        Offset(tailEnd, y),
        Paint()
          ..color = ink.withValues(alpha: .18)
          ..strokeWidth = radius * .9
          ..strokeCap = StrokeCap.round,
      );
      if (showNoteNames && (e.pitchName != null || e.midi != null)) {
        // Kept inside the strip: the top string's label would otherwise
        // sit above the clip edge.
        final fs = radius * .85;
        _text(
          canvas,
          Offset(x, math.max(y - radius * 1.9, fs * 1.0)),
          noteNames[e.index] ?? e.pitchName ?? midiName(e.midi!),
          muted,
          fs,
        );
      }
      final m = marks[e.index];
      final label = tab != null
          ? '${tab.fret}'
          : e.degree != null
          ? '${e.degree}'
          : '';
      if (m == null) {
        _drawPending(canvas, Offset(x, y), radius, label, e.index == heldEvent);
      } else {
        _drawMark(canvas, Offset(x, y), radius, m.mark, label);
        final heard = m.observedMidi;
        if (m.mark == PracticeMark.differentNote && heard != null && guitar) {
          final ghost = guitarTabPosition(heard);
          if (ghost != null) {
            _drawGhost(
              canvas,
              // Just after the note in reading direction (mirrored too).
              Offset(
                x + geometry(size.width).forward * radius * .6,
                yOfString(ghost.string, size),
              ),
              radius * .8,
              '${ghost.fret}',
            );
          }
        }
      }
    }
    final nowX = geometry(size.width).nowX;
    canvas.drawLine(
      Offset(nowX, 0),
      Offset(nowX, size.height),
      Paint()
        ..color = now
        ..strokeWidth = 2.5,
    );
  }

  void _text(Canvas canvas, Offset c, String text, Color color, double size) =>
      paintStripText(canvas, c, text, color, size, bold: bold);

  void _drawPending(
    Canvas canvas,
    Offset c,
    double r,
    String label,
    bool held,
  ) {
    canvas.drawCircle(c, r, Paint()..color = paper);
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = held ? 3 : 1.6
        ..color = held ? now : ink,
    );
    _text(canvas, c, label, ink, r * 1.05);
  }

  void _drawGhost(Canvas canvas, Offset c, double r, String label) {
    final color = theme.style(PracticeMark.differentNote).color;
    _diamond(
      canvas,
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = color.withValues(alpha: .7),
    );
    _text(canvas, c, label, color.withValues(alpha: .8), r);
  }

  void _drawMark(
    Canvas canvas,
    Offset c,
    double r,
    PracticeMark mark,
    String label,
  ) {
    final style = theme.style(mark);
    if (style.shape == MarkShape.outlineCircle) {
      _drawPending(canvas, c, r, label, false);
      return;
    }
    paintPracticeMark(canvas, c, r, style, label, paper: paper, bold: bold);
  }

  @override
  bool shouldRepaint(TabStripPainter old) =>
      old.displayBeat != displayBeat ||
      !identical(old.marks, marks) ||
      old.heldEvent != heldEvent ||
      old.loop != loop ||
      old.showNoteNames != showNoteNames ||
      !mapEquals(old.noteNames, noteNames) ||
      old.theme != theme ||
      old.bold != bold ||
      old.pixelsPerBeat != pixelsPerBeat;
}

/// A label centred on [c]; always left to right, as written music is.
void paintStripText(
  Canvas canvas,
  Offset c,
  String text,
  Color color,
  double size, {
  required bool bold,
}) {
  if (text.isEmpty) return;
  final tp = TextPainter(
    text: TextSpan(
      text: text,
      style: monoText(
        size: size,
        weight: bold ? FontWeight.w700 : FontWeight.w500,
        color: color,
        letterSpacing: 0,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
  // Laid out again on every frame of a run: freed here, not by the collector.
  tp.dispose();
}

void _diamond(Canvas canvas, Offset c, double r, Paint paint) {
  canvas.drawPath(
    Path()
      ..moveTo(c.dx, c.dy - r * 1.15)
      ..lineTo(c.dx + r * 1.15, c.dy)
      ..lineTo(c.dx, c.dy + r * 1.15)
      ..lineTo(c.dx - r * 1.15, c.dy)
      ..close(),
    paint,
  );
}

/// The shape of one judged note: the same on the TAB and under the staff. A
/// note that was not heard shows its own symbol instead of [label].
void paintPracticeMark(
  Canvas canvas,
  Offset c,
  double r,
  MarkStyle style,
  String label, {
  required Color paper,
  required bool bold,
}) {
  switch (style.shape) {
    case MarkShape.filledCircle:
      canvas.drawCircle(c, r, Paint()..color = style.color);
      paintStripText(canvas, c, label, paper, r * 1.05, bold: bold);
    case MarkShape.diamond:
      _diamond(canvas, c, r, Paint()..color = style.color);
      paintStripText(canvas, c, label, paper, r * .95, bold: bold);
    case MarkShape.dashedCircle:
      canvas.drawCircle(c, r, Paint()..color = paper);
      final dash = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = style.color;
      const segments = 10;
      for (var i = 0; i < segments; i++) {
        final a = i * 2 * math.pi / segments;
        canvas.drawArc(
          Rect.fromCircle(center: c, radius: r),
          a,
          math.pi / segments,
          false,
          dash,
        );
      }
      final symbol = style.symbol;
      paintStripText(canvas, c, symbol, style.color, r * 1.05, bold: bold);
    case MarkShape.outlineCircle:
      break;
  }
}
