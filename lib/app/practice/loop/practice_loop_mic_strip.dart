import 'package:flutter/material.dart';
import '../../app_locale.dart';
import '../../app_theme.dart';
import '../../design/ostinato_theme.dart';
import '../../design/ostinato_tokens.dart';
import '../../design/widgets.dart';
import '../../stage/stage_copy.dart';
import '../../ui_copy.dart';
import 'practice_judge.dart';
import 'practice_marks.dart';
import 'practice_rhythm_copy.dart';
import 'practice_session_controller.dart';
import 'practice_visual_theme.dart';

/// The always-visible microphone strip: level bars, state label and the
/// check / diamond / circle counters (view only; the controller owns state).
class PracticeMicStrip extends StatelessWidget {
  const PracticeMicStrip({
    super.key,
    required this.c,
    required this.rhythm,
    required this.listeningOff,
  });

  final PracticeSessionController c;
  final bool rhythm;
  final bool listeningOff;

  @override
  Widget build(BuildContext context) {
    final palette = OstinatoPalette.of(context);
    final theme = PracticeVisualThemeScope.of(context);
    final state = c.running ? c.micState : MicStripState.silent;
    final label = !c.running
        ? localized(context, 'Microphone off', 'Mikrofon kapalı')
        : switch (state) {
            MicStripState.silent => localized(
              context,
              'Quiet — I listen once you play',
              'Sessiz — çalmaya başlayınca dinliyorum',
            ),
            MicStripState.hearing => localized(
              context,
              'I hear you',
              'Seni duyuyorum',
            ),
            MicStripState.unclear => localized(
              context,
              "I hear you but can't tell the note apart",
              'Duyuyorum ama ayırt edemiyorum',
            ),
          };
    Widget count(PracticeMark m, String name, {bool first = false}) {
      final style = theme.style(m);
      return Semantics(
        label: '$name ${c.countOf(m)}',
        child: ExcludeSemantics(
          child: Padding(
            padding: EdgeInsetsDirectional.only(
              start: first ? 0 : OstinatoSpace.sm,
            ),
            child: Text(
              '${style.symbol}${c.countOf(m)}',
              key: Key('practice-count-${m.name}'),
              style: monoText(
                size: OstinatoType.small,
                color: style.color,
                letterSpacing: .2,
              ),
            ),
          ),
        ),
      );
    }

    final meter = SizedBox(
      width: OstinatoSize.levelMeter,
      height: OstinatoSpace.lg,
      child: CustomPaint(
        painter: PracticeLevelBars(
          c.running ? c.hearing.meter : 0,
          palette.ink,
        ),
      ),
    );
    final micIcon = Icon(
      c.running ? Icons.mic : Icons.mic_off,
      size: 18,
      color: palette.ink,
    );
    final labelText = listeningOff
        ? Text(
            uiText(context, StageCopy.counterOff),
            key: const Key('stage-listening-off-counter'),
            style: hankenText(size: OstinatoType.captionPlus),
          )
        : Text(
            label,
            key: const Key('practice-mic-label'),
            style: hankenText(size: OstinatoType.captionPlus),
          );
    final counters = <(PracticeMark, String)>[
      (PracticeMark.correct, localized(context, 'Correct', 'Doğru')),
      (
        PracticeMark.differentNote,
        rhythm
            ? uiText(context, RhythmCopy.earlyOrLate)
            : localized(context, 'Different note', 'Farklı nota'),
      ),
      (
        PracticeMark.couldNotHear,
        localized(context, "Couldn't hear", 'Duyamadım'),
      ),
    ];

    // OST-097 (DEN-AE-21): above 1.3x text the one-row strip leaves the label
    // a few dp (it split words, and the counters overflowed). It then takes
    // three rows: icon and level bar, the label on the full width, the
    // counters wrapping underneath. Up to 1.3x the strip is exactly the old
    // one-row strip. The level bar stays 46 dp wide; the counters keep their
    // left-to-right isolation in both layouts.
    if (MediaQuery.textScalerOf(context).scale(14) > 14 * 1.3 + 0.05) {
      return GlassCard(
        padding: const EdgeInsets.symmetric(
          horizontal: OstinatoSpace.md,
          vertical: OstinatoSpace.smPlus,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                micIcon,
                const SizedBox(width: OstinatoSpace.sm),
                meter,
              ],
            ),
            const SizedBox(height: OstinatoSpace.xsPlus),
            labelText,
            if (!listeningOff)
              Padding(
                padding: const EdgeInsets.only(top: OstinatoSpace.xsPlus),
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: Wrap(
                    key: const Key('practice-counts'),
                    spacing: OstinatoSpace.sm,
                    runSpacing: OstinatoSpace.xs,
                    children: [
                      for (final (m, name) in counters)
                        count(m, name, first: true),
                    ],
                  ),
                ),
              ),
          ],
        ),
      );
    }

    return GlassCard(
      padding: const EdgeInsets.symmetric(
        horizontal: OstinatoSpace.md,
        vertical: OstinatoSpace.smPlus,
      ),
      child: Row(
        children: [
          micIcon,
          const SizedBox(width: OstinatoSpace.sm),
          meter,
          const SizedBox(width: OstinatoSpace.sm),
          Expanded(child: labelText),
          if (!listeningOff) const SizedBox(width: OstinatoSpace.sm),
          // Each counter is a glyph and a number. In a right-to-left locale
          // the bidi algorithm put the glyph after the number ("0✓") and
          // mirrored the row; the group reads left to right everywhere.
          if (!listeningOff)
            Directionality(
              textDirection: TextDirection.ltr,
              child: Row(
                key: const Key('practice-counts'),
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final (i, (m, name)) in counters.indexed)
                    count(m, name, first: i == 0),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class PracticeLevelBars extends CustomPainter {
  PracticeLevelBars(this.level, this.color);
  final double level;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const bars = 6;
    final w = size.width / (bars * 1.6);
    for (var i = 0; i < bars; i++) {
      final on = level * bars > i;
      final h = size.height * (.35 + .65 * (i + 1) / bars);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(i * w * 1.6, size.height - h, w, h),
          const Radius.circular(OstinatoRadius.hair),
        ),
        Paint()..color = on ? color : color.withValues(alpha: .18),
      );
    }
  }

  @override
  bool shouldRepaint(PracticeLevelBars old) => old.level != level;
}
