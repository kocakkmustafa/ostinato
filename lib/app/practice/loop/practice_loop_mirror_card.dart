import 'dart:async';

import 'package:flutter/material.dart';
import 'package:ostinato_posture/ostinato_posture.dart';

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

/// OST-074 step A: the optional mirror rehearsal of a measured lesson
/// ([v1MirrorRehearsals]), shown on the practice screen only while no run is
/// starting, running or paused. The stage embeds the same screen, so both
/// show this one card (O2-064). The mirror is its own route: it covers Play,
/// reads no frame, records nothing and opens no result. The camera opens only
/// after the microphone has closed, and Play stays off until the camera has
/// (after [mirrorCloseWait] the capture start itself refuses instead).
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

  /// A preview, a setup stop, a start or a result is under way (asked at the
  /// moment it matters, not at the last build).
  final bool Function() busy;

  /// True from the tap until the mirror route and its camera have closed: the
  /// screen keeps Play, setup, the reference bar, the tuner and the drill off
  /// meanwhile, and the stage locks its handles and shelf.
  final ValueChanged<bool> onOpening;

  @override
  State<PracticeMirrorCard> createState() => _PracticeMirrorCardState();
}

class _PracticeMirrorCardState extends State<PracticeMirrorCard> {
  /// True from the tap until the mirror has closed: a second tap must not
  /// push a second route.
  bool _opening = false;

  Future<void> _open(MirrorRehearsal rehearsal) async {
    if (_opening || !widget.c.canEditSettings || widget.busy()) return;
    _opening = true;
    widget.onOpening(true);
    try {
      if (widget.listen.busy) await widget.listen.stop();
      final micClosed = await widget.c.microphoneClosed();
      // These were awaits: nothing may have changed meanwhile.
      final life = WidgetsBinding.instance.lifecycleState;
      if (!mounted ||
          life == AppLifecycleState.paused ||
          life == AppLifecycleState.hidden ||
          !widget.c.canEditSettings ||
          widget.busy() ||
          ModalRoute.of(context)?.isCurrent != true) {
        return; // another route is on top: no mirror over it
      }
      await openMirrorHold(
        context,
        title: widget.screen.lesson.title.of(context),
        holdSeconds: rehearsal.holdSeconds,
        camera: micClosed ? widget.screen.mirrorCamera : _NoCamera.new,
        liveLine: switch (rehearsal.focus) {
          MirrorFocus.strummingHand => CameraLessonCopy.rehearsalLiveStrumming,
          MirrorFocus.frettingHand => CameraLessonCopy.rehearsalLiveFretting,
          MirrorFocus.pluckingHand => CameraLessonCopy.rehearsalLivePlucking,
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
        !widget.c.canEditSettings ||
        widget.busy()) {
      return const SizedBox.shrink();
    }
    final intro = switch (rehearsal.focus) {
      MirrorFocus.strummingHand => CameraLessonCopy.rehearsalStrumming,
      MirrorFocus.frettingHand => CameraLessonCopy.rehearsalFretting,
      MirrorFocus.pluckingHand => CameraLessonCopy.rehearsalPlucking,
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

/// Stands in when the microphone's close was not confirmed: the mirror says
/// the camera could not start, and no camera is touched.
final class _NoCamera implements MirrorCamera {
  @override
  Future<SurfaceState?> open() async =>
      const CameraUnavailable('microphone-open');
  @override
  Widget preview() => const SizedBox.shrink();
  @override
  Future<void> close() async {}
}
