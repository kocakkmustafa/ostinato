import 'package:flutter/material.dart';

import '../app_theme.dart';
import '../bidi_notation.dart';
import '../design/ostinato_theme.dart';
import '../design/ostinato_tokens.dart';
import '../design/text_row.dart';
import '../design/widgets.dart' show FocusBleed, FocusRing;
import '../practice/loop/metronome_beat_view.dart';
import '../practice/loop/practice_session_controller.dart';
import '../practice/loop/reference_listen.dart';
import '../practice/loop/reference_listen_bar.dart';
import '../ui_copy.dart';
import 'ghost_level_copy.dart';
import 'ghost_policy.dart';
import 'stage_copy.dart';
import 'stage_metronome.dart';

/// OST-UX-05b: the stage's tool shelf. FULLY OPAQUE (no blur, no glass, not
/// counted by `GlassLayerBudget`). Closed it is one row; open it lists the
/// metronome, the reference bar and the loop switch, reusing the existing
/// widgets, plus the place of the help row. The caller never builds it while
/// a run is going (the shelf cannot open then).
class ToolShelf extends StatelessWidget {
  const ToolShelf({
    super.key,
    required this.open,
    required this.onToggle,
    required this.controller,
    required this.listen,
    this.metronome,
    required this.pinned,
    required this.onPinned,
    this.ghost,
    this.onGhostSelect,
    this.helpOpen = false,
    this.onHelp,
    this.maxContentHeight,
  });

  final bool open;
  final VoidCallback onToggle;

  /// Null until the practice screen has handed its session controller over.
  final PracticeSessionController? controller;
  final ReferenceListenController listen;

  /// O2-072: null shows the beats of a run only.
  final StageMetronome? metronome;
  final bool pinned;
  final ValueChanged<bool> onPinned;

  /// OST-UX-05g: the Ghost state; null = there is no help row at all.
  final GhostState? ghost;
  final ValueChanged<GhostLevel>? onGhostSelect;
  final bool helpOpen;

  /// The help row's action (opens / closes the level surface).
  final VoidCallback? onHelp;

  /// OST-UX-05b2: the open list scrolls inside this height so the Play area
  /// above keeps its room (null = unbounded, as before).
  final double? maxContentHeight;

  @override
  Widget build(BuildContext context) {
    final palette = OstinatoPalette.of(context);
    final c = controller;
    return Material(
      key: const Key('stage-shelf'),
      color: palette.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Semantics(
            button: true,
            expanded: open,
            child: FocusRing(
              child: InkWell(
                key: const Key('stage-shelf-toggle'),
                onTap: onToggle,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: OstinatoSpace.lg,
                    ),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            uiText(context, StageCopy.tools),
                            style: hankenText(
                              size: OstinatoType.body,
                              weight: FontWeight.w500,
                            ),
                          ),
                        ),
                        Icon(open ? Icons.expand_more : Icons.chevron_right),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (open && c != null)
            _scrolled(<Widget>[
              _row(context, StageCopy.metronome, switch (metronome) {
                final m? => StageMetronomeBar(metronome: m, restingBeats: true),
                null => ListenableBuilder(
                  listenable: c,
                  builder: (context, _) => MetronomeBeatView(
                    state: c.beat,
                    beatsPerBar: c.clicksAtEntry,
                  ),
                ),
              }),
              textSwitchTile(
                context,
                key: const Key('stage-pin-metronome'),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: OstinatoSpace.lg,
                ),
                dense: true,
                title: Text(uiText(context, StageCopy.pinMetronome)),
                value: pinned,
                onChanged: onPinned,
              ),
              // Same condition as the practice screen's own bar (the stage
              // never hides guides, so `Guide.referenceAudio` always holds).
              if (c.score.hasPitches || c.score.isRhythmOnly)
                _row(
                  context,
                  StageCopy.reference,
                  ReferenceListenBar(
                    controller: listen,
                    score: c.score,
                    tempoSign: metronome?.tempoSign ?? (text) => text,
                    tempos: <int>[c.tempo.bpm],
                  ),
                ),
              if (c.score.barCount > 1)
                ListenableBuilder(
                  listenable: c,
                  builder: (context, _) {
                    final loop = c.loopBars;
                    final bars = c.score.barCount;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        textSwitchTile(
                          context,
                          key: const Key('stage-loop'),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: OstinatoSpace.lg,
                          ),
                          dense: true,
                          title: Text(uiText(context, StageCopy.loop)),
                          subtitle: loop == null
                              ? null
                              : Text(
                                  ltrRun(
                                    context,
                                    '${c.score.barNumber(loop.first)}–${c.score.barNumber(loop.last)}',
                                  ),
                                ),
                          value: loop != null,
                          onChanged: (v) => c.loopBars = v
                              ? (first: 0, last: bars > 1 ? 1 : 0)
                              : null,
                        ),
                        if (loop != null)
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: OstinatoSpace.lg,
                            ),
                            // DEN-AE-11: name the range (each thumb is its
                            // own node, so the name is in the spoken value).
                            child: Semantics(
                              label: uiText(context, StageCopy.loop),
                              child: RangeSlider(
                                key: const Key('stage-loop-range'),
                                min: 0,
                                max: (bars - 1).toDouble(),
                                divisions: bars - 1,
                                semanticFormatterCallback: (v) =>
                                    '${uiText(context, StageCopy.loop)} '
                                    '${c.score.barNumber(v.round())}',
                                values: RangeValues(
                                  loop.first.toDouble(),
                                  loop.last.toDouble(),
                                ),
                                onChanged: (v) => c.loopBars = (
                                  first: v.start.round(),
                                  last: v.end.round(),
                                ),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              if (ghost != null) ...<Widget>[
                Semantics(
                  key: const Key('stage-help-row'),
                  container: true,
                  button: true,
                  expanded: helpOpen,
                  label: uiText(context, StageCopy.help),
                  onTap: onHelp,
                  excludeSemantics: true,
                  child: FocusRing(
                    child: InkWell(
                      onTap: onHelp,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: OstinatoSpace.lg,
                          ),
                          child: Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: Text(
                              uiText(context, StageCopy.help),
                              style: hankenText(
                                size: OstinatoType.body,
                                weight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (helpOpen)
                  _EnsureVisible(child: _ghostSurface(context, ghost!)),
              ],
            ]),
        ],
      ),
    );
  }

  static UiCopy _levelCopy(GhostLevel l) => switch (l) {
    GhostLevel.learn => GhostLevelCopy.learn,
    GhostLevel.reinforce => GhostLevelCopy.reinforce,
    GhostLevel.recall => GhostLevelCopy.recall,
    GhostLevel.independent => GhostLevelCopy.independent,
  };

  static UiCopy _itemCopy(GhostItem i) => switch (i) {
    GhostItem.notation => GhostLevelCopy.notation,
    GhostItem.tab => GhostLevelCopy.tab,
    GhostItem.beat => GhostLevelCopy.beat,
    GhostItem.label => GhostLevelCopy.label,
    GhostItem.preStartPreview => GhostLevelCopy.preStartPreview,
  };

  /// The four manual levels, what each shows, and (only after enough valid
  /// runs) one thin suggestion line. Opaque; part of the shelf's own scroll.
  Widget _ghostSurface(BuildContext context, GhostState g) {
    final palette = OstinatoPalette.of(context);
    final next = GhostPolicy.suggestion(g);
    return Padding(
      key: const Key('ghost-help-surface'),
      padding: const EdgeInsets.fromLTRB(
        OstinatoSpace.lg,
        OstinatoSpace.xs,
        OstinatoSpace.lg,
        OstinatoSpace.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            uiText(context, GhostLevelCopy.title),
            style: hankenText(
              size: OstinatoType.small,
              weight: FontWeight.w600,
            ),
          ),
          for (final l in GhostLevel.values)
            Semantics(
              key: Key('ghost-level-${l.name}'),
              container: true,
              button: true,
              selected: l == g.level,
              label: uiText(context, _levelCopy(l)),
              onTap: () => onGhostSelect?.call(l),
              excludeSemantics: true,
              // OST-274: halka metni örtmesin; içerik yerinde (FocusBleed).
              child: FocusBleed(
                child: FocusRing(
                  child: InkWell(
                    onTap: () => onGhostSelect?.call(l),
                    child: FocusBleed.inset(
                      ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: Row(
                          children: <Widget>[
                            Expanded(
                              child: Text(
                                uiText(context, _levelCopy(l)),
                                style: hankenText(
                                  size: OstinatoType.body,
                                  weight: l == g.level
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                ),
                              ),
                            ),
                            if (l == g.level) const Icon(Icons.check, size: 18),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          const SizedBox(height: OstinatoSpace.xs),
          Text(
            uiText(context, GhostLevelCopy.shown),
            style: hankenText(
              size: OstinatoType.caption,
              color: palette.textMuted,
            ),
          ),
          for (final i in GhostItem.values)
            if (GhostPolicy.itemsFor(g.level).contains(i))
              Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: OstinatoSpace.hair,
                ),
                child: Text(
                  uiText(context, _itemCopy(i)),
                  key: Key('ghost-item-${i.name}'),
                  style: hankenText(size: OstinatoType.small),
                ),
              ),
          if (GhostPolicy.itemsFor(g.level).isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: OstinatoSpace.hair),
              child: Text(
                uiText(context, GhostLevelCopy.noExtraHelp),
                key: const Key('ghost-item-none'),
                style: hankenText(size: OstinatoType.small),
              ),
            ),
          if (g.lastRun == GhostLastRun.notMeasured)
            Padding(
              padding: const EdgeInsets.only(top: OstinatoSpace.xsPlus),
              child: Text(
                uiText(context, GhostLevelCopy.notMeasured),
                key: const Key('ghost-last-run'),
                style: hankenText(size: OstinatoType.captionPlus),
              ),
            ),
          if (next != null)
            Padding(
              padding: const EdgeInsets.only(top: OstinatoSpace.xsPlus),
              child: Text(
                '${uiText(context, GhostLevelCopy.suggestion)}: '
                '${uiText(context, _levelCopy(next))}',
                key: const Key('ghost-suggestion'),
                style: hankenText(
                  size: OstinatoType.captionPlus,
                  weight: FontWeight.w600,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _scrolled(List<Widget> children) {
    final column = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
    final max = maxContentHeight;
    if (max == null) return column;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: max),
      child: SingleChildScrollView(
        key: const Key('stage-shelf-scroll'),
        child: column,
      ),
    );
  }

  Widget _row(BuildContext context, UiCopy label, Widget child) => Padding(
    padding: const EdgeInsets.fromLTRB(
      OstinatoSpace.lg,
      OstinatoSpace.xs,
      OstinatoSpace.lg,
      OstinatoSpace.xs,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          uiText(context, label),
          style: hankenText(size: OstinatoType.small),
        ),
        const SizedBox(height: OstinatoSpace.xs),
        child,
      ],
    ),
  );
}

/// OST-UX-05g: when the help surface opens inside the shelf's own scroll, it
/// is scrolled to the top of the viewport once (no animation), so it is never
/// left below the fold on a small phone.
class _EnsureVisible extends StatefulWidget {
  const _EnsureVisible({required this.child});
  final Widget child;

  @override
  State<_EnsureVisible> createState() => _EnsureVisibleState();
}

class _EnsureVisibleState extends State<_EnsureVisible> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Scrollable.ensureVisible(context, alignment: 0);
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
