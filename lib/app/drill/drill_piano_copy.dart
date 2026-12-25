import 'package:flutter/widgets.dart';

import '../ui_copy.dart';
import 'drill_copy.dart';
import 'drill_generator.dart';
import 'drill_screen.dart' show drillNoteName;

/// The question line of a piano drill (`drill_generator_piano.dart`).
UiCopy pianoPromptCopy(DrillQuestion q) => switch (q.kind) {
  DrillPromptKind.keyTap => DrillCopy.keyTap,
  DrillPromptKind.keyName => DrillCopy.keyName,
  DrillPromptKind.scaleFinger => DrillCopy.scaleFinger,
  DrillPromptKind.scaleKey => DrillCopy.scaleKey,
  DrillPromptKind.handFinger => DrillCopy.handFinger,
  DrillPromptKind.symbolOfNotes => DrillCopy.symbolOfNotes,
  DrillPromptKind.staffSign => DrillCopy.staffSymbol,
  DrillPromptKind.pedalFact => switch (q.values['v0']) {
    'right_pedal' => DrillCopy.pedalWhich,
    'dampers_lift' => DrillCopy.pedalDoes,
    'change_notch' => DrillCopy.pedalNotch,
    _ => DrillCopy.pedalSign,
  },
  _ => DrillCopy.pedalChoice,
};

/// An answer of the sign and pedal sets.
UiCopy pianoAnswerCopy(String option) => switch (option) {
  'bar_line' => DrillCopy.barLine,
  'double_bar_line' => DrillCopy.doubleBarSection,
  'final_bar_line' => DrillCopy.finalBarLine,
  'repeat_start' => DrillCopy.repeatStart,
  'repeat_end' => DrillCopy.repeatEnd,
  'left' => DrillCopy.pedalLeft,
  'middle' => DrillCopy.pedalMiddle,
  'right' => DrillCopy.pedalRight,
  'lift' => DrillCopy.pedalLifts,
  'press' => DrillCopy.pedalPresses,
  'soften' => DrillCopy.pedalSoftens,
  'down' => DrillCopy.pedalDown,
  'up' => DrillCopy.pedalUp,
  'again' => DrillCopy.pedalAgain,
  'pedal_chord' => DrillCopy.withPedalChord,
  'dry_blur' => DrillCopy.withoutPedalBlur,
  'dry_silence' => DrillCopy.withoutPedalSilence,
  _ => throw ArgumentError.value(option, 'option'),
};

UiCopy pedalPassageCopy(String item) => switch (item) {
  'scale_steps' => DrillCopy.passageSteps,
  'staccato' => DrillCopy.passageStaccato,
  'rests' => DrillCopy.passageRests,
  _ => DrillCopy.passageChord,
};

/// The finger with this number, by its name.
UiCopy pianoFingerCopy(int finger) => switch (finger) {
  1 => DrillCopy.fingerThumb,
  2 => DrillCopy.fingerIndex,
  3 => DrillCopy.fingerMiddle,
  4 => DrillCopy.fingerRing,
  _ => DrillCopy.fingerLittle,
};

/// The highlighted lines and dots of [DrillStaff.sign], without the name.
UiCopy staffSignSeen(String sign) => switch (sign) {
  'bar_line' => DrillCopy.staffOneThin,
  'double_bar_line' => DrillCopy.staffTwoThin,
  'final_bar_line' => DrillCopy.staffThinThick,
  'repeat_start' => DrillCopy.staffDotsAfter,
  _ => DrillCopy.staffDotsBefore,
};

/// `C` → "C major", `Am` → "A harmonic minor".
String pianoScaleName(BuildContext context, String scale) {
  final minor = scale.endsWith('m');
  final key = drillNoteName(context, minor ? scale[0] : scale);
  // Polish writes the root of a minor key small: "a-moll".
  final small = minor && Localizations.localeOf(context).languageCode == 'pl';
  return uiText(
    context,
    minor ? DrillCopy.harmonicMinor : DrillCopy.keyOption,
    values: {'v0': small ? key.toLowerCase() : key},
  );
}
