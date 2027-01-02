import '../ui_copy.dart';

/// The words of the correction: what is spoken after a take, the notes beside
/// the played ones, the sound check and the "heard wrong" report. Drafts until
/// the founder has read them (`NOT_APPROVED.md`); the switch
/// `ostinatoCorrectionAvailable` stays off until then. The early, late and
/// missed-beat sentences are those of the listen-try-fix card.
abstract final class CorrectionCopy {
  static const UiCopy otherNote = (
    'Bar {v0}: I expected {v1} and heard {v2}. Play that bar slowly and let each note ring.',
    'Ölçü {v0}: {v1} bekliyordum, {v2} duydum. O ölçüyü yavaş çal ve her notanın tınlamasına izin ver.',
  );
  static const UiCopy octaveHigher = (
    'Bar {v0}: {v1} sounded an octave higher. Check where you played it, then try again.',
    'Ölçü {v0}: {v1} bir oktav tiz duyuldu. Nerede çaldığına bak, sonra tekrar dene.',
  );
  static const UiCopy octaveLower = (
    'Bar {v0}: {v1} sounded an octave lower. Check where you played it, then try again.',
    'Ölçü {v0}: {v1} bir oktav pes duyuldu. Nerede çaldığına bak, sonra tekrar dene.',
  );
  static const UiCopy offPitch = (
    'Bar {v0}: {v1} sounded a little off. Check the tuning, then try again.',
    'Ölçü {v0}: {v1} biraz kaymış duyuldu. Akordu kontrol edip tekrar dene.',
  );
  static const UiCopy sayAloud = ('Say it aloud', 'Sesli söyle');
  static const UiCopy noVoice = (
    'This phone has no voice for your language, so the words are only shown.',
    'Bu telefonda dilin için ses yok; söz yalnız yazıyla gösteriliyor.',
  );

  static const UiCopy compareTitle = (
    'Written and heard',
    'Yazılan ve duyulan',
  );
  static const UiCopy compareLegend = (
    'Top: the written note. Bottom: what I heard.',
    'Üstte yazılan nota, altta duyduğum.',
  );
  static const UiCopy compareUnclear = (
    'I could not hear this take clearly enough to compare.',
    'Bu denemeyi karşılaştıracak kadar net duyamadım.',
  );
  static const UiCopy noteSame = (
    'Bar {v0}: {v1}, heard as written',
    'Ölçü {v0}: {v1}, yazıldığı gibi duyuldu',
  );
  static const UiCopy noteDifferent = (
    'Bar {v0}: written {v1}, heard {v2}',
    'Ölçü {v0}: yazılan {v1}, duyulan {v2}',
  );
  static const UiCopy noteUnheard = (
    'Bar {v0}: {v1}, could not hear',
    'Ölçü {v0}: {v1}, duyamadım',
  );
  static const UiCopy beat = ('beat', 'vuruş');
  static const UiCopy early = ('early', 'erken');
  static const UiCopy late = ('late', 'geç');
  static const UiCopy beatOnTime = (
    'Bar {v0}: beat on time',
    'Ölçü {v0}: vuruş zamanında',
  );
  static const UiCopy beatEarly = (
    'Bar {v0}: beat early',
    'Ölçü {v0}: vuruş erken',
  );
  static const UiCopy beatLate = (
    'Bar {v0}: beat late',
    'Ölçü {v0}: vuruş geç',
  );
  static const UiCopy beatUnheard = (
    'Bar {v0}: beat, could not hear',
    'Ölçü {v0}: vuruş, duyamadım',
  );

  static const UiCopy report = (
    'That is not what I played',
    'Çaldığım bu değildi',
  );
  static const UiCopy reportCopied = (
    'Copied. Nothing was sent and there is no sound in it. You can paste it where you like.',
    'Kopyalandı. Hiçbir şey gönderilmedi, içinde ses yok. İstediğin yere yapıştırabilirsin.',
  );

  static const UiCopy checkTitle = ('Check the sound', 'Sesi kontrol et');
  static const UiCopy checkOffer = (
    'Before you start, check that the app can hear you.',
    'Başlamadan önce uygulamanın seni duyabildiğini kontrol et.',
  );
  static const UiCopy checkStart = ('Start the check', 'Kontrole başla');
  static const UiCopy checkQuiet = (
    'Stay quiet for a moment.',
    'Bir an sessiz kal.',
  );
  static const UiCopy checkPlay = ('Now play one note.', 'Şimdi bir nota çal.');
  static const UiCopy checkReady = (
    'I can hear you. You can start.',
    'Seni duyuyorum. Başlayabilirsin.',
  );
  static const UiCopy micNotAllowed = (
    'The microphone is not allowed.',
    'Mikrofon izni verilmemiş.',
  );
  static const UiCopy nothingHeard = (
    'I did not hear a note. Bring the phone closer and try again.',
    'Bir nota duymadım. Telefonu yaklaştırıp tekrar dene.',
  );
  static const UiCopy roomLoud = (
    'The room is loud. Move somewhere quieter if you can.',
    'Oda gürültülü. Yapabiliyorsan daha sessiz bir yere geç.',
  );
  static const UiCopy roomSomeNoise = (
    'There is some noise in the room.',
    'Odada biraz gürültü var.',
  );
  static const UiCopy bluetooth = (
    'Bluetooth audio adds delay.',
    'Bluetooth ses gecikme ekler.',
  );
  static const UiCopy noHeadphones = (
    'Headphones are recommended, not required.',
    'Kulaklık önerilir, zorunlu değil.',
  );
  static const UiCopy checkFailed = (
    'The check could not finish. Try again.',
    'Kontrol tamamlanamadı. Tekrar dene.',
  );

  static const List<UiCopy> all = [
    otherNote,
    octaveHigher,
    octaveLower,
    offPitch,
    sayAloud,
    noVoice,
    compareTitle,
    compareLegend,
    compareUnclear,
    noteSame,
    noteDifferent,
    noteUnheard,
    beat,
    early,
    late,
    beatOnTime,
    beatEarly,
    beatLate,
    beatUnheard,
    report,
    reportCopied,
    checkTitle,
    checkOffer,
    checkStart,
    checkQuiet,
    checkPlay,
    checkReady,
    micNotAllowed,
    nothingHeard,
    roomLoud,
    roomSomeNoise,
    bluetooth,
    noHeadphones,
    checkFailed,
  ];
}
