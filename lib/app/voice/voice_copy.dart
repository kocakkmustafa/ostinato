import '../ui_copy.dart';

/// O2-155 voice screen copy. The safety texts are those of
/// `voice-safety-answers-2026-12-23.md` (O2-152): written by us from published
/// advice, checked by no teacher, singer or doctor; no text may say otherwise.
/// Mirrored in `content/ui/voice.json`; see `test/ui_copy_catalog_test.dart`.
abstract final class VoiceCopy {
  static const UiCopy section = ('Voice screen', 'Ses ekranı');
  static const UiCopy open = ('Open the voice screen', 'Ses ekranını aç');
  static const UiCopy safetyV1 = (
    'Sing only while it feels easy. Stop for today if you feel pain, burning, dizziness or breathlessness, if your voice gets tired or turns hoarse, if your throat feels scratchy, or if singing takes more and more effort. Do not sing when you are ill or when your voice is hoarse or tired. Do not hold your breath, push or whisper. If a voice change lasts longer than two weeks or keeps coming back, see a doctor. If you have chest pain or trouble breathing, or if you faint, get emergency help. This app cannot hear strain and does not assess your voice.',
    'Yalnızca kolay geldiği sürece söyle. Ağrı, yanma, baş dönmesi ya da nefes darlığı hissedersen, sesin yorulur ya da kısılırsa, boğazın tahriş olmuş gibiyse veya söylemek gittikçe daha çok çaba istiyorsa bugünlük dur. Hastayken ya da sesin kısık veya yorgunken söyleme. Nefesini tutma, zorlama, fısıldama. Sesindeki değişiklik iki haftadan uzun sürerse ya da tekrar tekrar geri gelirse doktora git. Göğüs ağrın olursa, nefes almakta zorlanırsan ya da bayılırsan acil yardım al. Bu uygulama zorlanmayı duyamaz ve sesini değerlendirmez.',
  );
  static const UiCopy doctorList = (
    'Ask a doctor before you start if you have had a voice change for more than two weeks, a lump in your neck, trouble breathing or swallowing, a recent operation on your head, neck or chest, or a recent breathing tube; if a doctor or therapist is treating your voice or told you to rest it; if you have a heart, lung or balance problem; or if your voice is changing at the moment, for example because of hormone treatment.',
    'Şunlardan biri varsa başlamadan önce doktora danış: iki haftadan uzun süren ses değişikliği, boyunda şişlik, nefes alma ya da yutma güçlüğü, yakın zamanda baş, boyun ya da göğüs ameliyatı veya solunum tüpü; sesin bir doktor ya da terapist tarafından tedavi ediliyorsa veya dinlendirmen söylendiyse; kalp, akciğer ya da denge sorunun varsa; ya da sesin şu anda, örneğin hormon tedavisi yüzünden, değişiyorsa.',
  );
  static const UiCopy safetyV2 = (
    'Sing only notes that feel easy. If a note feels tight or needs a push, leave it out.',
    'Yalnızca kolay gelen notaları söyle. Bir nota sıkışık geliyorsa ya da zorlama istiyorsa onu atla.',
  );
  static const UiCopy safetyV2Range = (
    'Sing only notes that feel easy. If a note is not easy, leave it out and end the exercise there.',
    'Yalnızca kolay gelen notaları söyle. Bir nota kolay değilse onu atla ve alıştırmayı orada bitir.',
  );
  static const UiCopy safetyV3 = (
    'Loud here means the voice you use to talk to someone across a quiet room, not more. Never push and never shout. If you pushed, stop and rest your voice for 30 minutes. A softer version counts the same.',
    'Burada gür, sessiz bir odanın öbür ucundaki biriyle konuşurken kullandığın ses demektir, daha fazlası değil. Asla zorlama, asla bağırma. Zorladıysan dur ve sesini 30 dakika dinlendir. Daha yumuşak söylemek de aynı sayılır.',
  );
  static const UiCopy safetyV3Range = (
    'Loud here means the voice you use to talk to someone across a quiet room, not more. Never push and never shout. If you pushed, stop singing for today. A softer version counts the same.',
    'Burada gür, sessiz bir odanın öbür ucundaki biriyle konuşurken kullandığın ses demektir, daha fazlası değil. Asla zorlama, asla bağırma. Zorladıysan bugünlük şarkı söylemeyi bırak. Daha yumuşak söylemek de aynı sayılır.',
  );
  static const UiCopy safetyV4 = (
    'Breath length is not a contest. Take a breath whenever you want one. If you feel dizzy or short of breath, stop singing for today, sit or lie down and breathe normally. If you are still short of breath after a few minutes, get emergency help. If dizziness does not pass or comes back, see a doctor.',
    'Nefes uzunluğu yarış değildir. İstediğin zaman nefes al. Başın dönerse ya da nefesin daralırsa bugünlük söylemeyi bırak, otur ya da uzan ve normal nefes al. Birkaç dakika sonra nefesin hâlâ darsa acil yardım al. Baş dönmesi geçmezse ya da geri gelirse doktora git.',
  );
  static const UiCopy safetyV5 = (
    'Start light and slow. Get faster only when the slow version is easy. If your throat feels tight or your voice gets tired, stop singing for today.',
    'Hafif ve yavaş başla. Ancak yavaş hâli kolaysa hızlan. Boğazın sıkışırsa ya da sesin yorulursa bugünlük söylemeyi bırak.',
  );
  static const UiCopy introRead = ('I have read this', 'Bunu okudum');
  static const UiCopy introNone = (
    'None of these, or my doctor agreed',
    'Bunların hiçbiri yok ya da doktorum onay verdi',
  );
  static const UiCopy askAge = (
    'Are you {v0} or older?',
    '{v0} yaşında ya da daha büyük müsün?',
  );
  static const UiCopy ageKept = (
    'Only yes or no is kept, on this device.',
    'Yalnızca evet ya da hayır, bu cihazda saklanır.',
  );
  static const UiCopy yes = ('Yes', 'Evet');
  static const UiCopy no = ('No', 'Hayır');
  static const UiCopy underAge = (
    'Singing and humming tasks are for people aged {v0} or over. Reading, listening, rhythm and quiz lessons stay open to you.',
    'Söyleme ve mırıldanma görevleri {v0} yaş ve üzeri içindir. Okuma, dinleme, ritim ve soru dersleri sana açık.',
  );
  static const UiCopy askDay = (
    'Is your voice easy today, and do you feel well?',
    'Sesin bugün rahat mı ve kendini iyi hissediyor musun?',
  );
  static const UiCopy noOrUnsure = (
    'No, or I am not sure',
    'Hayır ya da emin değilim',
  );
  static const UiCopy closedUntil = (
    'Your voice rests now. Singing opens again: {v0}.',
    'Sesin şimdi dinleniyor. Söyleme yeniden açılır: {v0}.',
  );
  static const UiCopy restHow = (
    'To rest your voice, stay silent, or speak little and at an easy volume. Do not whisper. Instead of clearing your throat hard, swallow or sip water.',
    'Sesini dinlendirmek için sessiz kal ya da az ve rahat bir sesle konuş. Fısıldama. Boğazını sertçe temizlemek yerine yutkun ya da su yudumla.',
  );
  static const UiCopy easierAfter = (
    'After the rest, try once: lower, softer and shorter. If it happens again, stop for today.',
    'Aradan sonra bir kez dene: daha pes, daha yumuşak ve daha kısa. Yine olursa bugünlük dur.',
  );
  static const UiCopy seeDoctor = (
    'Chest pain, fainting or trouble breathing: get emergency help now. Severe pain or trouble swallowing: get medical help today. Dizziness or breathlessness that comes back, or a voice change that lasts longer than two weeks: please see a doctor.',
    'Göğüs ağrısı, bayılma ya da nefes güçlüğü: hemen acil yardım al. Şiddetli ağrı ya da yutma güçlüğü: bugün tıbbi yardım al. Geri gelen baş dönmesi ya da nefes darlığı veya iki haftadan uzun süren ses değişikliği: lütfen doktora git.',
  );
  static const UiCopy signalsFirst = (
    'First do the first lesson of this course, about when to stop. After it the hum opens.',
    'Önce bu kursun ne zaman durulacağını anlatan ilk dersini yap. Mırıldanma ondan sonra açılır.',
  );
  static const UiCopy needsPitch = (
    'This task starts from your own speaking pitch. Find it first in level 1, module 2.',
    'Bu görev kendi konuşma perdenden başlar. Önce onu 1. seviye 2. modülde bul.',
  );
  static const UiCopy needsRange = (
    'This task needs your comfortable range, measured in the last {v0} days. Measure it in level 1, module 3.',
    'Bu görev, son {v0} gün içinde ölçülmüş rahat aralığını ister. Onu 1. seviye 3. modülde ölç.',
  );
  static const UiCopy withoutSinging = (
    'Go on without singing',
    'Söylemeden devam et',
  );
  static const UiCopy withoutNote = (
    'Read the lesson and listen; it counts as done. You can come back to sing it later.',
    'Dersi oku ve dinle; yapılmış sayılır. Söylemek için sonra geri dönebilirsin.',
  );
  static const UiCopy withoutNoteQuestions = (
    'Read the lesson and listen, then pass its questions on the lesson page: after that it counts as done. You can come back to sing it later.',
    'Dersi oku ve dinle, sonra ders sayfasındaki soruları geç: ondan sonra yapılmış sayılır. Söylemek için sonra geri dönebilirsin.',
  );
  static const UiCopy askFeeling = ('How did that feel?', 'Nasıl hissettirdi?');
  static const UiCopy feltEasy = ('Easy', 'Kolay');
  static const UiCopy feltOneNote = (
    'One note was not easy',
    'Bir nota kolay gelmedi',
  );
  static const UiCopy feltTight = (
    'My throat felt tight, or I pushed',
    'Boğazım sıkıştı ya da zorladım',
  );
  static const UiCopy feltTired = ('My voice got tired', 'Sesim yoruldu');
  static const UiCopy feltSign = (
    'Pain, burning, dizzy, short of breath, hoarse or scratchy, or it got harder and harder',
    'Ağrı, yanma, baş dönmesi, nefes darlığı, kısıklık ya da boğazda tahriş, veya gittikçe zorlaştı',
  );
  static const UiCopy whichNote = (
    'Which note was not easy? It is left out for the rest of today.',
    'Hangi nota kolay gelmedi? Bugünün geri kalanında atlanır.',
  );
  static const UiCopy undo = ('I tapped by mistake', 'Elim kaydı, geri al');
  static const UiCopy start = ('Start singing', 'Söylemeye başla');
  static const UiCopy sample = ('Hear the sample', 'Örneği dinle');
  static const UiCopy ownOctave = (
    'Sing in your own octave. Breathe whenever you want; it never costs a note.',
    'Kendi oktavında söyle. İstediğin zaman nefes al; hiçbir notayı kaybettirmez.',
  );
  static const UiCopy getReady = ('Get ready…', 'Hazırlan…');
  static const UiCopy letGo = (
    'Let the note go and breathe.',
    'Notayı bırak ve nefes al.',
  );
  static const UiCopy onlyListen = (
    'Only listen here',
    'Burada yalnızca dinle',
  );
  static const UiCopy partSung = (
    'Today you sing {v0} of {v1} phrases, the ones inside your range. The sample plays them all.',
    'Bugün {v1} cümlenin aralığına sığan {v0} tanesini söylüyorsun. Örnek hepsini çalar.',
  );
  static const UiCopy octaveMoved = (
    'Phrases marked with an arrow moved by a whole octave to fit your range.',
    'Okla işaretli cümleler aralığına sığsın diye bir oktav taşındı.',
  );
  static const UiCopy ownWindow = (
    'Your notes today: {v0} to {v1}. Leave out every part and phrase that goes beyond them; that does not count against you.',
    'Bugünkü notaların: {v0} ile {v1} arası. Bunun dışına çıkan her bölümü ve cümleyi atla; bu sana eksi yazılmaz.',
  );
  static const UiCopy tooWide = (
    'This tune is wider than your saved range today. You can come back to it.',
    'Bu ezgi bugün kayıtlı aralığından geniş. Ona sonra dönebilirsin.',
  );
  static const UiCopy matched = (
    '{v0} of {v1} sung notes matched.',
    'Söylenen {v1} notanın {v0} tanesi tuttu.',
  );
  static const UiCopy measuredMatched = (
    '{v0} of {v1} measured notes matched.',
    'Ölçülen {v1} notanın {v0} tanesi tuttu.',
  );
  static const UiCopy notMeasured = (
    'Not measured: {v0}. The app cannot judge these notes. Mark the ones you sang well.',
    'Ölçülmedi: {v0}. Uygulama bu notaları değerlendiremiyor. İyi söylediklerini sen işaretle.',
  );
  static const UiCopy notMeasuredShort = (
    'Not measured: {v0}.',
    'Ölçülmedi: {v0}.',
  );
  static const UiCopy markNote = (
    'Note {v0}, not measured: I sang it well',
    '{v0}. nota, ölçülmedi: iyi söyledim',
  );
  static const UiCopy markAll = ('Mark all', 'Hepsini işaretle');
  static const UiCopy unmarkAll = ('Clear all marks', 'İşaretleri kaldır');
  static const UiCopy ownMarks = (
    'Marked by you: {v0} of {v1}. This is your own word, not a measurement.',
    'Senin işaretin: {v1} notanın {v0} tanesi. Bu senin beyanın, ölçüm değil.',
  );
  static const UiCopy passed = (
    'That matches the goal of this lesson.',
    'Bu, dersin hedefini tutuyor.',
  );
  static const UiCopy again = (
    'Not the goal of this lesson so far. Sing it again calmly or slower, or go on.',
    'Dersin hedefi şimdilik tutmadı. Sakince ya da daha yavaş yeniden söyle, istersen devam et.',
  );
  static const UiCopy notEnough = (
    'I could not hear enough to compare, so nothing counts against you. Move a little closer, or sing without the comparison.',
    'Karşılaştırmaya yetecek kadar duyamadım; hiçbir şey hata sayılmaz. Biraz yaklaş ya da karşılaştırmasız söyle.',
  );
  static const UiCopy noMic = (
    'Your voice cannot be followed here: this needs the built-in microphone, without headphones. You can still hear the sample and sing along softly; nothing is measured.',
    'Sesin burada izlenemiyor: bunun için kulaklıksız, dahili mikrofon gerekir. Yine de örneği dinleyip yumuşakça söyleyebilirsin; hiçbir şey ölçülmez.',
  );

  /// As `TunerCopy.phaseDenied`, with the button of this page ([start]).
  static const UiCopy micDenied = (
    'Microphone permission is missing. Tap “Start singing” and allow it when the phone asks. Lessons work without it.',
    'Mikrofon izni yok. “Söylemeye başla”ya dokun, telefon sorunca izin ver. Dersler mikrofonsuz da çalışır.',
  );
  static const UiCopy withoutMic = (
    'Sing without the microphone',
    'Mikrofonsuz söyle',
  );
  static const UiCopy click = ('Click', 'Klik');
  static const UiCopy hearDrone = (
    'Hear your part with the drone',
    'Partini dronla birlikte dinle',
  );
  static const UiCopy hearSecond = (
    'Hear your part with the accompaniment',
    'Partini eşlikle birlikte dinle',
  );
  static const UiCopy singDrone = (
    'Start the drone and sing',
    'Dronu başlat ve söyle',
  );
  static const UiCopy singSecond = (
    'Start the accompaniment and sing',
    'Eşliği başlat ve söyle',
  );
  static const UiCopy secondNote = (
    'The microphone is off then: nothing is measured. Compare by ear.',
    'O sırada mikrofon kapalıdır, hiçbir şey ölçülmez. Kulağınla karşılaştır.',
  );
  static const UiCopy hearDo = ('Hear do', "Do'yu dinle");
  static const UiCopy hearTried = (
    'Hear the line you just sang',
    'Az önce söylediğin satırı dinle',
  );
  static const UiCopy staffLabel = (
    'The line on the staff',
    'Porte üzerindeki satır',
  );
  static const UiCopy interval = (
    'Sing the starting note, then {v0} above it.',
    'Başlangıç notasını söyle, sonra onun üstünde {v0} söyle.',
  );
  static const UiCopy freeTask = (
    'Do the task of the lesson. The app shows your pitch line but does not judge it; compare yourself with the checklist.',
    'Dersin görevini yap. Uygulama ses çizgini gösterir ama yargılamaz; kontrol listesiyle kendini karşılaştır.',
  );
  static const UiCopy finish = ('I am done', 'Bitirdim');
  static const UiCopy slidesTask = (
    'Slide calmly at speaking volume or softer, and rest between slides. Finish after four.',
    'Konuşma sesinde ya da daha yumuşak, sakince kaydır; aralarda dinlen. Dörtten sonra bitir.',
  );
  static const UiCopy countOf = ('{v0} of {v1}', '{v0} / {v1}');
  static const UiCopy crackHint = (
    'The line jumped once. That is not a mistake: rest a few breaths, then make a smaller, lighter, slower slide.',
    'Çizgi bir kez sıçradı. Bu hata değil: birkaç nefes dinlen, sonra daha küçük, hafif ve yavaş kaydır.',
  );
  static const UiCopy noMoreSlides = (
    'No more slides today. Other easy singing may go on if everything else feels fine.',
    'Bugün başka kaydırma yok. Başka bir şey ters gelmiyorsa kolay söyleme sürebilir.',
  );
  static const UiCopy humsTask = (
    'Hum on “mm” three times at any pitch that is easy, about three seconds each. Rest in between.',
    'Kolay gelen herhangi bir perdede üç kez “mm” diye mırıldan, her biri üç saniye kadar. Aralarda dinlen.',
  );
  static const UiCopy speakingTask = (
    'Say “mm-hm” five times as if you agree with someone, at your normal speaking volume. Rest in between.',
    'Birine hak verir gibi, normal konuşma sesinle beş kez “mm-hm” de. Aralarda dinlen.',
  );
  static const UiCopy savedHere = (
    'Saved on this device: {v0}',
    'Bu cihaza kaydedildi: {v0}',
  );
  static const UiCopy heardTooFew = (
    'I heard too few clear sounds to save a pitch. Try again a little closer, or choose the note yourself.',
    'Perde kaydetmeye yetecek kadar net ses duyamadım. Biraz daha yakından yeniden dene ya da notayı kendin seç.',
  );
  static const UiCopy choosePitch = (
    'Choose the note nearest to your speaking voice',
    'Konuşma sesine en yakın notayı seç',
  );
  static const UiCopy useNote = ('Use this note', 'Bu notayı kullan');
  static const UiCopy measureDown = (
    'Low side today. Warm up for about three minutes with hums and small slides. Then hear each note and hum it softly for about two seconds.',
    'Bugün pes taraf. Üç dakika kadar mırıldanma ve küçük kaydırmalarla ısın. Sonra her notayı dinle ve iki saniye kadar yumuşakça mırıldan.',
  );
  static const UiCopy measureUp = (
    'High side today. Warm up for about three minutes with hums and small slides. Then hear each note and hum it softly for about two seconds.',
    'Bugün tiz taraf. Üç dakika kadar mırıldanma ve küçük kaydırmalarla ısın. Sonra her notayı dinle ve iki saniye kadar yumuşakça mırıldan.',
  );
  static const UiCopy noteEasy = (
    'It was easy: next note',
    'Kolaydı: sonraki nota',
  );
  static const UiCopy noteNotEasy = (
    'Not easy, cracked or breathy: stop here',
    'Kolay değildi, çatladı ya da nefesliydi: burada dur',
  );
  static const UiCopy measuredToday = (
    'One direction a day. Come back another day for the next one.',
    'Günde tek yön. Diğeri için başka bir gün gel.',
  );
  static const UiCopy fastRest = (
    'Five runs in a row are enough. Rest for a minute.',
    'Art arda beş tekrar yeter. Bir dakika dinlen.',
  );
  static const UiCopy unreadable = (
    'The data kept for singing on this device cannot be read or saved, so singing stays closed here. Check that the phone has free space, update the app and try again.',
    'Söyleme için bu cihazda tutulan bilgiler okunamıyor ya da kaydedilemiyor; bu yüzden söyleme burada kapalı kalır. Telefonda boş yer olduğunu denetle, uygulamayı güncelle ve yeniden dene.',
  );
  static const UiCopy lineLabel = (
    'Pitch line: your voice against the notes of the line',
    'Ses çizgisi: satırdaki notalara göre sesin',
  );

  /// Settings, while the voice course is closed: the ear course asks too.
  static const UiCopy resetAgeToo = (
    'Your answer to the age question for singing is deleted too.',
    'Söyleme görevlerindeki yaş sorusuna verdiğin yanıt da silinir.',
  );
  static const UiCopy openFirst = (
    'Open the voice screen first, or go on there without singing.',
    'Önce ses ekranını aç ya da orada söylemeden devam et.',
  );

  /// What `voiceProven` of the judge lets through; the start is never judged.
  static const UiCopy measuresSome = (
    'The app can measure only some sung notes, mostly low ones. It does not measure when you start a note. Where it cannot measure, the screen says so and you mark the note yourself.',
    'Uygulama söylediğin notaların yalnızca bir kısmını, çoğunlukla pes olanları ölçebilir. Notaya ne zaman girdiğini ölçmez. Ölçemediği yerde ekran bunu söyler ve notayı sen işaretlersin.',
  );
  static const UiCopy banner = (
    'You sing this lesson on the voice screen. It shows your pitch line and asks how it felt; it cannot hear strain.',
    'Bu dersi ses ekranında söylersin. Ekran ses çizgini gösterir ve nasıl hissettirdiğini sorar; zorlanmayı duyamaz.',
  );

  static const List<UiCopy> all = [
    measuredMatched,
    notMeasured,
    notMeasuredShort,
    markNote,
    markAll,
    unmarkAll,
    ownMarks,
    section,
    open,
    safetyV1,
    doctorList,
    safetyV2,
    safetyV2Range,
    safetyV3,
    safetyV3Range,
    safetyV4,
    safetyV5,
    introRead,
    introNone,
    askAge,
    ageKept,
    yes,
    no,
    underAge,
    askDay,
    noOrUnsure,
    closedUntil,
    restHow,
    easierAfter,
    seeDoctor,
    signalsFirst,
    needsPitch,
    needsRange,
    withoutSinging,
    withoutNote,
    withoutNoteQuestions,
    askFeeling,
    feltEasy,
    feltOneNote,
    feltTight,
    feltTired,
    feltSign,
    whichNote,
    undo,
    start,
    sample,
    ownOctave,
    getReady,
    letGo,
    onlyListen,
    partSung,
    octaveMoved,
    ownWindow,
    tooWide,
    matched,
    passed,
    again,
    notEnough,
    noMic,
    micDenied,
    withoutMic,
    click,
    hearDrone,
    hearSecond,
    singDrone,
    singSecond,
    secondNote,
    hearDo,
    hearTried,
    staffLabel,
    interval,
    freeTask,
    finish,
    slidesTask,
    countOf,
    crackHint,
    noMoreSlides,
    humsTask,
    speakingTask,
    savedHere,
    heardTooFew,
    choosePitch,
    useNote,
    measureDown,
    measureUp,
    noteEasy,
    noteNotEasy,
    measuredToday,
    fastRest,
    unreadable,
    lineLabel,
    resetAgeToo,
    openFirst,
    banner,
    measuresSome,
  ];
}
