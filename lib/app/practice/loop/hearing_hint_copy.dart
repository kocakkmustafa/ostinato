import '../../ui_copy.dart';
import 'hearing_hint.dart';

/// OST-078 copy: the recovery hint for "could not hear" notes. Neutral, never
/// a verdict and never about the learner's playing: no "wrong", no numbers,
/// no percentages, no promise words, at most two suggestions per hint. The
/// microphone and room hints may point at "check the setup" (stop the run
/// first: the setup wizard needs the microphone). EN/TR source pairs; the
/// same pairs are in `content/ui/hearing-hints.json`, their message ids in
/// `lib/app/app_message_ids.dart` and the 14 catalogs hold the translations.
abstract final class HearingHintCopy {
  static const UiCopy permission = (
    "Microphone access is off, so I can't hear you. You can allow it in Settings.",
    'Mikrofon erişimi kapalı, bu yüzden seni duyamıyorum. Ayarlar’dan izin verebilirsin.',
  );
  static const UiCopy micMode = (
    'Voice Isolation or a Bluetooth microphone may be filtering your instrument out: set Mic Mode to Standard in Control Center · or turn off Bluetooth.',
    'Ses Yalıtımı ya da Bluetooth mikrofonu enstrümanını süzüyor olabilir: Denetim Merkezi’nde Mikrofon Modu’nu Standart yap · ya da Bluetooth’u kapat.',
  );
  static const UiCopy headsetMic = (
    "A headset microphone is in use, and the phone's own microphone hears you better · unplug the headset or turn off Bluetooth.",
    'Kulaklık mikrofonu kullanılıyor; telefonun kendi mikrofonu seni daha iyi duyar · kulaklığı çıkar ya da Bluetooth’u kapat.',
  );
  static const UiCopy micSilent = (
    'No sound seems to reach the microphone: make sure nothing covers it · if you like, stop here and check the setup.',
    'Mikrofona ses gelmiyor gibi: üstünü bir şeyin örtmediğinden emin ol · istersen durdurup kurulumu kontrol et.',
  );
  static const UiCopy tooClose = (
    'The sound is loud enough to distort: move the phone a little farther away · or play a bit softer.',
    'Ses bozulacak kadar yüksek: telefonu biraz uzaklaştır · ya da biraz daha yumuşak çal.',
  );
  static const UiCopy appSound = (
    "The app's own sound is reaching the microphone: lower the app volume · or use headphones.",
    'Uygulamanın kendi sesi mikrofona giriyor: uygulama sesini kıs · ya da kulaklık tak.',
  );
  static const UiCopy noisyRoom = (
    'The room is a bit noisy for me: move somewhere quieter · if you like, stop here and check the setup.',
    'Ortam benim için biraz gürültülü: daha sessiz bir yere geç · istersen durdurup kurulumu kontrol et.',
  );
  static const UiCopy shortNotes = (
    'Fast or closely spaced notes are hard for me to pick out: play them one by one, clearly · or lower the tempo if you like.',
    'Hızlı ya da birbirine yakın notaları ayırt etmek benim için zor: notaları tek tek ve net çal · istersen tempoyu düşür.',
  );
  static const UiCopy tooFar = (
    "I'm having trouble hearing the notes start: bring the phone closer to where you play · point its microphone toward the sound.",
    'Notaların başladığını duymakta zorlanıyorum: telefonu çaldığın yere yaklaştır · telefonun mikrofonunu sese doğru tut.',
  );
  static const UiCopy general = (
    "I can't hear you clearly: bring the phone a little closer · lower the app volume.",
    'Seni net duyamıyorum: telefonu biraz yaklaştır · uygulama sesini kıs.',
  );

  /// The label of the permission hint's action button. This is the pair the
  /// app already has for "Open Settings" (see `TunerCopy.openSettings`), so
  /// it is not part of [all] and has no entry in `hearing-hints.json`.
  static const UiCopy openSettings = ('Open Settings', 'Ayarları aç');

  /// OST-150: the label of the live card's button for the silent-microphone
  /// and noisy-room hints. It names what happens (the run stops, the setup
  /// opens); the wizard is called "Setup" / "Kurulum" in the app. In [all].
  static const UiCopy stopAndCheckSetup = (
    'Stop and check the setup',
    'Durdur ve kurulumu kontrol et',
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

  /// The ten hint texts and the setup button label, as listed in
  /// `content/ui/hearing-hints.json`.
  static const List<UiCopy> all = [
    stopAndCheckSetup,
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
