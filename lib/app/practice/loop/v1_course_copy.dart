import '../../ostinato_release_policy.dart';
import '../../ui_copy.dart';
import 'v1_course_catalog.dart';

/// Full v1 guitar course copy (course screen + lesson reader). Mirrored in
/// `content/ui/v1-course.json`; see `test/ui_copy_catalog_test.dart`.
/// "Measured" and "self-reported" are never the same word.
abstract final class V1CourseCopy {
  static const UiCopy title = ('Guitar course', 'Gitar kursu');
  static const UiCopy earTitle = ('Ear training course', 'Kulak eğitimi kursu');
  static const UiCopy earIntro = (
    'The ear training course has {v0} lessons and {v1} level tests, by level and module. Drills run on the screen and check your answers; clapping lessons listen to your claps. Singing is not measured: you check it yourself and it is saved as "practised by myself". A module opens when the checkpoint of the module before is cleared; inside a module, take the lessons in any order.',
    'Kulak eğitimi kursunda {v0} ders ve {v1} seviye testi var, seviye ve modüle göre. Alıştırmalar ekranda çalışır ve cevaplarını kontrol eder; alkış dersleri alkışlarını dinler. Şarkı söyleme ölçülmez: kendin kontrol edersin ve "kendim çalıştım" olarak kaydedilir. Bir modül, önceki modülün geçiş dersi tamamlanınca açılır; modül içinde dersleri istediğin sırayla al.',
  );

  /// Shown only while [ostinatoVoiceAvailable] is true (`docs/openings/README.md`).
  static const UiCopy voiceTitle = ('Voice course', 'Ses (vokal) kursu');

  static const UiCopy voiceIntro = (
    'The voice course has {v0} lessons and {v1} level tests, by level and module. In the singing and humming tasks the microphone listens to your voice; they are for people aged 18 or over, and you can go on without singing. The other lessons are for reading, listening, clapping or on-screen questions. A module opens when the checkpoint of the module before is cleared; inside a module, take the lessons in any order.',
    'Ses kursunda {v0} ders ve {v1} seviye testi var, seviye ve modüle göre. Söyleme ve mırıldanma görevlerinde mikrofon sesini dinler; bu görevler 18 yaş ve üzeri içindir ve söylemeden de devam edebilirsin. Diğer dersler okuma, dinleme, alkış ya da ekran sorularıyla yapılır. Bir modül, önceki modülün geçiş dersi tamamlanınca açılır; modül içinde dersleri istediğin sırayla al.',
  );

  /// Shown only while [ostinatoPianoAvailable] is true (`docs/openings/README.md`).
  static const UiCopy pianoTitle = ('Piano course', 'Piyano kursu');

  static const UiCopy pianoIntro = (
    'The piano course has {v0} lessons and {v1} level tests, by level and module. Playing lessons are done at your own piano: the page of each line says whether the app can check it. The others use on-screen questions or your own check; your own check is saved as "practised by myself", not as measured. A module opens when the checkpoint of the module before is cleared; inside a module, take the lessons in any order.',
    'Piyano kursunda {v0} ders ve {v1} seviye testi var, seviye ve modüle göre. Çalma derslerini kendi piyanonda yaparsın: her satırın sayfası, uygulamanın onu denetleyip denetleyemeyeceğini söyler. Diğerleri ekran soruları ya da kendi kontrolünle yapılır; kendi kontrolün ölçülmüş değil "kendim çalıştım" olarak kaydedilir. Bir modül, önceki modülün geçiş dersi tamamlanınca açılır; modül içinde dersleri istediğin sırayla al.',
  );
  static const UiCopy intro = (
    'The guitar course has {v0} lessons and {v1} level tests, by level and module. Lessons with the microphone listen to what you play. The others use on-screen questions, the tuner or your own check; your own check is saved as "practised by myself", not as measured. A module opens when the checkpoint of the module before is cleared; inside a module, take the lessons in any order.',
    'Gitar kursunda {v0} ders ve {v1} seviye testi var, seviye ve modüle göre. Mikrofonlu dersler çaldığını dinler. Diğerleri ekran soruları, akort aleti ya da kendi kontrolünle yapılır; kendi kontrolün ölçülmüş değil "kendim çalıştım" olarak kaydedilir. Bir modül, önceki modülün geçiş dersi tamamlanınca açılır; modül içinde dersleri istediğin sırayla al.',
  );

  /// The `{v0}` lessons and `{v1}` level tests of [intro] / [earIntro]
  /// (decision H-19: "N lessons and M level tests", never one summed total).
  /// The catalogue length counts the level tests too, so they are split out
  /// here, from the loaded catalogue (no typed number).
  static Map<String, Object?> introValues(V1CourseCatalog catalog) {
    final tests = catalog.units
        .where((u) => u.isTest)
        .fold<int>(0, (sum, u) => sum + u.lessons.length);
    return {'v0': catalog.lessons.length - tests, 'v1': tests};
  }

  static const UiCopy levelTitle = ('Level {v0}', 'Seviye {v0}');
  static const UiCopy levelProgress = (
    '{v0} of {v1} done',
    '{v1} dersten {v0} tamam',
  );

  /// Added to a done count when some of it is the learner's own report
  /// (O2-096): `4 of 13 done · 2 by yourself`.
  static const UiCopy ownCount = (
    '{v0} by yourself',
    '{v0} tanesini kendin çalıştın',
  );
  static const UiCopy moduleTitle = ('Module {v0}', 'Modül {v0}');
  static const UiCopy trackAcoustic = (
    'Module {v0} · Acoustic track',
    'Modül {v0} · Akustik kol',
  );
  static const UiCopy trackElectric = (
    'Module {v0} · Electric track',
    'Modül {v0} · Elektro kol',
  );
  static const UiCopy levelTest = ('Level {v0} test', 'Seviye {v0} testi');
  static const UiCopy levelTestAcoustic = (
    'Level {v0} test · Acoustic track',
    'Seviye {v0} testi · Akustik kol',
  );
  static const UiCopy levelTestElectric = (
    'Level {v0} test · Electric track',
    'Seviye {v0} testi · Elektro kol',
  );
  static const UiCopy unitLocked = (
    'Locked · clear the checkpoint before',
    'Kilitli · önceki geçiş dersini tamamla',
  );
  static const UiCopy unitOpen = (
    'Open · {v0} of {v1} done',
    'Açık · {v1} dersten {v0} tamam',
  );
  static const UiCopy unitNotMeasured = (
    'Open · checkpoint not measured · {v0} of {v1} done',
    'Açık · geçiş dersi ölçülmedi · {v1} dersten {v0} tamam',
  );
  static const UiCopy notMeasuredNote = (
    'Not measured: this module opened after a checkpoint this build cannot measure yet, which you practised as a self-check.',
    'Ölçülmedi: bu modül, bu sürümün henüz ölçemediği ve senin öz-kontrolle çalıştığın bir geçiş dersinden sonra açıldı.',
  );

  /// [notMeasuredNote] when the checkpoint was passed by answers.
  static const UiCopy answeredNote = (
    'This module opened because you passed the questions of the checkpoint before it; the playing or singing part was not measured.',
    'Bu modül, önceki geçiş dersinin sorularını geçtiğin için açıldı; çalma ya da söyleme bölümü ölçülmedi.',
  );

  // Availability chips.
  static const UiCopy chipMeasured = (
    'With the microphone',
    'Mikrofonla ölçülür',
  );
  static const UiCopy chipTuner = ('Tuner', 'Akort aleti');
  static const UiCopy chipSelfCheck = (
    'Self-check · no mic feedback in this lesson',
    'Öz-kontrol · bu derste mikrofon geri bildirimi yok',
  );
  static const UiCopy chipSelfCheckLesson = ('Self-check', 'Öz-kontrol');
  static const UiCopy chipCamera = (
    'Checklist · no camera check in this lesson',
    'Kontrol listesi · bu derste kamera kontrolü yok',
  );

  /// [chipDrill] once the lesson's drill runs in this build.
  static const UiCopy chipDrillReady = ('On-screen drill', 'Ekran alıştırması');
  static const UiCopy chipDrill = (
    'Reading · no on-screen exercise in this lesson',
    'Okuma · bu derste ekran alıştırması yok',
  );
  static const UiCopy chipHeld = (
    'Self-check · cannot be measured',
    'Öz-kontrol · ölçülemiyor',
  );

  // The suggested next lesson ("Start next lesson" rule); nothing is locked
  // inside a module.
  static const UiCopy nextChip = ('Next', 'Sıradaki');
  static const UiCopy nextChipSemantics = (
    'Suggested next lesson',
    'Önerilen sıradaki ders',
  );

  // Lesson statuses (measured statuses reuse the practice list's copy).
  static const UiCopy statusLocked = (
    'LOCKED · CLEAR THE CHECKPOINT BEFORE',
    'KİLİTLİ · ÖNCEKİ GEÇİŞ DERSİNİ TAMAMLA',
  );
  static const UiCopy statusSelfReported = (
    'PRACTISED BY MYSELF',
    'KENDİM ÇALIŞTIM',
  );
  static const UiCopy statusTuned = ('MEASURED · IN TUNE', 'ÖLÇÜLDÜ · AKORTLU');
  static const UiCopy statusHeld = (
    'HELD · CANNOT BE PASSED YET',
    'BEKLETİLİYOR · HENÜZ GEÇİLEMEZ',
  );
  static const UiCopy statusHeldSelfReported = (
    'PRACTISED BY MYSELF · NOT MEASURED',
    'KENDİM ÇALIŞTIM · ÖLÇÜLMEDİ',
  );
  static const UiCopy statusRepeat = (
    'PRACTISED BY MYSELF · NOW TRY IT WITH THE MICROPHONE',
    'KENDİM ÇALIŞTIM · ŞİMDİ MİKROFONLA DENE',
  );

  // Lesson reader.
  static const UiCopy readerGoal = ('Goal', 'Hedef');
  static const UiCopy readerExplanation = ('Explanation', 'Anlatım');
  static const UiCopy readerTask = ('Task', 'Görev');
  static const UiCopy readerTempo = (
    'Tempo ♩={v0} → ♩={v1}',
    'Tempo ♩={v0} → ♩={v1}',
  );
  static const UiCopy readerReference = ('Reference', 'Referans');
  static const UiCopy readerReferenceSoon = (
    'Reference playback to compare with is not in this build yet. Use the task and the checklist.',
    'Karşılaştırma için referans çalma bu sürümde henüz yok. Görevi ve kontrol listesini kullan.',
  );
  static const UiCopy readerTickAll = (
    'Tick every item to mark the lesson done.',
    'Dersi yapıldı olarak işaretlemek için her maddeyi işaretle.',
  );
  static const UiCopy readerMarkDone = (
    'I practised this myself',
    'Kendim çalıştım',
  );
  static const UiCopy readerDoneSelf = (
    'Practised by myself, not measured',
    'Kendim çalıştım, ölçülmedi',
  );
  static const UiCopy readerHeldDone = (
    'Practised by myself. The checkpoint does not count as passed; the next module is open, labelled not measured.',
    'Kendim çalıştım. Geçiş dersi geçilmiş sayılmaz; sonraki modül "ölçülmedi" etiketiyle açık.',
  );
  static const UiCopy readerOpenedMeasured = (
    'Passed and measured. The next module is open.',
    'Geçildi ve ölçüldü. Sonraki modül açık.',
  );
  static const UiCopy readerModuleOpen = (
    'The next module is open.',
    'Sonraki modül açık.',
  );
  static const UiCopy readerModuleOpenAnswered = (
    'The next module is open, labelled not measured.',
    'Sonraki modül "ölçülmedi" etiketiyle açık.',
  );
  static const UiCopy readerOpenedDrill = (
    'Answered and passed; the rest of the lesson is not measured. The next module is open, labelled not measured.',
    'Cevaplandı ve geçildi; dersin geri kalanı ölçülmedi. Sonraki modül "ölçülmedi" etiketiyle açık.',
  );
  static const UiCopy readerStillNeeded = (
    'Ticking does not open the next module. Pass this checkpoint\'s test or on-screen drill to open it.',
    'İşaretlemek sonraki modülü açmaz. Açmak için bu geçiş dersinin testini ya da ekran alıştırmasını geç.',
  );
  static const UiCopy readerSaveFailed = (
    'Could not be saved. Try again.',
    'Kaydedilemedi. Tekrar dene.',
  );
  static const UiCopy readerNext = ('Next lesson', 'Sıradaki ders');

  /// O2-096: the way back from a part that did not pass.
  static const UiCopy wayBackFailed = (
    'Practise this first:',
    'Önce bunu çalış:',
  );

  /// The same list where the app judged nothing (own check, held page).
  static const UiCopy wayBackHard = (
    'If this feels hard, practise this first:',
    'Zor gelirse önce bunu çalış:',
  );
  static const UiCopy readerOpenTuner = ('Open the tuner', 'Akort aletini aç');
  static const UiCopy readerTuned = (
    'Tuned · all strings in tune, measured by the tuner',
    'Akort edildi · tüm teller akortlu, akort aleti ölçtü',
  );
  static const UiCopy readerNotTuned = (
    'Not every string was in tune yet. Open the tuner again.',
    'Tellerin hepsi henüz akortlu değildi. Akort aletini yeniden aç.',
  );

  // Reader banners, one per availability.
  static const UiCopy bannerSelfCheck = (
    'This lesson gives no feedback from the microphone. Check yourself with the list below; it is saved as "practised by myself", not measured.',
    'Bu derste mikrofon geri bildirimi yok. Aşağıdaki listeyle kendini kontrol et; ders ölçülmüş değil "kendim çalıştım" olarak kaydedilir.',
  );
  static const UiCopy bannerSelfCheckLesson = (
    'This lesson is a self-check. Tick the list as you go; it is saved as "practised by myself".',
    'Bu ders bir öz-kontrol dersidir. Listeyi ilerledikçe işaretle; ders "kendim çalıştım" olarak kaydedilir.',
  );
  static const UiCopy bannerCamera = (
    'The camera check for this lesson is not in this build. Use the checklist instead; it is saved as "practised by myself".',
    'Bu dersin kamera kontrolü bu sürümde yok. Yerine kontrol listesini kullan; ders "kendim çalıştım" olarak kaydedilir.',
  );
  static const UiCopy bannerDrill = (
    'This lesson has no on-screen exercise. Read the lesson and check yourself; it is saved as "practised by myself".',
    'Bu dersin ekran alıştırması yok. Dersi oku ve kendini kontrol et; ders "kendim çalıştım" olarak kaydedilir.',
  );

  /// YENİ-59: shown above the task of a mixed lesson whose drill is closed;
  /// the task text still names the on-screen questions of its first part.
  static const UiCopy taskDrillClosed = (
    'The on-screen questions in this task are not available in this version. Do the rest of the task.',
    'Bu görevdeki ekran soruları bu sürümde yok. Görevin geri kalanını yap.',
  );
  static const UiCopy bannerHeld = (
    'This checkpoint needs measurement, which is not in this build yet, so it cannot be passed now. Practise it and mark it as a self-check: the next module then opens, labelled not measured.',
    'Bu geçiş dersi ölçüm ister; ölçüm bu sürümde henüz yok, bu yüzden şimdi geçilemez. Çalış ve öz-kontrolle işaretle: sonraki modül "ölçülmedi" etiketiyle açılır.',
  );

  /// [bannerHeld] when the on-screen questions pass the checkpoint: ticking
  /// the checklist opens nothing there.
  static const UiCopy bannerHeldDrill = (
    'Pass the on-screen questions to open the next module. The singing part is your own check.',
    'Sonraki modülü açmak için ekrandaki soruları geç. Söyleme bölümünü kendin kontrol edersin.',
  );
  static const UiCopy bannerTuner = (
    'Tune with the tuner. The lesson is done when the tuner measures all six strings in tune (±{v0} cents).',
    'Akort aletiyle akort et. Akort aleti altı telin hepsini akortlu ölçünce (±{v0} cent) ders tamamlanır.',
  );

  // Why a lesson is not measured yet.
  static const UiCopy reasonChords = (
    'Listening to chords is not in this build yet.',
    'Akor dinleme bu sürümde henüz yok.',
  );
  static const UiCopy reasonPitchTrack = (
    'Tracking bends and vibrato is not in this build yet.',
    'Bend ve vibrato izleme bu sürümde henüz yok.',
  );
  static const UiCopy reasonPiano = (
    'Piano listening is not in this build yet.',
    'Piyano dinleme bu sürümde henüz yok.',
  );

  /// Shown only while [ostinatoPianoAvailable] is true (`docs/openings/README.md`).
  static const UiCopy reasonPianoOpen = (
    'The app cannot check this piano line. Play it at your own piano and check yourself.',
    'Uygulama bu piyano satırını denetleyemez. Kendi piyanonda çal ve kendin kontrol et.',
  );
  static const UiCopy reasonCamera = (
    'The camera posture check is not in this build yet.',
    'Kamerayla duruş kontrolü bu sürümde henüz yok.',
  );
  static const UiCopy reasonTechnique = (
    'Technique notation — double stops, hammer-ons, pull-offs, slides, bends — is not measured yet.',
    'Teknik yazımı — çift ses, çekiç, çekme, kaydırma, bend — henüz ölçülmüyor.',
  );
  static const UiCopy reasonNotation = (
    'The practice screen cannot follow this exercise’s line yet.',
    'Pratik ekranı bu alıştırmanın dizisini henüz izleyemiyor.',
  );

  // Checklist for lessons that carry no self-check items of their own.
  static const UiCopy genericPlayedThrough = (
    'I played the whole task from start to finish.',
    'Görevi baştan sona çaldım.',
  );
  static const UiCopy genericTempo = (
    'I played it at the target tempo, ♩={v0}.',
    'Hedef tempoda, ♩={v0} ile çaldım.',
  );
  static const UiCopy genericSteady = (
    'I kept a steady, comfortable tempo.',
    'Sabit ve rahat bir tempoda çaldım.',
  );
  static const UiCopy genericClear = (
    'The notes rang clearly, without buzzing.',
    'Notalar cızırtısız ve net çınladı.',
  );
  static const UiCopy genericTaskDone = (
    'I worked through the task with the guitar in front of me.',
    'Görevi gitar önümdeyken baştan sona yaptım.',
  );

  /// Ear-course versions of the generic checks (no instrument in hand).
  static const UiCopy earTaskDone = (
    'I worked through the whole task.',
    'Görevi baştan sona yaptım.',
  );
  static const UiCopy earExplain = (
    'I can explain each point of the explanation in my own words.',
    'Anlatımdaki her maddeyi kendi sözlerimle açıklayabiliyorum.',
  );
  static const UiCopy earTempo = (
    'I kept the target tempo, ♩={v0}.',
    'Hedef tempoyu, ♩={v0}, korudum.',
  );
  static const UiCopy earSteady = (
    'I kept a steady, comfortable tempo.',
    'Sabit ve rahat bir tempoda kaldım.',
  );
  static const UiCopy genericExplain = (
    'I can show each point of the explanation on the guitar.',
    'Anlatımdaki her maddeyi gitar üzerinde gösterebiliyorum.',
  );

  static UiCopy titleOf(String course) => switch (course) {
    'ear' => earTitle,
    'voc' => voiceTitle,
    'pno' => pianoTitle,
    _ => title,
  };

  static UiCopy introOf(String course) => switch (course) {
    'ear' => earIntro,
    'voc' => voiceIntro,
    'pno' => pianoIntro,
    _ => intro,
  };

  static UiCopy reasonPianoNow({bool piano = ostinatoPianoAvailable}) =>
      piano ? reasonPianoOpen : reasonPiano;

  static const List<UiCopy> all = [
    title,
    intro,
    earTitle,
    earIntro,
    voiceTitle,
    voiceIntro,
    pianoTitle,
    pianoIntro,
    chipDrillReady,
    earTaskDone,
    earExplain,
    earTempo,
    earSteady,
    levelTitle,
    levelProgress,
    ownCount,
    moduleTitle,
    trackAcoustic,
    trackElectric,
    levelTest,
    levelTestAcoustic,
    levelTestElectric,
    unitLocked,
    unitOpen,
    unitNotMeasured,
    notMeasuredNote,
    answeredNote,
    chipMeasured,
    chipTuner,
    chipSelfCheck,
    chipSelfCheckLesson,
    chipCamera,
    chipDrill,
    chipHeld,
    statusLocked,
    statusSelfReported,
    statusTuned,
    statusHeld,
    statusHeldSelfReported,
    statusRepeat,
    readerGoal,
    readerExplanation,
    readerTask,
    readerTempo,
    readerReference,
    readerReferenceSoon,
    readerTickAll,
    readerMarkDone,
    readerDoneSelf,
    readerHeldDone,
    readerOpenedMeasured,
    readerModuleOpen,
    readerModuleOpenAnswered,
    readerOpenedDrill,
    readerStillNeeded,
    readerSaveFailed,
    readerNext,
    wayBackFailed,
    wayBackHard,
    readerOpenTuner,
    readerTuned,
    readerNotTuned,
    bannerSelfCheck,
    bannerSelfCheckLesson,
    bannerCamera,
    bannerDrill,
    taskDrillClosed,
    bannerHeld,
    bannerHeldDrill,
    bannerTuner,
    reasonChords,
    reasonPitchTrack,
    reasonPiano,
    reasonPianoOpen,
    reasonCamera,
    reasonTechnique,
    reasonNotation,
    genericPlayedThrough,
    genericTempo,
    genericSteady,
    genericClear,
    genericTaskDone,
    genericExplain,
    nextChip,
    nextChipSemantics,
  ];
}
