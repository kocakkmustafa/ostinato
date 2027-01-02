import 'package:flutter/widgets.dart';

import '../practice/loop/listen_try_fix_copy.dart';
import '../ui_copy.dart';
import 'correction_advice.dart';
import 'correction_copy.dart';

/// The sentence of [advice] in the language of [context].
String correctionSentence(BuildContext context, CorrectionAdvice advice) {
  final copy = switch (advice.kind) {
    CorrectionKind.early => ListenTryFixCopy.early,
    CorrectionKind.late => ListenTryFixCopy.late,
    CorrectionKind.missedBeat => ListenTryFixCopy.missed,
    CorrectionKind.otherNote => CorrectionCopy.otherNote,
    CorrectionKind.octaveHigher => CorrectionCopy.octaveHigher,
    CorrectionKind.octaveLower => CorrectionCopy.octaveLower,
    CorrectionKind.offPitch => CorrectionCopy.offPitch,
  };
  final values = advice.values;
  return uiText(
    context,
    copy,
    values: {
      'v0': values['bar'],
      if (values['expected'] != null) 'v1': values['expected'],
      if (values['heard'] != null) 'v2': values['heard'],
    },
  );
}
