import 'dart:async';

import 'package:flutter/material.dart';

import '../audio/audio_input_controller.dart';
import '../design/ostinato_tokens.dart';
import '../design/widgets.dart';
import '../practice/loop/reference_listen.dart';
import '../practice/setup/setup_profile_store.dart';
import '../ui_copy.dart';
import 'correction_copy.dart';
import 'sound_check.dart';
import 'sound_check_screen.dart';

/// Offered on the practice screen until the microphone has once heard a note
/// on this phone; draws nothing after that, and while [profile] is not read.
class SoundCheckOffer extends StatelessWidget {
  const SoundCheckOffer({
    super.key,
    required this.profile,
    required this.store,
    required this.listen,
    required this.busy,
    required this.onClosed,
    this.audioFactory,
  });

  final SetupProfile? profile;
  final SetupProfileStore store;

  /// "Listen first" is silenced before the microphone opens.
  final ReferenceListenController listen;

  /// True while a start, a result or the camera holds the screen.
  final bool Function() busy;

  /// The check was closed: the profile may have changed.
  final Future<void> Function() onClosed;
  final AudioInputController Function()? audioFactory;

  Future<void> _open(BuildContext context) async {
    if (busy()) return;
    if (listen.busy) await listen.stop();
    if (!context.mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) =>
            SoundCheckScreen(store: store, audioFactory: audioFactory),
      ),
    );
    await onClosed();
  }

  @override
  Widget build(BuildContext context) {
    final stored = profile;
    if (stored == null ||
        !SoundCheck.due(passedBefore: stored.room?.heard ?? false)) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: OstinatoSpace.smPlus),
      child: GlassCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(uiText(context, CorrectionCopy.checkOffer)),
            TextButton(
              key: const Key('sound-check-open'),
              onPressed: () => unawaited(_open(context)),
              child: Text(uiText(context, CorrectionCopy.checkTitle)),
            ),
          ],
        ),
      ),
    );
  }
}
