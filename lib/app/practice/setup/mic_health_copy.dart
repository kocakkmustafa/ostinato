import '../../ui_copy.dart';

/// YENI-21 copy: the "Mikrofon sagligi" screen. Only the frame is new text:
/// the rescue hints are the OST-078 `HearingHintCopy` texts and the setup
/// warnings are the wizard's. Neutral: no verdict, no numbers, no promise.
/// EN/TR source pairs; the same pairs are in `content/ui/mic-health.json`,
/// their message ids in `lib/app/app_message_ids.dart` and the 14 catalogs
/// hold the translations.
abstract final class MicHealthCopy {
  static const UiCopy title = ('Microphone health', 'Mikrofon sağlığı');
  static const UiCopy intro = (
    "What I can see about your microphone right now, and what usually helps when I can't hear you.",
    'Şu an mikrofonun hakkında gördüklerim ve seni duyamadığımda genellikle neyin işe yaradığı.',
  );
  static const UiCopy nowHeading = ('Right now', 'Şu an');
  static const UiCopy permissionOn = (
    'Microphone access is on.',
    'Mikrofon erişimi açık.',
  );
  static const UiCopy permissionUnknown = (
    "I can't tell whether microphone access is on.",
    'Mikrofon erişiminin açık olup olmadığını göremiyorum.',
  );
  static const UiCopy permissionRestricted = (
    'Microphone access is restricted on this device.',
    'Bu cihazda mikrofon erişimi kısıtlı.',
  );
  static const UiCopy settingsUnreadable = (
    "I couldn't read the microphone settings.",
    'Mikrofon ayarlarını okuyamadım.',
  );
  static const UiCopy nothingDetected = (
    'I did not detect anything unusual in the microphone settings.',
    'Mikrofon ayarlarında olağan dışı bir şey görmedim.',
  );
  static const UiCopy tipsHeading = (
    "If I can't hear you",
    'Seni duyamadığımda',
  );

  /// The nine texts, as listed in `content/ui/mic-health.json`.
  static const List<UiCopy> all = [
    title,
    intro,
    nowHeading,
    permissionOn,
    permissionUnknown,
    permissionRestricted,
    settingsUnreadable,
    nothingDetected,
    tipsHeading,
  ];
}
