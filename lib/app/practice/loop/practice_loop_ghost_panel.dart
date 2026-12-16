import 'package:flutter/material.dart';
import '../../app_theme.dart';
import '../../design/ostinato_theme.dart';
import '../../design/ostinato_tokens.dart';
import '../../ui_copy.dart';
import 'ghost_screen.dart';
import 'ghost_screen_copy.dart';
import 'listen_try_fix_copy.dart';

/// OST-P0-07 ghost-screen controls. View only; state lives in the screen.
class PracticeGhostPanel extends StatelessWidget {
  const PracticeGhostPanel({
    super.key,
    required this.ghostOn,
    required this.ghost,
    required this.onToggle,
    required this.onGhost,
  });

  final bool ghostOn;
  final GhostState ghost;
  final ValueChanged<bool> onToggle;
  final ValueChanged<GhostState> onGhost;

  @override
  Widget build(BuildContext context) {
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
          SwitchListTile(
            key: const Key('ghost-toggle'),
            contentPadding: EdgeInsets.zero,
            title: Text(
              uiText(context, GhostScreenCopy.toggle),
              style: hankenText(size: OstinatoType.small),
            ),
            value: ghostOn,
            onChanged: (v) => onToggle(v),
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
              spacing: 8,
              children: [
                TextButton(
                  key: const Key('ghost-show'),
                  style: sized,
                  onPressed: () => onGhost(
                    GhostScreenPolicy.setShowAll(ghost, !ghost.showAll),
                  ),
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
                    onPressed: () => onGhost(GhostScreenPolicy.stepBack(ghost)),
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

  /// OST-P0-07 controls: every one is a labelled button/switch (>= 48 dp,
  /// focusable); none depends on colour or a gesture. Start/stop are not in
}
