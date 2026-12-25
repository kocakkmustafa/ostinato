import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:ostinato_audio/ostinato_audio.dart' show AudioRoute;
import '../../design/ostinato_tokens.dart';
import '../setup/setup_audio_controller.dart' show RoomNoise, roomNoiseFor;
import '../../app_locale.dart';
import '../../design/ostinato_theme.dart';
import '../../design/widgets.dart';
import '../../ui_copy.dart';
import 'hearing_hint.dart';
import 'hearing_hint_copy.dart';
import 'practice_judge.dart';
import 'practice_session_controller.dart';

/// What the screen says while a held note is waited for; nothing while none is.
/// View only.
class PracticeWaitHelp extends StatefulWidget {
  const PracticeWaitHelp({super.key, required this.c});

  final PracticeSessionController c;

  @override
  State<PracticeWaitHelp> createState() => _PracticeWaitHelpState();
}

/// O2-079: the long privacy line of "Listen to my own recording" leaves a small
/// phone so little room that the card with Skip opened under the fold, where
/// nobody looks for it. It is scrolled into sight when it opens, and the page
/// goes back when it closes, unless the learner has scrolled meanwhile.
class _PracticeWaitHelpState extends State<PracticeWaitHelp> {
  WaitStage _seen = WaitStage.listening;
  double? _before, _moved;

  /// Counts our own scrolls; [_going] while the last one still runs.
  int _ours = 0;
  bool _going = false;

  PracticeSessionController get c => widget.c;

  void _follow() {
    final stage = c.heldEvent == null ? WaitStage.listening : c.waitStage;
    if (stage == _seen) return;
    _seen = stage;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _scroll(open: stage != WaitStage.listening);
    });
  }

  void _scroll({required bool open}) {
    final position = Scrollable.maybeOf(context)?.position;
    final box = context.findRenderObject();
    if (position == null || box == null) return;
    final now = position.pixels;
    final moved = _moved;
    // The page is shorter without the card and may have been pushed up.
    final byLearner =
        moved != null &&
        !_going &&
        now != math.min(moved, position.maxScrollExtent);
    var to = now;
    if (open) {
      final end = RenderAbstractViewport.maybeOf(
        box,
      )?.getOffsetToReveal(box, 1).offset;
      if (end == null || end <= now) return;
      if (_before == null || byLearner) _before = now;
      to = _moved = end.clamp(now, position.maxScrollExtent);
    } else {
      final before = _before;
      _before = _moved = null;
      if (before == null || moved == null || byLearner) return;
      to = before.clamp(position.minScrollExtent, position.maxScrollExtent);
    }
    final time = motionDuration(context, OstinatoMotion.base);
    if (time == Duration.zero) return position.jumpTo(to);
    final mine = ++_ours;
    _going = true;
    // It also ends when the learner takes hold of the page.
    unawaited(
      position
          .animateTo(to, duration: time, curve: OstinatoMotion.curve)
          .whenComplete(() {
            if (mine == _ours) _going = false;
          }),
    );
  }

  @override
  Widget build(BuildContext context) {
    _follow();
    if (c.heldEvent == null) return const SizedBox.shrink();
    final stage = c.waitStage;
    if (stage == WaitStage.listening) {
      return Padding(
        padding: const EdgeInsets.only(top: OstinatoSpace.sm),
        child: Text(
          localized(
            context,
            'Listening for this note…',
            'Bu notayı dinliyorum…',
          ),
          style: hankenText(size: OstinatoType.small),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: OstinatoSpace.sm),
      child: GlassCard(
        key: const Key('practice-wait-hint'),
        padding: const EdgeInsets.all(OstinatoSpace.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              localized(
                context,
                "I couldn't hear this note. Play it a little stronger and on its own.",
                'Bu notayı duyamadım. Biraz daha güçlü ve tek başına çal.',
              ),
              style: hankenText(size: OstinatoType.small),
            ),
            if (stage == WaitStage.actions)
              Wrap(
                spacing: OstinatoSpace.sm,
                children: [
                  TextButton(
                    key: const Key('practice-wait-skip'),
                    onPressed: c.skipHeld,
                    child: Text(localized(context, 'Skip', 'Atla')),
                  ),
                  if (!c.fromMemory)
                    TextButton(
                      key: const Key('practice-wait-listen'),
                      onPressed: () => unawaited(c.listenHeld()),
                      child: Text(
                        localized(
                          context,
                          'Listen to this note',
                          'Bu notayı dinle',
                        ),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// OST-078 / OST-150: the live card naming the likely cause. View only.
class PracticeSetupCard extends StatelessWidget {
  const PracticeSetupCard({
    super.key,
    required this.c,
    required this.hint,
    required this.withSetup,
    required this.onStopAndCheckSetup,
  });

  final PracticeSessionController c;
  final HearingHint hint;
  final bool withSetup;
  final VoidCallback onStopAndCheckSetup;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: OstinatoSpace.sm),
      child: GlassCard(
        key: const Key('practice-setup-card'),
        padding: const EdgeInsetsDirectional.fromSTEB(
          OstinatoSpace.mdPlus,
          OstinatoSpace.smPlus,
          OstinatoSpace.xsPlus,
          OstinatoSpace.smPlus,
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    key: const Key('practice-hint-live'),
                    liveRegion: true,
                    container: true,
                    child: Text(
                      uiText(context, HearingHintCopy.forHint(hint)),
                      key: const Key('practice-hint-text'),
                      style: hankenText(size: OstinatoType.small, height: 1.4),
                    ),
                  ),
                  if (withSetup)
                    TextButton(
                      key: const Key('practice-hint-setup'),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                        padding: const EdgeInsets.symmetric(
                          horizontal: OstinatoSpace.sm,
                        ),
                      ),
                      onPressed: () => onStopAndCheckSetup(),
                      child: Text(
                        uiText(context, HearingHintCopy.stopAndCheckSetup),
                      ),
                    ),
                ],
              ),
            ),
            IconButton(
              key: const Key('practice-setup-card-close'),
              tooltip: localized(context, 'Close', 'Kapat'),
              onPressed: c.dismissSetupCard,
              icon: const Icon(Icons.close),
            ),
          ],
        ),
      ),
    );
  }
}

/// The room as the hint logic needs it; `unknown` until the count-in ended.
HearingRoom _hintRoom(PracticeSessionController c) {
  final floor = c.hearing.roomFloorDb;
  if (floor == null) return HearingRoom.unknown;
  return roomNoiseFor(floor) == RoomNoise.quiet
      ? HearingRoom.quiet
      : HearingRoom.noisy;
}

/// OST-078: the likely cause of the unheard notes, in neutral words.
HearingHint practiceSetupCardHint(PracticeSessionController c) {
  final route = c.inputRoute;
  return selectHearingHint(
    HearingHintInput(
      recent: c.hearing.recentUnheard,
      room: _hintRoom(c),
      floorDb: c.hearing.roomFloorDb,
      peakLevelDb: c.hearing.peakLevelDb,
      headsetInput:
          route == AudioRoute.wiredHeadset || route == AudioRoute.bluetooth,
      setupWarnings: c.setupFindings,
    ),
  );
}
