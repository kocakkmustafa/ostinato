import 'dart:async';
import 'dart:isolate';

import 'package:flutter/material.dart';

import '../../app_theme.dart';
import '../../design/ostinato_theme.dart';
import '../../design/ostinato_tokens.dart';
import '../../drill/drill_sound.dart';
import '../../ui_copy.dart';
import 'reference_copy.dart';
import 'reference_listen.dart';

/// O2-164: one button for a sound the app makes itself (no tempo, no count-in),
/// through the same guarded playback as [ReferenceListenBar].
class SoundListenBar extends StatelessWidget {
  const SoundListenBar({
    super.key,
    required this.controller,
    required this.sound,
    required this.label,
    this.enabled = true,
    this.port,
  });

  final ReferenceListenController controller;
  final DrillSound sound;
  final String label;
  final bool enabled;

  /// Defaults to the audio root above this widget's route.
  final ReferencePlaybackPort? Function(BuildContext context)? port;

  Future<void> _play(BuildContext context) {
    final made = sound;
    return controller.playClip(
      (port ?? ReferenceRoutePort.of)(context),
      () async => (
        samples: await Isolate.run(
          () => renderDrillSound(made, sampleRate: kReferenceSampleRate),
        ),
        sampleRate: kReferenceSampleRate,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (controller.busy)
          OutlinedButton.icon(
            key: const Key('reference-stop'),
            onPressed: () => unawaited(controller.stop()),
            icon: const Icon(Icons.stop),
            label: Text(uiText(context, ReferenceCopy.stop)),
          )
        else
          OutlinedButton.icon(
            key: const Key('reference-listen'),
            onPressed: enabled && !controller.microphoneStarting
                ? () => unawaited(_play(context))
                : null,
            icon: const Icon(Icons.headphones),
            label: Text(label),
          ),
        const SizedBox(height: OstinatoSpace.xsPlus),
        Text(
          uiText(
            context,
            controller.state == ReferenceListenState.unavailable
                ? ReferenceCopy.unavailable
                : ReferenceCopy.synthesized,
          ),
          key: const Key('reference-status'),
          style: hankenText(
            size: OstinatoType.captionPlus,
            color: OstinatoPalette.of(context).textMuted,
            height: 1.4,
          ),
        ),
      ],
    ),
  );
}
