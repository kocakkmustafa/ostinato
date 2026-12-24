import 'dart:async';

import 'package:flutter/material.dart';
import '../../app_theme.dart';
import '../../design/ostinato_theme.dart';
import '../../design/ostinato_tokens.dart';
import '../../design/text_row.dart';
import '../../ui_copy.dart';
import 'ghost_screen.dart';
import 'ghost_screen_copy.dart';
import 'listen_try_fix_copy.dart';
import 'reference_listen.dart';

/// OST-P0-07 ghost-screen controls. View only; state lives in the screen.
/// Every one is a labelled button/switch (>= 48 dp, focusable); none depends
/// on colour or a gesture. Start/stop are not in here and are never hidden.
class PracticeGhostPanel extends StatefulWidget {
  const PracticeGhostPanel({
    super.key,
    required this.ghostOn,
    required this.ghost,
    this.listen,
    required this.onToggle,
    required this.onGhost,
  });

  final bool ghostOn;
  final GhostState ghost;

  /// The reference sound. Its only Stop is a guide too: when that guide goes
  /// away, a sound that still plays ends with it (O2-073).
  final ReferenceListenController? listen;
  final ValueChanged<bool> onToggle;
  final ValueChanged<GhostState> onGhost;

  @override
  State<PracticeGhostPanel> createState() => _PracticeGhostPanelState();
}

class _PracticeGhostPanelState extends State<PracticeGhostPanel> {
  final FocusNode _show = FocusNode();

  @override
  void dispose() {
    _show.dispose();
    super.dispose();
  }

  void _toggle(bool on) {
    _quiet(on, widget.ghost);
    widget.onToggle(on);
  }

  void _set(GhostState ghost) {
    _quiet(widget.ghostOn, ghost);
    widget.onGhost(ghost);
  }

  void _quiet(bool on, GhostState ghost) {
    final listen = widget.listen;
    if (!on || listen == null || !listen.busy) return;
    if (GhostScreenPolicy.visible(ghost).contains(Guide.referenceAudio)) return;
    unawaited(listen.stop());
  }

  /// One level back. At the first level this button goes away, so the focus
  /// moves to the one beside it (O2-073).
  void _back() {
    final next = GhostScreenPolicy.stepBack(widget.ghost);
    if (next.stage == GhostStage.learn) _show.requestFocus();
    _set(next);
  }

  @override
  Widget build(BuildContext context) {
    final PracticeGhostPanel(:ghostOn, :ghost) = widget;
    final palette = OstinatoPalette.of(context);
    final sized = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
      tapTargetSize: MaterialTapTargetSize.padded,
    );
    final status = uiText(
      context,
      GhostScreenCopy.status,
      values: {'v0': _stageName(context, ghost.stage)},
    );
    final done = ghost.completion;
    return Padding(
      padding: const EdgeInsets.only(bottom: OstinatoSpace.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          textSwitchTile(
            context,
            key: const Key('ghost-toggle'),
            contentPadding: EdgeInsets.zero,
            title: Text(
              uiText(context, GhostScreenCopy.toggle),
              style: hankenText(size: OstinatoType.small),
            ),
            value: ghostOn,
            onChanged: _toggle,
          ),
          if (ghostOn) ...[
            Semantics(
              liveRegion: true,
              label: status,
              child: ExcludeSemantics(
                child: Text(
                  status,
                  key: const Key('ghost-status'),
                  style: monoText(
                    size: OstinatoType.caption,
                    color: palette.textMuted,
                  ),
                ),
              ),
            ),
            Wrap(
              spacing: OstinatoSpace.sm,
              children: [
                TextButton(
                  key: const Key('ghost-show'),
                  focusNode: _show,
                  style: sized,
                  onPressed: () =>
                      _set(GhostScreenPolicy.setShowAll(ghost, !ghost.showAll)),
                  child: Text(
                    uiText(
                      context,
                      ghost.showAll
                          ? GhostScreenCopy.hideAgain
                          : GhostScreenCopy.showGuides,
                    ),
                  ),
                ),
                if (ghost.stage != GhostStage.learn)
                  TextButton(
                    key: const Key('ghost-back'),
                    style: sized,
                    onPressed: _back,
                    child: Text(uiText(context, GhostScreenCopy.moreGuides)),
                  ),
              ],
            ),
            if (done != null)
              Semantics(
                liveRegion: true,
                child: Text(
                  uiText(context, switch (done) {
                    GhostCompletion.measuredClear =>
                      GhostScreenCopy.independentDone,
                    GhostCompletion.measuredNotClear =>
                      ListenTryFixCopy.noClearDifference,
                    GhostCompletion.unmeasured =>
                      ListenTryFixCopy.couldNotMeasure,
                  }),
                  key: const Key('ghost-completion'),
                  style: hankenText(size: OstinatoType.small),
                ),
              ),
          ],
        ],
      ),
    );
  }

  String _stageName(BuildContext context, GhostStage stage) =>
      uiText(context, switch (stage) {
        GhostStage.learn => GhostScreenCopy.learn,
        GhostStage.reinforce => GhostScreenCopy.reinforce,
        GhostStage.recall => GhostScreenCopy.recall,
        GhostStage.independent => GhostScreenCopy.independent,
      });
}
