import 'dart:async';
import 'package:flutter/material.dart';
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

/// What the screen says while a held note is waited for. View only.
class PracticeWaitHelp extends StatelessWidget {
  const PracticeWaitHelp({super.key, required this.c});

  final PracticeSessionController c;

  @override
  Widget build(BuildContext context) {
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
