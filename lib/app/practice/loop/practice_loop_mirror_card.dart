import 'dart:async';

import 'package:flutter/material.dart';

import '../../design/ostinato_theme.dart';
import '../../curriculum/v1_lesson.dart';
import '../../design/widgets.dart';
import '../../ui_copy.dart';
import '../camera/camera_lesson.dart';
import '../camera/camera_lesson_copy.dart';
import '../camera/mirror_camera.dart';
import '../camera/mirror_hold_screen.dart';
import 'reference_listen.dart';

/// OST-074 step A: the optional mirror rehearsal of a measured lesson (the
/// strumming lessons), shown on the practice screen only while no run is
/// running or paused. The mirror is its own route: it covers Play, reads no
/// frame, records nothing and opens no result; the microphone starts only
/// from Play, which is not reachable while the route is open.
class PracticeMirrorCard extends StatefulWidget {
  const PracticeMirrorCard({
    super.key,
    required this.lesson,
    required this.listen,
    this.camera,
  });

  final V1Lesson lesson;

  /// The reference audio; stopped before the mirror opens (output and the
  /// camera screen never overlap).
  final ReferenceListenController listen;
  final MirrorCamera Function()? camera;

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
    try {
      if (widget.listen.busy) await widget.listen.stop();
      if (!mounted) return;
      await openMirrorHold(
        context,
        title: widget.lesson.title.of(context),
        holdSeconds: rehearsal.holdSeconds,
        camera: widget.camera,
        liveLine: switch (rehearsal.focus) {
          MirrorFocus.strummingHand => CameraLessonCopy.rehearsalLiveStrumming,
        },
      );
    } finally {
      _opening = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final rehearsal = v1MirrorRehearsals[widget.lesson.id];
    if (rehearsal == null) return const SizedBox.shrink();
    final intro = switch (rehearsal.focus) {
      MirrorFocus.strummingHand => CameraLessonCopy.rehearsalStrumming,
    };
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: GlassCard(
        key: const Key('practice-mirror-card'),
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              uiText(context, CameraLessonCopy.mirrorSection),
              style: hankenText(size: 15, weight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Text(
              uiText(context, intro, values: {'v0': rehearsal.holdSeconds}),
              style: hankenText(size: 14, height: 1.45),
            ),
            const SizedBox(height: 8),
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
