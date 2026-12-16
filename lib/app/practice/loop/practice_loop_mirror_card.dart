import 'dart:async';

import 'package:flutter/material.dart';

import '../../design/ostinato_theme.dart';
import '../../design/ostinato_tokens.dart';
import '../../design/widgets.dart';
import '../../ui_copy.dart';
import '../camera/camera_lesson.dart';
import '../camera/camera_lesson_copy.dart';
import '../camera/mirror_camera.dart';
import '../camera/mirror_hold_screen.dart';
import 'practice_loop_screen.dart';
import 'practice_session_controller.dart';
import 'reference_listen.dart';

/// A mirror camera per opening; null = the device front camera.
typedef MirrorCameraFactory = MirrorCamera Function();

/// OST-074 step A: the optional mirror rehearsal of a measured lesson (the
/// strumming lessons), shown on the practice screen only while no run is
/// running or paused. The mirror is its own route: it covers Play, reads no
/// frame, records nothing and opens no result; the microphone starts only
/// from Play, which is not reachable while the route is open.
class PracticeMirrorCard extends StatefulWidget {
  const PracticeMirrorCard({
    super.key,
    required this.screen,
    required this.c,
    required this.listen,
    required this.busy,
    required this.onOpening,
  });

  final PracticeLoopScreen screen;
  final PracticeSessionController c;

  /// The reference audio; stopped before the mirror opens (output and the
  /// camera screen never overlap).
  final ReferenceListenController listen;

  /// A preview, a setup stop or a capture start is under way.
  final bool busy;

  /// True from the tap until the mirror route has closed: the screen keeps
  /// Play, setup, the reference bar, the tuner and the drill off meanwhile.
  final ValueChanged<bool> onOpening;

  @override
  State<PracticeMirrorCard> createState() => _PracticeMirrorCardState();
}

class _PracticeMirrorCardState extends State<PracticeMirrorCard> {
  /// True from the tap until the mirror route has closed: a second tap must
  /// not push a second route.
  bool _opening = false;

  Future<void> _open(MirrorRehearsal rehearsal) async {
    if (_opening) return;
    _opening = true;
    widget.onOpening(true);
    try {
      if (widget.listen.busy) await widget.listen.stop();
      // The release was an await: nothing may have changed meanwhile.
      if (!mounted ||
          !widget.c.canEditSettings ||
          widget.busy ||
          ModalRoute.of(context)?.isCurrent != true) {
        return; // another route is on top: no mirror over it
      }
      await openMirrorHold(
        context,
        title: widget.screen.lesson.title.of(context),
        holdSeconds: rehearsal.holdSeconds,
        camera: widget.screen.mirrorCamera,
        liveLine: switch (rehearsal.focus) {
          MirrorFocus.strummingHand => CameraLessonCopy.rehearsalLiveStrumming,
        },
        timeUpLine: CameraLessonCopy.rehearsalTimeUp,
        deniedLine: CameraLessonCopy.rehearsalDenied,
        unavailableLine: CameraLessonCopy.rehearsalUnavailable,
      );
    } finally {
      _opening = false;
      widget.onOpening(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final screen = widget.screen;
    final rehearsal = v1MirrorRehearsals[screen.lesson.id];
    // Shown only before a run: never while one runs or is paused.
    if (rehearsal == null ||
        !screen.cameraLessonsOpen ||
        screen.stageMode ||
        !widget.c.canEditSettings ||
        widget.busy) {
      return const SizedBox.shrink();
    }
    final intro = switch (rehearsal.focus) {
      MirrorFocus.strummingHand => CameraLessonCopy.rehearsalStrumming,
    };
    return Padding(
      padding: const EdgeInsets.only(top: OstinatoSpace.md),
      child: GlassCard(
        key: const Key('practice-mirror-card'),
        padding: const EdgeInsets.all(OstinatoSpace.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              uiText(context, CameraLessonCopy.mirrorSection),
              style: hankenText(
                size: OstinatoType.lead,
                weight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: OstinatoSpace.sm),
            Text(
              uiText(context, intro, values: {'v0': rehearsal.holdSeconds}),
              style: hankenText(size: OstinatoType.body, height: 1.45),
            ),
            const SizedBox(height: OstinatoSpace.sm),
            OutlinedButton.icon(
              key: const Key('practice-mirror-rehearsal'),
              onPressed: () => unawaited(_open(rehearsal)),
              icon: const Icon(Icons.videocam_outlined),
              label: Text(uiText(context, CameraLessonCopy.mirrorStart)),
            ),
          ],
        ),
      ),
    );
  }
}
