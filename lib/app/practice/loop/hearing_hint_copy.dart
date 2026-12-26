import '../../ui_copy.dart';
import 'hearing_hint.dart';

/// OST-078 copy: the recovery hint for "could not hear" notes. Neutral, never
/// a verdict and never about the learner's playing: no "wrong", no numbers,
/// no percentages, no promise words, one reason and one action per hint
/// (O2-116 S14); the ways out are buttons on the card. EN/TR source pairs; the
/// same pairs are in `content/ui/hearing-hints.json`, their message ids in
/// `lib/app/app_message_ids.dart` and the 14 catalogs hold the translations.
abstract final class HearingHintCopy {
  static const UiCopy permission = (
    "Microphone access is off, so I can't hear you. You can allow it in the phone's settings.",
    'Mikrofon erişimi kapalı, bu yüzden seni duyamıyorum. Telefonun ayarlarından izin verebilirsin.',
  );
  static const UiCopy micMode = (
    'Voice Isolation may be filtering your instrument out: set Mic Mode to Standard in Control Center.',
    'Ses İzolasyonu enstrümanını süzüyor olabilir: Denetim Merkezi’nde Mikrofon Modu’nu Standart yap.',
  );
  static const UiCopy headsetMic = (
    "A headset microphone is in use, and the phone's own microphone hears you better · unplug the headset or turn off Bluetooth.",
    'Kulaklık mikrofonu kullanılıyor; telefonun kendi mikrofonu seni daha iyi duyar · kulaklığı çıkar ya da Bluetooth’u kapat.',
  );
  static const UiCopy micSilent = (
    'No sound seems to reach the microphone: make sure nothing covers it.',
    'Mikrofona ses gelmiyor gibi: üstünü bir şeyin örtmediğinden emin ol.',
  );
  static const UiCopy tooClose = (
    'The sound is loud enough to distort: move the phone a little farther away.',
    'Ses bozulacak kadar yüksek: telefonu biraz uzaklaştır.',
  );
  static const UiCopy appSound = (
    "The app's own sound is reaching the microphone: lower the app volume.",
    'Uygulamanın kendi sesi mikrofona giriyor: uygulama sesini kıs.',
  );
  static const UiCopy noisyRoom = (
    'The room is a bit noisy for me: move somewhere quieter.',
    'Ortam benim için biraz gürültülü: daha sessiz bir yere geç.',
  );
  static const UiCopy shortNotes = (
    'Fast or closely spaced notes are hard for me to pick out: play them one by one, clearly.',
    'Hızlı ya da birbirine yakın notaları ayırt etmek benim için zor: notaları tek tek ve net çal.',
  );
  static const UiCopy tooFar = (
    "I'm having trouble hearing the notes start: bring the phone closer to where you play.",
    'Notaların başladığını duymakta zorlanıyorum: telefonu çaldığın yere yaklaştır.',
  );
  static const UiCopy general = (
    "I can't hear you clearly: bring the phone a little closer.",
    'Seni net duyamıyorum: telefonu biraz yaklaştır.',
  );

  /// The label of the permission hint's action button. This is the pair the
  /// app already has for "Open phone settings" (see `TunerCopy.openSettings`), so
  /// it is not part of [all] and has no entry in `hearing-hints.json`.
  static const UiCopy openSettings = (
    'Open phone settings',
    'Telefon ayarlarını aç',
  );

  /// OST-150: the label of the live card's button for the silent-microphone
  /// and noisy-room hints. It names what happens (the run stops, the setup
  /// opens); the wizard is called "Setup" / "Kurulum" in the app. In [all].
  static const UiCopy stopAndCheckSetup = (
    'Stop and check the setup',
    'Durdur ve kurulumu kontrol et',
  );

  /// O2-116 S14: the way to own practice on the live card, and what the screen
  /// says once the run has stopped. In [all].
  static const UiCopy ownPractice = ('Practise on your own', 'Kendin çalış');
  static const UiCopy ownPracticeOn = (
    'The microphone is off and nothing is measured. Play the line on your own, as often as you like. This does not count against you.',
    'Mikrofon kapalı, hiçbir şey ölçülmüyor. Bölümü istediğin kadar kendi başına çal. Bu senin aleyhine sayılmaz.',
  );

  /// The text for [hint].
  static UiCopy forHint(HearingHint hint) => switch (hint) {
    HearingHint.permission => permission,
    HearingHint.micMode => micMode,
    HearingHint.headsetMic => headsetMic,
    HearingHint.micSilent => micSilent,
    HearingHint.tooClose => tooClose,
    HearingHint.appSound => appSound,
    HearingHint.noisyRoom => noisyRoom,
    HearingHint.shortNotes => shortNotes,
    HearingHint.tooFar => tooFar,
    HearingHint.general => general,
  };

  /// The ten hint texts, the button labels and the own-practice line, as in
  /// `content/ui/hearing-hints.json`.
  static const List<UiCopy> all = [
    stopAndCheckSetup,
    ownPractice,
    ownPracticeOn,
    permission,
    micMode,
    headsetMic,
    micSilent,
    tooClose,
    appSound,
    noisyRoom,
    shortNotes,
    tooFar,
    general,
  ];
}
