import 'package:flutter/material.dart';

import '../design/ostinato_tokens.dart';
import '../design/widgets.dart';
import '../ui_copy.dart';
import 'correction_copy.dart';

/// Offered on the practice screen until the sound check was passed once.
class SoundCheckOffer extends StatelessWidget {
  const SoundCheckOffer({super.key, required this.onStart});

  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: OstinatoSpace.smPlus),
    child: GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(uiText(context, CorrectionCopy.checkOffer)),
          TextButton(
            key: const Key('sound-check-open'),
            onPressed: onStart,
            child: Text(uiText(context, CorrectionCopy.checkTitle)),
          ),
        ],
      ),
    ),
  );
}
