import '../ui_copy.dart';

/// O2-158 texts of the parts of the level tests and checkpoints. Mirrored in
/// `content/ui/voice-parts.json`; see `test/ui_copy_catalog_test.dart`.
abstract final class VoicePartsCopy {
  static const UiCopy intro = (
    'Each part passes on its own and is then kept on this device. Take the parts in any order, on different days if you like.',
    'Her bölüm tek başına geçilir ve sonra bu cihazda saklanır. Bölümleri istediğin sırayla, istersen farklı günlerde yap.',
  );
  static const UiCopy partOf = ('Part {v0}: {v1}', '{v0}. bölüm: {v1}');
  static const UiCopy statusKept = ('Passed and kept', 'Geçildi ve saklandı');
  static const UiCopy statusOpen = ('Still open', 'Geçilmeyi bekliyor');
  static const UiCopy openPart = ('Open this part', 'Bu bölümü aç');
  static const UiCopy choose = (
    'Choose a piece you know:',
    'Bildiğin bir parça seç:',
  );
  static const UiCopy allKept = (
    'All parts are passed.',
    'Bütün bölümler geçildi.',
  );
  static const UiCopy allDone = (
    'All parts are done.',
    'Bütün bölümler tamamlandı.',
  );
  static const UiCopy startOver = (
    'Clear the kept parts and start again',
    'Saklanan bölümleri sil ve baştan başla',
  );
  static const UiCopy kept = (
    'This part is passed. It is kept on this device.',
    'Bu bölüm geçildi. Bu cihazda saklandı.',
  );
  static const UiCopy keptOwnWord = (
    'This part is done, on your own word. It is kept on this device.',
    'Bu bölüm senin beyanınla tamamlandı. Bu cihazda saklandı.',
  );
  static const UiCopy markToKeep = (
    'Mark the notes you sang well. The part is kept once enough are marked.',
    'İyi söylediğin notaları işaretle. Yeterince nota işaretlenince bölüm saklanır.',
  );
  static const UiCopy statusOwnWord = (
    'Done on your own word and kept',
    'Senin beyanınla tamamlandı ve saklandı',
  );
  static const UiCopy notYet = (
    'This part is still open. Sing it again calmly, or take another part first.',
    'Bu bölüm geçilmeyi bekliyor. Sakince yeniden söyle ya da önce başka bir bölümü yap.',
  );
  static const UiCopy blockedToday = (
    'A note of this part is left out for today, so the part cannot pass with these notes. You can take another part now, or try this one again tomorrow.',
    'Bu bölümün bir notası bugünlük atlanıyor; bu yüzden bölüm bu notalarla geçilemez. Şimdi başka bir bölümü yapabilir ya da bunu yarın yeniden deneyebilirsin.',
  );
  static const UiCopy needsMic = (
    'Without the microphone nothing is compared, so this part stays open.',
    'Mikrofon olmadan karşılaştırma yapılmaz; bu yüzden bu bölüm açık kalır.',
  );
  static const UiCopy intervalDown = (
    'Sing the starting note, then {v0} below it.',
    'Başlangıç notasını söyle, sonra onun altında {v0} söyle.',
  );
  static const UiCopy yourNotes = (
    'The notes of this scale for you: {v0}',
    'Bu dizinin sana uyan notaları: {v0}',
  );

  // Titles ------------------------------------------------------------------

  static const UiCopy matching = ('Pitch matching', 'Sesi tutturma');
  static const UiCopy scale = ('Major scale', 'Majör dizi');
  static const UiCopy holding = ('Two held notes', 'İki uzun nota');
  static const UiCopy melody = ('A new melody', 'Yeni bir ezgi');
  static const UiCopy arpeggio = ('Arpeggio', 'Arpej');
  static const UiCopy intervals = ('Intervals', 'Aralıklar');
  static const UiCopy dynamics = (
    'Rhythm with p and f',
    'p ve f işaretli ritim',
  );
  static const UiCopy echo = ('Melody echo', 'Ezgi yankısı');
  static const UiCopy piece = ('A piece', 'Bir parça');
  static const UiCopy ode = (
    'Ode to Joy, sixteen bars',
    'Neşeye Övgü, on altı ölçü',
  );
  static const UiCopy minor = (
    'Minor scale and arpeggio',
    'Minör dizi ve arpej',
  );
  static const UiCopy register = (
    'Across the break',
    'Geçiş bölgesinden geçiş',
  );
  static const UiCopy sight = ('Sight-singing', 'Deşifre');
  static const UiCopy articulation = ('Articulation', 'Artikülasyon');
  static const UiCopy range = ('Range and a held note', 'Menzil ve uzun nota');
  static const UiCopy pentatonic = ('Pentatonic scale', 'Pentatonik dizi');
  static const UiCopy majorPentatonic = (
    'Major pentatonic scale',
    'Majör pentatonik dizi',
  );
  static const UiCopy minorPentatonic = (
    'Minor pentatonic scale',
    'Minör pentatonik dizi',
  );
  static const UiCopy improvisation = ('Improvisation', 'Doğaçlama');
  static const UiCopy melisma = ('Runs', 'Koşular');
  static const UiCopy harmony = ('Second voice', 'İkinci ses');
  static const UiCopy song = ('A song', 'Bir şarkı');
  static const UiCopy vocalise = ('A vocalise', 'Bir vokaliz');
  static const UiCopy firstPiece = ('First piece', 'Birinci parça');
  static const UiCopy secondPiece = ('Second piece', 'İkinci parça');

  // What to do --------------------------------------------------------------

  static const UiCopy doMatching = (
    'Hear each of the 8 notes, then sing it back for about two seconds. 6 of 8 pass.',
    '8 notanın her birini dinle, sonra iki saniye kadar geri söyle. 8 notada 6 yeter.',
  );
  static const UiCopy doWithClick = (
    'Sing the line with the click, one note after the other.',
    'Satırı klikle, notaları sırayla söyle.',
  );
  static const UiCopy doHolding = (
    'Hear each note, then hold it for 3 seconds. Keep the pitch line as flat as you can.',
    'Her notayı dinle, sonra 3 saniye tut. Ses çizgisini olabildiğince düz tut.',
  );
  static const UiCopy doMelody = (
    'A new line of eight bars. Listen to it, then sing it on "la".',
    'Sekiz ölçülük yeni bir satır. Dinle, sonra "la" ile söyle.',
  );
  static const UiCopy doIntervals = (
    'Hear the starting note, then sing it and the named interval. 6 of 8 pass.',
    'Başlangıç notasını dinle, sonra onu ve adı yazan aralığı söyle. 8 taneden 6 yeter.',
  );
  static const UiCopy doDynamics = (
    'A new line of eight bars, sung on "la". Sing p softly and f a little stronger; you judge the loudness by ear.',
    'Sekiz ölçülük yeni bir satır, "la" ile. p yerlerini yumuşak, f yerlerini biraz daha güçlü söyle; gürlüğü kulağınla sen değerlendirirsin.',
  );
  static const UiCopy doEcho = (
    'Hear each two-bar melody, then sing it back on "la". 2 of 3 pass.',
    'İki ölçülük her ezgiyi dinle, sonra "la" ile geri söyle. 3 ezgide 2 yeter.',
  );
  static const UiCopy doPiece = (
    'Listen to the sample, then sing the piece on "la" at its tempo.',
    'Örneği dinle, sonra parçayı kendi temposunda "la" ile söyle.',
  );
  static const UiCopy doMinor = (
    'Two lines with the click: first the natural minor scale, then the minor arpeggio.',
    'Klikle iki satır: önce doğal minör dizi, sonra minör arpej.',
  );
  static const UiCopy doRegister = (
    'First 1-5-1 four times, then a melody of eight bars. Keep it light where your voice changes.',
    'Önce dört kez 1-5-1, sonra sekiz ölçülük bir ezgi. Sesinin değiştiği yerde hafif söyle.',
  );
  static const UiCopy doSight = (
    'Read the new line on the staff before you start. It is not played before your try; you can hear do.',
    'Başlamadan önce portedeki yeni satırı oku. Sen denemeden önce çalınmaz; do sesini dinleyebilirsin.',
  );
  static const UiCopy doArticulation = (
    'A new line of eight bars with slurs, dots and accents, on "la". You judge these by ear; the app compares the notes it can measure.',
    'Bağ, nokta ve vurgu işaretli sekiz ölçülük yeni bir satır, "la" ile. Bunları kulağınla sen değerlendirirsin; uygulama ölçebildiği notaları karşılaştırır.',
  );
  static const UiCopy doRange = (
    'First the line with the click, then one note held for 4 seconds.',
    'Önce klikle satır, sonra 4 saniye tutulan bir nota.',
  );
  static const UiCopy doImprovisation = (
    'Sing about eight bars of your own with only these notes. A self-check: the app does not judge your notes. Tap "I am done" at the end.',
    'Yalnızca bu notalarla kendi ezginden sekiz ölçü kadar söyle. Öz-kontroldür: uygulama notalarını yargılamaz. Bitince "Bitirdim"e dokun.',
  );
  static const UiCopy doChorus = (
    'Sing one chorus of twelve bars of your own with only these notes. A self-check: the app does not judge your notes. Tap "I am done" at the end.',
    'Yalnızca bu notalarla kendi ezginden on iki ölçülük bir bölüm söyle. Öz-kontroldür: uygulama notalarını yargılamaz. Bitince "Bitirdim"e dokun.',
  );
  static const UiCopy doMelisma = (
    'A new line of eight bars with runs, on "ah". Start slowly; a slower tempo passes too.',
    'Koşuları olan sekiz ölçülük yeni bir satır, "a" ile. Yavaş başla; daha yavaş tempo da geçer.',
  );
  static const UiCopy doHarmony = (
    'The app plays the upper voice and you sing the lower one. A self-check: the microphone is off, so compare by ear.',
    'Uygulama üst sesi çalar, sen alt sesi söylersin. Öz-kontroldür: mikrofon kapalıdır, kulağınla karşılaştır.',
  );
  static const UiCopy doVocalise = (
    'Listen to the sample, then sing the vocalise on "ah" at its tempo.',
    'Örneği dinle, sonra vokalizi kendi temposunda "a" ile söyle.',
  );

  static const List<UiCopy> all = [
    allDone,
    markToKeep,
    statusOwnWord,
    intro,
    partOf,
    statusKept,
    statusOpen,
    openPart,
    choose,
    allKept,
    startOver,
    kept,
    keptOwnWord,
    notYet,
    blockedToday,
    needsMic,
    intervalDown,
    yourNotes,
    matching,
    scale,
    holding,
    melody,
    arpeggio,
    intervals,
    dynamics,
    echo,
    piece,
    ode,
    minor,
    register,
    sight,
    articulation,
    range,
    pentatonic,
    majorPentatonic,
    minorPentatonic,
    improvisation,
    melisma,
    harmony,
    song,
    vocalise,
    firstPiece,
    secondPiece,
    doMatching,
    doWithClick,
    doHolding,
    doMelody,
    doIntervals,
    doDynamics,
    doEcho,
    doPiece,
    doMinor,
    doRegister,
    doSight,
    doArticulation,
    doRange,
    doImprovisation,
    doChorus,
    doMelisma,
    doHarmony,
    doVocalise,
  ];
}
