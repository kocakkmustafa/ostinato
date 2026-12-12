import 'package:flutter/material.dart';
import '../setup/setup_profile_store.dart';
import '../../app_locale.dart';
import '../../app_theme.dart';
import '../../design/ostinato_theme.dart';
import '../../design/widgets.dart';
import '../../stage/ghost_level_copy.dart';
import '../../ui_copy.dart';
import 'ghost_screen.dart';
import 'ghost_screen_copy.dart';
import 'metronome_beat_view.dart';
import 'practice_score.dart';
import 'practice_session_controller.dart';
import 'practice_tab_strip.dart';

/// The beat view, calibration badge and flowing TAB card. View only.
class PracticeStripArea extends StatelessWidget {
  const PracticeStripArea({
    super.key,
    required this.c,
    required this.score,
    required this.guides,
    required this.timingReady,
    required this.stepHidesLine,
    required this.previewing,
    required this.previewWanted,
    required this.showNoteNames,
    required this.onCalibrate,
  });

  final PracticeSessionController c;
  final PracticeScore score;
  final Set<Guide> guides;
  final bool timingReady;
  final bool stepHidesLine;
  final bool previewing;
  final bool previewWanted;
  final bool showNoteNames;
  final VoidCallback onCalibrate;

  @override
  Widget build(BuildContext context) {
    final palette = OstinatoPalette.of(context);
    return GlassCard(
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (c.plan != null &&
                  c.timeline != null &&
                  !guides.contains(Guide.beatVisual))
                const SizedBox.shrink()
              else if (c.plan != null && c.timeline != null)
                MetronomeBeatView(state: c.beat, beatsPerBar: score.beatsPerBar)
              else
                // Natural width while it fits (7:5 against the badge, the
                // widths main gave them at 360 px); wraps instead of
                // overflowing at large text scales.
                Flexible(
                  flex: 7,
                  child: Text(
                    localized(context, 'Metronome ready', 'Metronom hazır'),
                    style: monoText(size: 11, color: palette.textMuted),
                  ),
                ),
              const SizedBox(width: 8),
              Expanded(
                flex: 5,
                child: Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: timingReady
                      ? const SizedBox.shrink()
                      : Tooltip(
                          message: localized(
                            context,
                            'Timing is shown only after latency calibration.',
                            'Zamanlama yalnız gecikme kalibrasyonundan sonra gösterilir.',
                          ),
                          // OST-274: halka metni örtmesin; içerik yerinde.
                          child: FocusBleed(
                            child: FocusRing(
                              child: InkWell(
                                onTap: c.running ? null : onCalibrate,
                                // DEN-AE-12: the text stays as it is; only the
                                // touch area grows to 48 dp (Android) / 44 pt (iOS).
                                child: FocusBleed.inset(
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      minWidth: 48,
                                      minHeight: 48,
                                    ),
                                    child: Align(
                                      alignment: AlignmentDirectional.centerEnd,
                                      widthFactor: 1,
                                      child: Text(
                                        localized(
                                          context,
                                          'Calibrate for timing',
                                          'Zamanlama için kalibrasyon yap',
                                        ),
                                        key: const Key(
                                          'practice-calibration-badge',
                                        ),
                                        textAlign: TextAlign.end,
                                        style: monoText(
                                          size: 10,
                                          color: palette.textMuted,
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
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (stepHidesLine)
            // 05h-3: yer tutucu dekoratiftir; ekran okuyucu bos alani hicbir
            // sey olarak okumaz (gorsel olarak da bos). Basamak durumu ayri
            // etiketli Hayalet kontrolunden okunur.
            const ExcludeSemantics(
              child: SizedBox(key: Key('ghost-step-line-hidden'), height: 190),
            )
          else if (!guides.contains(Guide.notation) && !previewing)
            Container(
              key: const Key('ghost-line-hidden'),
              height: 190,
              alignment: Alignment.center,
              padding: const EdgeInsets.all(16),
              child: Text(
                uiText(context, GhostScreenCopy.hiddenLine),
                textAlign: TextAlign.center,
                style: hankenText(size: 13, color: palette.textMuted),
              ),
            )
          else
            SizedBox(
              height: 190,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: PracticeTabStrip(
                  score: score,
                  displayBeat: c.displayBeat,
                  marks: c.marks,
                  heldEvent: c.heldEvent,
                  loop: c.loopRange,
                  // A rhythm-only line is one lane of strokes, not six strings.
                  guitar: !score.isRhythmOnly,
                  showNoteNames: showNoteNames,
                ),
              ),
            ),
          // Fixed height while the Recalling step is on, so the preview text
          // coming and going does not move what is below.
          if (previewWanted)
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 26),
              child: previewing
                  ? Semantics(
                      key: const Key('practice-preview-note'),
                      liveRegion: true,
                      label: uiText(context, GhostLevelCopy.preStartPreview),
                      child: ExcludeSemantics(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            uiText(context, GhostLevelCopy.preStartPreview),
                            style: hankenText(
                              size: 13,
                              color: palette.textMuted,
                            ),
                          ),
                        ),
                      ),
                    )
                  : null,
            ),
        ],
      ),
    );
  }
}

/// Timing is judged and shown: the run's own route when a run exists,
/// otherwise the last measured route of this phone.
bool practiceTimingReady({
  required PracticeSessionController c,
  required bool freeTempo,
  required SetupProfile? profile,
}) {
  // Free tempo has no click, so timing is never judged: nothing to ask.
  if (freeTempo) return true;
  if (c.timeline != null) return c.timingCalibrated;
  final p = profile;
  return p != null && p.latencyFor(p.lastRoute) != null;
}
