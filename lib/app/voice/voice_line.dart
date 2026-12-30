import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app_theme.dart';
import '../design/ostinato_theme.dart' show hankenText;
import '../design/ostinato_tokens.dart';
import '../practice/loop/practice_score.dart';
import 'voice_judge.dart';
import 'voice_key.dart';
import 'voice_marks.dart';
import 'voice_staff.dart' show voiceDegree;
import 'voice_words.dart';

/// The note line of a sung task with the pitch line of the voice over it. The
/// voice is drawn in the octave nearest to the note, as it is compared.
class VoiceLine extends StatelessWidget {
  const VoiceLine({
    super.key,
    required this.label,
    this.summary = '',
    required this.curve,
    required this.now,
    required this.running,
    this.score,
    this.plan,
    this.sung = const {},
    this.bpm = 60,
    this.result,
    this.second = const [],
    this.marks = VoiceMarks.none,
    this.degrees = false,
    this.words,
  });

  final String label;

  /// The same in words, for a screen reader.
  final String summary;
  final PracticeScore? score;
  final VoicePlan? plan;
  final Set<int> sung;
  final int bpm;
  final List<VoicePoint> curve;
  final double now;
  final bool running;
  final VoiceResult? result;

  /// The other voice (O2-158), in beats; it is only heard.
  final List<({double from, double to, int midi})> second;

  /// Soft and strong, accents, short notes and slurs.
  final VoiceMarks marks;

  /// The number of each note stands under it.
  final bool degrees;

  /// One syllable for each note, written under it.
  final VoiceWords? words;

  @override
  Widget build(BuildContext context) {
    final p = OstinatoPalette.of(context);
    return Semantics(
      label: label,
      value: summary,
      child: SizedBox(
        height: OstinatoSize.scoreStrip,
        width: double.infinity,
        child: CustomPaint(
          painter: _VoiceLinePainter(
            this,
            ink: p.voice.ink,
            faint: p.textFaint,
            good: p.success,
          ),
        ),
      ),
    );
  }
}

final class _VoiceLinePainter extends CustomPainter {
  _VoiceLinePainter(
    this.w, {
    required this.ink,
    required this.faint,
    required this.good,
  });

  final VoiceLine w;
  final Color ink, faint, good;

  /// Seconds on the screen, and where "now" stands in them. With words fewer
  /// seconds are shown, so that the syllables stand side by side.
  static const double _longest = 8, _shortest = 3, _lead = 3 / 8;

  static final _widths = Expando<List<double>>();

  double _seconds(
    List<PracticeEvent> events,
    List<VoiceSyllable> syllables,
    double beat,
    double width,
  ) {
    if (syllables.isEmpty) return _longest;
    final widths = _widths[w.words!] ??= [
      for (final s in syllables)
        s.text.isEmpty ? 0 : _painter(_written(s), _wordSize, ink).width,
    ];
    var perSecond = 0.0;
    int? before;
    for (final (i, s) in syllables.indexed) {
      if (s.text.isEmpty) continue;
      if (before != null) {
        final gap = (events[i].startBeat - events[before].startBeat) * beat;
        perSecond = math.max(perSecond, (widths[before] + _wordGap) / gap);
      }
      before = i;
    }
    if (perSecond == 0) return _longest;
    return (width / perSecond).clamp(_shortest, _longest);
  }

  static const double _wordSize = OstinatoType.caption, _wordGap = 4;

  static String _written(VoiceSyllable s) =>
      '${s.text}${s.goesOn ? '-' : ''}'.replaceAll(_tie, ' ');

  static const String _tie = '‿';

  @override
  void paint(Canvas canvas, Size size) {
    final events = w.score?.events ?? const <PracticeEvent>[];
    final notes = w.plan?.notes ?? const <int>[];
    final beat = 60 / w.bpm;
    final total = (w.score?.totalBeats ?? 0) * beat;
    // At rest the whole line is shown when it is short enough to read.
    final written = w.words?.notes ?? const <VoiceSyllable>[];
    final syllables = written.length == events.length
        ? written
        : const <VoiceSyllable>[];
    final shown = _seconds(events, syllables, beat, size.width);
    final whole =
        !w.running &&
        events.isNotEmpty &&
        (syllables.isEmpty ? total <= 24 : total <= shown);
    final from = whole
        ? 0.0
        : w.running
        ? w.now - _lead * shown
        : 0.0;
    final span = whole ? total : shown;
    double x(double t) => (t - from) / span * size.width;

    final heard = [
      for (final p in w.curve)
        if (p.midi case final m?) (at: p.at, midi: m),
    ];
    var low = 127.0, high = 0.0;
    for (final n in [...notes, for (final s in w.second) s.midi]) {
      if (n < low) low = n.toDouble();
      if (n > high) high = n.toDouble();
    }
    if (notes.isEmpty) {
      final middle = heard.isEmpty
          ? 57.0
          : voiceMedian([for (final h in heard) h.midi]);
      low = middle - 6;
      high = middle + 6;
    }
    low -= 3;
    high += 3;
    // The words have a row of their own under the notes.
    final top = size.height - (syllables.isEmpty ? 0 : _wordSize * 1.5);
    double y(double midi) =>
        top * (1 - (midi - low) / (high - low)).clamp(0.0, 1.0);

    final line = Paint()
      ..color = faint.withValues(alpha: .3)
      ..strokeWidth = 1;
    for (var b = (from / beat).ceil(); b * beat <= from + span; b++) {
      if (b < 0) continue;
      canvas.drawLine(
        Offset(x(b * beat), 0),
        Offset(x(b * beat), size.height),
        line,
      );
    }
    final row = top / (high - low);
    for (final s in w.second) {
      final a = x(s.from * beat), b = x(s.to * beat);
      if (b < 0 || a > size.width) continue;
      // An outline: it is only heard, and never mistaken for the own part.
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(a + 1, y(s.midi + .5), b - 1, y(s.midi - .5)),
          Radius.circular(OstinatoRadius.xs),
        ),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = faint,
      );
    }
    for (final (i, e) in events.indexed) {
      final a = x(e.startBeat * beat), b = x(e.endBeat * beat);
      if (b < 0 || a > size.width) continue;
      final box = RRect.fromRectAndRadius(
        Rect.fromLTRB(a + 1, y(notes[i] + .5), b - 1, y(notes[i] - .5)),
        Radius.circular(OstinatoRadius.xs),
      );
      final matched = w.result?.notes[i].result == VoiceNoteResult.matched;
      // A note without a measurement is an empty box: it must not look like a
      // note that did not match.
      final open = w.result?.notes[i].result == VoiceNoteResult.notMeasured;
      canvas.drawRRect(
        box,
        Paint()
          ..color = open
              ? faint.withValues(alpha: .08)
              : !w.sung.contains(i)
              ? faint.withValues(alpha: .25)
              : (matched ? good : ink).withValues(alpha: .45),
      );
      // Not by colour alone: a matched note also gets a frame, a note that is
      // only heard stays without one.
      if (w.sung.contains(i)) {
        canvas.drawRRect(
          box,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = matched ? 3 : 1
            ..color = matched ? good : ink,
        );
      }
      if (w.degrees && e.degree != null) {
        // Only where there is room for it.
        final t = _painter(voiceDegree(e), OstinatoType.caption, ink);
        if (t.width <= b - a) {
          t.paint(canvas, Offset((a + b - t.width) / 2, y(notes[i] - .5)));
        }
      }
    }
    if (syllables.isNotEmpty) {
      _words(canvas, size, x, y, beat, notes, syllables);
    }
    if (events.isNotEmpty) _marks(canvas, x, y, beat, notes);
    // Breath places and moved phrases.
    final plan = w.plan;
    if (plan != null && events.isNotEmpty) {
      for (final (i, phrase) in plan.phrases.indexed) {
        final at = x(events[phrase.from].startBeat * beat);
        if (i > 0 &&
            (syllables.isEmpty || !syllables[phrase.from - 1].breath)) {
          _text(canvas, ',', Offset(at - 6, 0), faint);
        }
        final moved = plan.movedPhrases[i];
        if (moved != null) {
          _text(canvas, moved > 0 ? '↑' : '↓', Offset(at + 2, 0), ink);
        }
      }
    }

    final voice = Paint()
      ..color = ink
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    Offset? last;
    double? lastAt;
    var i = 0;
    for (final h in heard) {
      while (i + 1 < events.length && events[i + 1].startBeat * beat <= h.at) {
        i++;
      }
      final m = notes.isEmpty
          ? h.midi
          : notes[i] + foldedCents(h.midi, notes[i]) / 100;
      final point = Offset(x(h.at), y(m));
      if (point.dx < 0) {
        // Gone off the page.
      } else if (last != null &&
          h.at - lastAt! < .08 &&
          (point.dy - last.dy).abs() < row * 7) {
        canvas.drawLine(last, point, voice);
      } else {
        canvas.drawCircle(point, 1.5, voice);
      }
      last = point;
      lastAt = h.at;
    }
    if (w.running) {
      canvas.drawLine(
        Offset(x(w.now), 0),
        Offset(x(w.now), size.height),
        Paint()
          ..color = ink
          ..strokeWidth = 2,
      );
    }
  }

  /// The syllables, the printed breaths and the small grace notes.
  void _words(
    Canvas canvas,
    Size size,
    double Function(double) x,
    double Function(double) y,
    double beat,
    List<int> notes,
    List<VoiceSyllable> syllables,
  ) {
    var free = double.negativeInfinity;
    for (final (i, e) in w.score!.events.indexed) {
      final s = syllables[i];
      final a = x(e.startBeat * beat), b = x(e.endBeat * beat);
      if (b < -size.width || a > size.width) continue;
      if (s.text.isNotEmpty) {
        final t = _painter(_written(s), _wordSize, ink);
        final at = math.max(a, free);
        final o = Offset(at, size.height - t.height);
        t.paint(canvas, o);
        // Two words on one note: a small bow, drawn, as fonts lack the sign.
        for (var j = 0; j < s.text.length; j++) {
          if (s.text[j] != _tie) continue;
          final from = t.getOffsetForCaret(TextPosition(offset: j), Rect.zero);
          canvas.drawArc(
            Rect.fromLTWH(o.dx + from.dx - 2, size.height - 6, 8, 5),
            0,
            math.pi,
            false,
            Paint()
              ..color = ink
              ..style = PaintingStyle.stroke,
          );
        }
        free = at + t.width + _wordGap;
      }
      if (s.breath) _text(canvas, ',', Offset(b - 6, 0), ink);
      if (s.grace) {
        // The scale note above: a half step over 3 and 7, else a whole one.
        final up = (const {3, 7}.contains(e.degree) ? 1 : 2) - e.degreeShift;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTRB(
              a - 4,
              y(notes[i] + up + .4),
              a + 1,
              y(notes[i] + up - .4),
            ),
            Radius.circular(OstinatoRadius.xs),
          ),
          Paint()..color = ink,
        );
      }
    }
  }

  void _marks(
    Canvas canvas,
    double Function(double) x,
    double Function(double) y,
    double beat,
    List<int> notes,
  ) {
    final score = w.score!;
    final bars = <int, List<PracticeEvent>>{};
    for (final e in score.events) {
      (bars[(e.startBeat / score.beatsPerBar).floor() + 1] ??= []).add(e);
    }
    Offset over(PracticeEvent e) => Offset(
      (x(e.startBeat * beat) + x(e.endBeat * beat)) / 2,
      y(notes[e.index] + .5),
    );
    for (final MapEntry(key: bar, value: text) in w.marks.loudness.entries) {
      if (bars[bar] case final inBar?) {
        final t = _painter(text, OstinatoType.body, ink, italic: true);
        t.paint(
          canvas,
          Offset(
            x(inBar.first.startBeat * beat),
            OstinatoSize.scoreStrip - t.height,
          ),
        );
      }
    }
    for (final (bar, n) in w.marks.accents) {
      if (bars[bar] case final inBar? when n < inBar.length) {
        final t = _painter('>', OstinatoType.title, ink);
        t.paint(canvas, over(inBar[n]) - Offset(t.width / 2, t.height));
      }
    }
    for (final bar in w.marks.short) {
      for (final e in bars[bar] ?? const <PracticeEvent>[]) {
        canvas.drawCircle(
          over(e) - const Offset(0, 5),
          2,
          Paint()..color = ink,
        );
      }
    }
    for (final (first, last) in w.marks.slurs) {
      final a = bars[first]?.first, b = bars[last]?.last;
      if (a == null || b == null) continue;
      final from = over(a), to = over(b);
      var top = from.dy;
      for (final e in score.events.sublist(a.index, b.index + 1)) {
        if (over(e).dy < top) top = over(e).dy;
      }
      canvas.drawPath(
        Path()
          ..moveTo(from.dx, from.dy - 3)
          ..quadraticBezierTo(
            (from.dx + to.dx) / 2,
            top - 22,
            to.dx,
            to.dy - 3,
          ),
        Paint()
          ..color = ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }
  }

  static TextPainter _painter(
    String text,
    double size,
    Color color, {
    bool italic = false,
  }) => TextPainter(
    text: TextSpan(
      text: text,
      style: hankenText(
        size: size,
        weight: FontWeight.w700,
        color: color,
      ).copyWith(fontStyle: italic ? FontStyle.italic : null),
    ),
    textDirection: TextDirection.ltr,
  )..layout();

  static void _text(Canvas canvas, String text, Offset at, Color color) =>
      _painter(text, OstinatoType.title, color).paint(canvas, at);

  @override
  bool shouldRepaint(_VoiceLinePainter old) => true;
}
