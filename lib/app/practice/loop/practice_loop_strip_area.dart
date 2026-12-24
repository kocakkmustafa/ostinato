import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../setup/setup_profile_store.dart';
import '../../app_locale.dart';
import '../../app_theme.dart';
import '../../design/ostinato_theme.dart';
import '../../design/ostinato_tokens.dart';
import '../../design/widgets.dart';
import '../../stage/ghost_level_copy.dart';
import '../../ui_copy.dart';
import 'ghost_screen.dart';
import 'ghost_screen_copy.dart';
import 'metronome_beat_view.dart';
import 'practice_loop_guides.dart';
import 'practice_score.dart';
import 'practice_session_controller.dart';
import 'practice_staff_strip.dart';
import 'practice_tab_strip.dart';

/// The beat view, calibration badge and flowing TAB card. View only.
/// [end] ise [child] satırın tamamını kaplayıp sonda durur (Wrap'te kendi
/// satırına iner); değilse doğal genişliğinde kalır.
Widget _endIf(bool end, {required Widget child}) => end
    ? Align(alignment: AlignmentDirectional.centerEnd, child: child)
    : child;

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

  /// The practice screen's strip area, built from its state.
  factory PracticeStripArea.forScreen({
    Key? key,
    required PracticeSessionController c,
    required PracticeScore score,
    required PracticeGuideView view,
    required bool freeTempo,
    required SetupProfile? profile,
    required VoidCallback onCalibrate,
  }) => PracticeStripArea(
    // Siblings come and go above and below it; the learner's choices on the
    // staff (O2-143) must outlive that.
    key: key ?? const Key('practice-strip-area'),
    c: c,
    score: score,
    guides: view.guides,
    timingReady: practiceTimingReady(
      c: c,
      freeTempo: freeTempo,
      profile: profile,
    ),
    stepHidesLine: view.stepHidesLine,
    previewing: view.previewing,
    previewWanted: view.previewWanted,
    showNoteNames: view.showNoteNames,
    onCalibrate: onCalibrate,
  );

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
      padding: const EdgeInsets.fromLTRB(
        OstinatoSpace.smPlus,
        OstinatoSpace.smPlus,
        OstinatoSpace.smPlus,
        OstinatoSpace.smPlus,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 12 sp yazıda iki etiket tek satıra sığmazsa rozet ikinci satıra
          // düşer (Row'da 7:5 payında rozet 4 satıra uzuyordu).
          LayoutBuilder(
            builder: (context, box) {
              final labelStyle = monoText(
                size: OstinatoType.caption,
                color: palette.textMuted,
              );
              final labelText = localized(
                context,
                'Metronome ready',
                'Metronom hazır',
              );
              final badgeText = localized(
                context,
                'Calibrate for timing',
                'Zamanlama için kalibrasyon yap',
              );
              final scaler = MediaQuery.textScalerOf(context);
              final dir = Directionality.of(context);
              double measure(String s) {
                final p = TextPainter(
                  text: TextSpan(text: s, style: labelStyle),
                  textDirection: dir,
                  textScaler: scaler,
                )..layout();
                final w = p.width;
                p.dispose();
                return w;
              }

              // Rozet etiketle aynı satıra sığıyorsa yanında; sığmıyorsa alt
              // satırda, satır sonunda.
              final labelShown = c.plan == null || c.timeline == null;
              final fits =
                  !labelShown ||
                  timingReady ||
                  measure(labelText) +
                          OstinatoSpace.sm +
                          2 * FocusBleed.extent +
                          math.max(
                            measure(badgeText),
                            kMinInteractiveDimension,
                          ) <=
                      box.maxWidth;
              return Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: OstinatoSpace.sm,
                children: [
                  if (c.plan != null &&
                      c.timeline != null &&
                      !guides.contains(Guide.beatVisual))
                    const SizedBox.shrink()
                  else if (c.plan != null && c.timeline != null)
                    MetronomeBeatView(
                      state: c.beat,
                      beatsPerBar: score.clicksInBar(0),
                    )
                  else
                    // Natural width while it fits; wraps instead of overflowing
                    // at large text scales.
                    Text(
                      localized(context, 'Metronome ready', 'Metronom hazır'),
                      style: monoText(
                        size: OstinatoType.caption,
                        color: palette.textMuted,
                      ),
                    ),
                  timingReady
                      ? const SizedBox.shrink()
                      : _endIf(
                          !fits,
                          child: Tooltip(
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
                                  // kMinInteractiveDimension = 48.0: same touch
                                  // area as the `fits` badge width above.
                                  child: FocusBleed.inset(
                                    ConstrainedBox(
                                      constraints: const BoxConstraints(
                                        minWidth: kMinInteractiveDimension,
                                        minHeight: kMinInteractiveDimension,
                                      ),
                                      child: Align(
                                        alignment:
                                            AlignmentDirectional.centerEnd,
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
                                            size: OstinatoType.caption,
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
                ],
              );
            },
          ),
          const SizedBox(height: OstinatoSpace.sm),
          _notation(context, palette),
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
                          padding: const EdgeInsets.only(
                            top: OstinatoSpace.xsPlus,
                          ),
                          child: Text(
                            uiText(context, GhostLevelCopy.preStartPreview),
                            style: hankenText(
                              size: OstinatoType.small,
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

  /// The line of notes, or what stands in its place while the help level
  /// hides it. Lessons read from a staff get the staff above the TAB.
  Widget _notation(BuildContext context, OstinatoPalette palette) {
    Widget? cover;
    if (stepHidesLine) {
      // 05h-3: yer tutucu dekoratiftir; ekran okuyucu bos alani hicbir
      // sey olarak okumaz (gorsel olarak da bos). Basamak durumu ayri
      // etiketli Hayalet kontrolunden okunur.
      cover = const ExcludeSemantics(
        child: SizedBox(
          key: Key('ghost-step-line-hidden'),
          height: OstinatoSize.scoreStrip,
        ),
      );
    } else if (!guides.contains(Guide.notation) && !previewing) {
      cover = Container(
        key: const Key('ghost-line-hidden'),
        height: OstinatoSize.scoreStrip,
        alignment: Alignment.center,
        padding: const EdgeInsets.all(OstinatoSpace.lg),
        child: Text(
          uiText(context, GhostScreenCopy.hiddenLine),
          textAlign: TextAlign.center,
          style: hankenText(
            size: OstinatoType.small,
            color: palette.textMuted,
          ),
        ),
      );
    }
    final staff = score.staffBars;
    if (staff != null) {
      return PracticeStaffStrip(
        score: score,
        bars: staff,
        displayBeat: c.displayBeat,
        entryBeat: c.entryBeat,
        moving: !c.canEditSettings,
        marks: c.marks,
        heldEvent: c.heldEvent,
        loop: c.loopRange,
        showNoteNames: showNoteNames,
        controls: !previewing,
        cover: cover,
      );
    }
    if (cover != null) return cover;
    return SizedBox(
      height: OstinatoSize.scoreStrip,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(OstinatoRadius.md),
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
