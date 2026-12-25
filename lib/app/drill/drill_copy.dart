import '../ui_copy.dart';

/// F2.6 drill copy. Mirrored in `content/ui/drill.json`; see
/// `test/ui_copy_catalog_test.dart`. A differing answer is shown as "your
/// answer / expected", never as "wrong" (lesson guide §3).
abstract final class DrillCopy {
  static const UiCopy noteAtFret = (
    'Which note is at fret {v0} on string {v1}?',
    '{v1}. telin {v0}. perdesindeki nota hangisi?',
  );
  static const UiCopy fretOfNote = (
    'On string {v1}, which fret plays {v0}?',
    '{v1}. telde {v0} hangi perdede?',
  );
  static const UiCopy enharmonic = (
    'What is the other name of {v0}?',
    '{v0} notasının diğer adı nedir?',
  );
  static const UiCopy scaleStep = (
    'Which step of the {v0} major scale is the marked note?',
    'İşaretli nota {v0} majör dizisinin kaçıncı derecesi?',
  );
  static const UiCopy pentatonicNote = (
    'Which note of the {v0} minor pentatonic is marked?',
    '{v0} minör pentatonikte işaretli nota hangisi?',
  );
  static const UiCopy chordTones = (
    'Which notes make {v0}?',
    '{v0} akorunu hangi notalar oluşturur?',
  );
  static const UiCopy romanNumeral = (
    'In {v0} major, which chord is {v1}?',
    '{v0} majörde {v1} hangi akordur?',
  );
  static const UiCopy bluesLine = (
    'Which is line {v0} of the 12-bar blues?',
    '12 ölçülük blues’un {v0}. satırı hangisi?',
  );
  static const UiCopy bluesBar = (
    'Which chord is in bar {v0} of the 12-bar blues?',
    '12 ölçülük blues’ta {v0}. ölçüdeki akor hangisi?',
  );
  static const UiCopy fretOption = ('Fret {v0}', '{v0}. perde');
  static const UiCopy stepOption = ('Step {v0}', '{v0}. derece');
  static const UiCopy progress = ('Question {v0} of {v1}', 'Soru {v0} / {v1}');
  static const UiCopy review = (
    'Once more: you mixed this one up earlier.',
    'Bir kez daha: bunu az önce karıştırdın.',
  );
  static const UiCopy matches = ('Matches.', 'Eşleşti.');
  static const UiCopy differs = (
    'Your answer: {v0} · Expected: {v1}',
    'Senin cevabın: {v0} · Beklenen: {v1}',
  );
  static const UiCopy next = ('Next', 'Sonraki');
  static const UiCopy seeResult = ('See the result', 'Sonucu gör');
  static const UiCopy resultTitle = ('Drill result', 'Alıştırma sonucu');
  static const UiCopy resultScore = (
    '{v0} of {v1} matched on the first try. Passing needs {v2}.',
    'İlk denemede {v1} sorudan {v0} tanesi eşleşti. Geçmek için {v2} gerekir.',
  );
  static const UiCopy passed = (
    'You passed the questions. Going back saves the lesson as done.',
    'Soruları geçtin. Geri dönünce ders yapıldı olarak kaydedilir.',
  );
  static const UiCopy passedPlaying = (
    'You passed the questions. Going back saves the lesson as done; its playing part is not measured.',
    'Soruları geçtin. Geri dönünce ders yapıldı olarak kaydedilir; çalma bölümü ölçülmez.',
  );
  static const UiCopy passedSinging = (
    'You passed the questions. Going back saves the lesson as done; the singing part is your own check.',
    'Soruları geçtin. Geri dönünce ders yapıldı olarak kaydedilir; söyleme bölümünü kendin kontrol edersin.',
  );
  static const UiCopy savedPassed = (
    'You passed the questions. The lesson is saved as done.',
    'Soruları geçtin. Ders yapıldı olarak kaydedildi.',
  );
  static const UiCopy savedPlaying = (
    'You passed the questions. The lesson is saved as done; its playing part is not measured.',
    'Soruları geçtin. Ders yapıldı olarak kaydedildi; çalma bölümü ölçülmedi.',
  );
  static const UiCopy savedSinging = (
    'You passed the questions. The lesson is saved as done; the singing part is your own check.',
    'Soruları geçtin. Ders yapıldı olarak kaydedildi; söyleme bölümünü kendin kontrol edersin.',
  );
  static const UiCopy passedMeasured = (
    'You passed the questions. The microphone run decides the lesson.',
    'Soruları geçtin. Dersin geçilmesini mikrofonla yaptığın tur belirler.',
  );
  static const UiCopy passedPart = (
    'You passed this part.',
    'Bu bölümü geçtin.',
  );
  static const UiCopy passedCamera = (
    'You passed the questions. Finish the checklist to save the lesson.',
    'Soruları geçtin. Dersi kaydetmek için kontrol listesini tamamla.',
  );
  static const UiCopy notYet = (
    'Not yet. A new set of questions is ready.',
    'Henüz değil. Yeni bir soru seti hazır.',
  );
  static const UiCopy newSet = ('New set', 'Yeni set');
  static const UiCopy backToLesson = ('Back to the lesson', 'Derse dön');
  static const UiCopy section = ('On-screen drill', 'Ekran alıştırması');
  static const UiCopy start = (
    'Start the drill ({v0} questions)',
    'Alıştırmayı başlat ({v0} soru)',
  );
  static const UiCopy bannerSingingAlternative = (
    'Singing is not measured in this lesson; check your singing yourself. Answer the on-screen version below: passing it saves the lesson as done.',
    'Şarkı söyleme bu derste ölçülmüyor; şarkını kendin kontrol et. Aşağıdaki ekran sürümünü cevapla: geçersen ders yapıldı olarak kaydedilir.',
  );
  static const UiCopy statusPassed = (
    'ANSWERED · PASSED',
    'CEVAPLANDI · GEÇİLDİ',
  );

  /// [bannerReady] for an ear lesson that is only a drill.
  static const UiCopy bannerReadyDrillOnly = (
    'This lesson is an on-screen drill. Passing it saves the lesson as done.',
    'Bu ders bir ekran alıştırmasıdır. Geçince ders yapıldı olarak kaydedilir.',
  );

  /// [bannerReady] for an ear lesson whose other part is singing.
  static const UiCopy bannerReadySinging = (
    'This lesson has an on-screen drill. Passing it saves the lesson as done; the singing part is not measured, so check it yourself.',
    'Bu dersin ekran alıştırması var. Geçince ders yapıldı olarak kaydedilir; şarkı söyleme bölümü ölçülmez, onu kendin kontrol et.',
  );
  static const UiCopy bannerReady = (
    'This lesson has an on-screen drill. Passing it saves the lesson as done; the playing part is not measured yet.',
    'Bu dersin ekran alıştırması var. Geçince ders yapıldı olarak kaydedilir; çalma bölümü henüz ölçülmüyor.',
  );

  // ---- F2.6b heard drills ----
  static const UiCopy tempoCompare = (
    'Listen to both parts. Was the second one faster, slower or the same?',
    'İki bölümü dinle. İkincisi daha hızlı mı, daha yavaş mı, aynı mı?',
  );
  static const UiCopy pitchDirection = (
    'Listen. Was the second note higher or lower?',
    'Dinle. İkinci nota daha tiz mi, daha pes mi?',
  );
  static const UiCopy pitchContour = (
    'Listen. How did the three notes move?',
    'Dinle. Üç nota nasıl hareket etti?',
  );
  static const UiCopy sameDifferent = (
    'Listen. Were the two notes the same or different?',
    'Dinle. İki nota aynı mıydı, farklı mı?',
  );
  static const UiCopy intervalUp = (
    'Listen. Which rising interval was it?',
    'Dinle. Hangi yükselen aralıktı?',
  );
  static const UiCopy intervalDown = (
    'Listen. Which falling interval was it?',
    'Dinle. Hangi inen aralıktı?',
  );
  static const UiCopy chordQuality = (
    'Listen. Which chord quality was it?',
    'Dinle. Akorun rengi hangisiydi?',
  );
  static const UiCopy faster = ('Faster', 'Daha hızlı');
  static const UiCopy slower = ('Slower', 'Daha yavaş');
  static const UiCopy same = ('The same', 'Aynı');
  static const UiCopy higher = ('Higher', 'Daha tiz');
  static const UiCopy lower = ('Lower', 'Daha pes');
  static const UiCopy different = ('Different', 'Farklı');
  static const UiCopy moveUp = ('up', 'yukarı');
  static const UiCopy moveDown = ('down', 'aşağı');
  static const UiCopy moveSame = ('same', 'aynı');
  static const UiCopy minor2 = ('minor 2nd', 'küçük 2’li');
  static const UiCopy major2 = ('major 2nd', 'büyük 2’li');
  static const UiCopy minor3 = ('minor 3rd', 'küçük 3’lü');
  static const UiCopy major3 = ('major 3rd', 'büyük 3’lü');
  static const UiCopy perfect4 = ('perfect 4th', 'tam 4’lü');
  static const UiCopy tritone = ('tritone', 'artık 4’lü');
  static const UiCopy perfect5 = ('perfect 5th', 'tam 5’li');
  static const UiCopy minor6 = ('minor 6th', 'küçük 6’lı');
  static const UiCopy major6 = ('major 6th', 'büyük 6’lı');
  static const UiCopy minor7 = ('minor 7th', 'küçük 7’li');
  static const UiCopy major7 = ('major 7th', 'büyük 7’li');
  static const UiCopy octave = ('octave', 'oktav');
  static const UiCopy qualityMajor = ('major', 'majör');
  static const UiCopy qualityMinor = ('minor', 'minör');
  static const UiCopy qualityDominant7 = ('dominant 7th', 'dominant 7’li');
  static const UiCopy play = ('Play sound', 'Sesi çal');
  static const UiCopy playAgain = ('Play again', 'Yeniden çal');
  static const UiCopy playMine = ('Play my answer', 'Cevabımı çal');
  static const UiCopy playExpected = (
    'Play the expected',
    'Beklenen cevabı çal',
  );

  // ---- F2.6c read on the staff, tonic after a cadence ----
  static const UiCopy staffNote = ('Which note is this?', 'Bu nota hangisi?');
  static const UiCopy keySignature = (
    'Which major key has this key signature?',
    'Bu donanım hangi majör tonun?',
  );
  static const UiCopy staffInterval = (
    'Which interval is this?',
    'Bu aralık kaçlı?',
  );
  static const UiCopy tonicOrNot = (
    'Listen to the cadence, then the note. Is the note the tonic of {v0} major?',
    'Kadansı, sonra notayı dinle. Nota {v0} majörün durağı mı?',
  );
  static const UiCopy keyOption = ('{v0} major', '{v0} majör');
  static const UiCopy number2 = ('2nd', '2’li');
  static const UiCopy number3 = ('3rd', '3’lü');
  static const UiCopy number4 = ('4th', '4’lü');
  static const UiCopy number5 = ('5th', '5’li');
  static const UiCopy number6 = ('6th', '6’lı');
  static const UiCopy number7 = ('7th', '7’li');
  static const UiCopy number8 = ('8th (octave)', '8’li (oktav)');
  static const UiCopy tonicYes = ('Yes, the tonic', 'Evet, durak');
  static const UiCopy tonicNo = ('No, another note', 'Hayır, başka bir nota');
  static const UiCopy trebleClef = ('Treble clef', 'Sol anahtarı');
  static const UiCopy bassClef = ('Bass clef', 'Fa anahtarı');

  // ---- F2.6d dictation ----
  static const UiCopy rhythmDictation = (
    'Listen, then write the rhythm you heard ({v0} bar(s) of 4/4).',
    'Dinle, sonra duyduğun ritmi yaz ({v0} ölçü, 4/4).',
  );
  static const UiCopy melodicDictationGiven = (
    'Listen after the cadence, then write the {v0} notes in {v1} major. The first note is given.',
    'Kadanstan sonra dinle ve {v1} majördeki {v0} notayı yaz. İlk nota verildi.',
  );
  static const UiCopy melodicDictation = (
    'Listen after the cadence, then write the {v0} notes in {v1} major.',
    'Kadanstan sonra dinle ve {v1} majördeki {v0} notayı yaz.',
  );
  static const UiCopy valueWhole = ('whole note', 'birlik');
  static const UiCopy valueHalf = ('half note', 'ikilik');
  static const UiCopy valueDottedQuarter = (
    'dotted quarter',
    'noktalı dörtlük',
  );
  static const UiCopy valueQuarter = ('quarter note', 'dörtlük');
  static const UiCopy valueEighthPair = ('two eighths', 'iki sekizlik');
  static const UiCopy valueEighth = ('eighth note', 'sekizlik');
  static const UiCopy valueQuarterRest = ('quarter rest', 'dörtlük sus');
  static const UiCopy valueHalfRest = ('half rest', 'ikilik sus');
  static const UiCopy valueTie = ('tie', 'bağ');
  static const UiCopy undo = ('Undo', 'Geri al');
  static const UiCopy clear = ('Clear', 'Temizle');
  static const UiCopy check = ('Check', 'Kontrol et');
  static const UiCopy beatsWritten = (
    '{v0} of {v1} beats written',
    '{v1} vuruşun {v0} tanesi yazıldı',
  );
  static const UiCopy notesWritten = (
    '{v0} of {v1} notes written',
    '{v1} notanın {v0} tanesi yazıldı',
  );

  // ---- remaining drills: keyboard steps, staff places, bar symbols ----
  static const UiCopy stepSize = (
    'The two marked keys are neighbours in the {v0} major scale. Whole step or half step?',
    'İşaretli iki tuş {v0} majör dizisinde komşu. Tam ses mi, yarım ses mi?',
  );
  static const UiCopy staffPlace = (
    'Where is the note: on which line or in which space? Count from the bottom.',
    'Nota nerede: hangi çizgide ya da hangi aralıkta? Aşağıdan say.',
  );
  static const UiCopy staffSymbol = (
    'What is the highlighted sign?',
    'İşaretli simge nedir?',
  );
  static const UiCopy beatsInBar = (
    'How many beats are in each bar of 4/4?',
    '4/4’lük her ölçüde kaç vuruş var?',
  );
  static const UiCopy wholeStep = ('Whole step', 'Tam ses');
  static const UiCopy halfStep = ('Half step', 'Yarım ses');
  static const UiCopy lineN = ('Line {v0}', '{v0}. çizgi');
  static const UiCopy spaceN = ('Space {v0}', '{v0}. aralık');
  static const UiCopy barLine = ('Bar line', 'Ölçü çizgisi');
  static const UiCopy doubleBarLine = (
    'Double bar line (the end)',
    'Çift ölçü çizgisi (bitiş)',
  );
  static const UiCopy timeSignature44 = (
    'Time signature 4/4',
    '4/4 ölçü sayısı',
  );
  static const UiCopy beatsOption = ('{v0} beats', '{v0} vuruş');

  // ---- singing alternatives: half steps, drone degrees, staff match ----
  static const UiCopy halfStepPlace = (
    'Listen to four neighbouring notes of the {v0} major scale. Where is the half step?',
    '{v0} majör dizisinin dört komşu notasını dinle. Yarım ses nerede?',
  );
  static const UiCopy degreeOverDrone = (
    'Listen to the note over the drone. Which degree of {v0} major is it?',
    'Drone üstündeki notayı dinle. {v0} majörün kaçıncı derecesi?',
  );
  static const UiCopy staffMatch = (
    'Listen to the line. Which staff matches it?',
    'Satırı dinle. Hangi porte ona uyuyor?',
  );

  /// K8: the fretting-hand diagram (finger numbers 1–4).
  static const UiCopy fingerNumber = (
    'Which finger number is marked on the fretting hand?',
    'Sol elde işaretli parmak kaç numara?',
  );

  /// YENİ-54: tempo words (the phrase is part of the question).
  static const UiCopy tempoVerySlow = (
    'Which tempo word means very slow?',
    'Hangi tempo sözcüğü çok yavaş demek?',
  );
  static const UiCopy tempoSlow = (
    'Which tempo word means slow?',
    'Hangi tempo sözcüğü yavaş demek?',
  );
  static const UiCopy tempoWalking = (
    'Which tempo word means a walking pace?',
    'Hangi tempo sözcüğü yürüyüş hızı demek?',
  );
  static const UiCopy tempoMedium = (
    'Which tempo word means medium speed?',
    'Hangi tempo sözcüğü orta hız demek?',
  );
  static const UiCopy tempoFast = (
    'Which tempo word means fast?',
    'Hangi tempo sözcüğü hızlı demek?',
  );
  static const UiCopy tempoSlowest = (
    'Which of the five tempo words is the slowest?',
    'Beş tempo sözcüğünden en yavaşı hangisi?',
  );
  static const UiCopy tempoFastest = (
    'Which of the five tempo words is the fastest?',
    'Beş tempo sözcüğünden en hızlısı hangisi?',
  );

  /// YENİ-54: strum arrows and chord symbols (symbols stay as written).
  static const UiCopy strumPattern = (
    'Which pattern name fits these arrows? {v0}',
    'Bu oklar hangi kalıp adına uyuyor? {v0}',
  );
  static const UiCopy strumAllDown = ('All down', 'Hepsi aşağı');
  static const UiCopy strumDownUpEighths = (
    'Down-up eighths',
    'Aşağı-yukarı sekizlikler',
  );
  static const UiCopy chordSuffix = (
    'Match the chord symbol {v0} to its kind.',
    '{v0} akor simgesini türüyle eşleştir.',
  );
  static const UiCopy suffixSus = ('Suspended (sus)', 'Askılı (sus)');
  static const UiCopy suffixSeventh = ('Dominant seventh', 'Dominant yedili');
  static const UiCopy suffixAdd9 = (
    'Added ninth (add9)',
    'Eklenmiş dokuzlu (add9)',
  );

  /// YENİ-54: two-choice sets, peg turn and TAB number or note name.
  static const UiCopy pegWind = (
    'You wind the string onto the post. What happens?',
    'Teli mile sarıyorsun. Ne olur?',
  );
  static const UiCopy pegUnwind = (
    'You unwind the string from the post. What happens?',
    'Teli milden çözüyorsun. Ne olur?',
  );
  static const UiCopy pegTooLow = (
    'The pitch is too low. What must the peg turn do?',
    'Ses fazla pes. Burgu çevirişi ne yapmalı?',
  );
  static const UiCopy pegTooHigh = (
    'The pitch is too high. What must the peg turn do?',
    'Ses fazla tiz. Burgu çevirişi ne yapmalı?',
  );
  static const UiCopy pegSlack = (
    'The string goes slack. What happens?',
    'Tel gevşiyor. Ne olur?',
  );
  static const UiCopy pegTight = (
    'The string pulls tight. What happens?',
    'Tel geriliyor. Ne olur?',
  );
  static const UiCopy pegTighter = (
    'Tighter string, higher pitch',
    'Tel gerilir, ses tizleşir',
  );
  static const UiCopy pegLooser = (
    'Looser string, lower pitch',
    'Tel gevşer, ses pesleşir',
  );
  static const UiCopy tabThree = (
    'A 3 sits on the lowest line. Is it a TAB number or a note name?',
    'En alt çizgide 3 yazıyor. Tab sayısı mı, nota adı mı?',
  );
  static const UiCopy tabE = (
    'E is written in the staff. Is it a TAB number or a note name?',
    'Porteye Mi yazılmış. Tab sayısı mı, nota adı mı?',
  );
  static const UiCopy tabZero = (
    'A 0 sits on a string line. Is it a TAB number or a note name?',
    'Tel çizgisinde 0 yazıyor. Tab sayısı mı, nota adı mı?',
  );
  static const UiCopy tabG = (
    'A song sheet names G. Is it a TAB number or a note name?',
    'Şarkı kâğıdında Sol yazıyor. Tab sayısı mı, nota adı mı?',
  );
  static const UiCopy tabTwo = (
    'A 2 sits on the fifth line. Is it a TAB number or a note name?',
    'Beşinci çizgide 2 yazıyor. Tab sayısı mı, nota adı mı?',
  );
  static const UiCopy tabNumber = ('TAB number', 'Tab sayısı');
  static const UiCopy noteName = ('Note name', 'Nota adı');
  static const UiCopy betweenNotes = (
    'Between notes {v0} and {v1}',
    '{v0}. ve {v1}. nota arasında',
  );
  static const UiCopy noHalfStep = ('No half step', 'Yarım ses yok');
  static const UiCopy staffLabel = ('Staff {v0}', '{v0} portesi');
  static const UiCopy openString = (
    'Listen. Which open string was it?',
    'Dinle. Hangi açık teldi?',
  );
  static const UiCopy openStringAfter = (
    'String {v0} sounds first. Which open string do you hear after it?',
    'Önce {v0}. tel çalar. Ondan sonra hangi açık teli duyuyorsun?',
  );
  static const UiCopy openStringOption = (
    'String {v0} · {v1}',
    '{v0}. tel · {v1}',
  );

  // O2-143: the six lessons whose questions come from Rust.
  static const UiCopy chordDiagram = (
    'Which chord does this diagram show?',
    'Bu şema hangi akoru gösteriyor?',
  );
  static const UiCopy triadRoman = (
    'In {v0} major, which quality does the triad on {v1} have?',
    '{v0} majörde {v1} üzerindeki üçlünün rengi hangisi?',
  );
  static const UiCopy qualityDiminished = ('diminished', 'eksik');
  static const UiCopy guitarPart = (
    'Tap this part on the guitar: {v0}',
    'Gitarda bu bölüme dokun: {v0}',
  );
  static const UiCopy partHeadstock = ('headstock', 'baş');
  static const UiCopy partTuningPeg = ('tuning peg', 'burgu');
  static const UiCopy partNut = ('nut', 'üst eşik');
  static const UiCopy partNeck = ('neck', 'sap');
  static const UiCopy partFretWire = ('fret wire', 'perde teli');
  static const UiCopy partBody = ('body', 'gövde');
  static const UiCopy partBridge = ('bridge', 'köprü');
  static const UiCopy pointLabel = ('Point {v0}: {v1}', 'Nokta {v0}: {v1}');
  static const UiCopy pointHeadstock = (
    'the flat piece at the far end of the guitar',
    'gitarın uzak ucundaki yassı parça',
  );
  static const UiCopy pointTuningPeg = (
    'a small knob at the side of the flat end piece',
    'uçtaki yassı parçanın yanında küçük bir düğme',
  );
  static const UiCopy pointNut = (
    'the small bar where the strings leave the flat end piece',
    'tellerin uçtaki yassı parçadan çıktığı küçük çubuk',
  );
  static const UiCopy pointNeck = (
    'the long, narrow piece under the strings',
    'tellerin altındaki uzun, dar parça',
  );
  static const UiCopy pointFretWire = (
    'a thin metal line across the long, narrow piece',
    'uzun, dar parçayı enine kesen ince metal çizgi',
  );
  static const UiCopy pointBody = (
    'the large, wide piece of the guitar',
    'gitarın büyük, geniş parçası',
  );
  static const UiCopy pointBridge = (
    'the bar that holds the strings on the large piece',
    'telleri büyük parçada tutan çubuk',
  );
  static const UiCopy stringNote = (
    'What is the open note of string {v0}?',
    '{v0}. telin açık sesi hangisi?',
  );
  static const UiCopy careOrder = (
    'Put the steps in order. Tap the first step first.',
    'Adımları sıraya koy. Önce ilk adıma dokun.',
  );
  static const UiCopy careWipe = (
    'Right after you play: wipe the strings and the neck',
    'Çalar çalmaz: telleri ve sapı sil',
  );
  static const UiCopy careLoosen = (
    'Before a trip or a long break: loosen the strings a little',
    'Yolculuktan ya da uzun aradan önce: telleri biraz gevşet',
  );
  static const UiCopy careCase = (
    'Then: put the guitar in its case',
    'Sonra: gitarı kılıfına koy',
  );
  static const UiCopy careHumidity = (
    'While it is stored: keep the case away from heat and damp',
    'Kılıfında dururken: sıcaktan ve nemden uzak tut',
  );
  static const UiCopy careTuning = (
    'When you take it out again: check the tuning',
    'Yeniden çıkarınca: akordu kontrol et',
  );
  static const UiCopy orderPlaced = (
    '{v0} of {v1} steps are in their place. The order is:',
    '{v1} adımdan {v0} tanesi yerinde. Sıra şöyle:',
  );
  static const UiCopy orderScore = (
    '{v0} of {v1} steps were in their place on the first try. Passing needs {v2}.',
    'İlk denemede {v1} adımdan {v0} tanesi yerindeydi. Geçmek için {v2} gerekir.',
  );
  static const UiCopy repeatStart = ('Repeat start', 'Tekrar başı');
  static const UiCopy repeatEnd = ('Repeat end', 'Tekrar sonu');
  static const UiCopy firstEnding = ('1st ending', '1. son');
  static const UiCopy secondEnding = ('2nd ending', '2. son');
  static const UiCopy chartRepeatStart = (
    'Chord chart. Highlighted: a thick line, a thin line and two dots before the first bar.',
    'Akor çizelgesi. Vurgulanan: ilk ölçüden önce bir kalın çizgi, bir ince çizgi ve iki nokta.',
  );
  static const UiCopy chartRepeatEnd = (
    'Chord chart. Highlighted: two dots, a thin line and a thick line after the fourth bar.',
    'Akor çizelgesi. Vurgulanan: dördüncü ölçüden sonra iki nokta, bir ince çizgi ve bir kalın çizgi.',
  );
  static const UiCopy chartEnding = (
    'Chord chart. Highlighted: a bracket with the number {v0} over one bar.',
    'Akor çizelgesi. Vurgulanan: bir ölçünün üstünde {v0} sayılı bir köşeli çizgi.',
  );
  static const UiCopy chartDoubleBar = (
    'Chord chart. Highlighted: two thin lines after the last bar.',
    'Akor çizelgesi. Vurgulanan: son ölçüden sonra iki ince çizgi.',
  );
  static const UiCopy shapeOpen = ('String {v0}: open', '{v0}. tel: açık');
  static const UiCopy shapeMuted = (
    'String {v0}: not played',
    '{v0}. tel: çalınmaz',
  );
  static const UiCopy shapeFret = (
    'String {v0}: fret {v1}',
    '{v0}. tel: {v1}. perde',
  );

  // ---- the nine piano lessons (drill_generator_piano.dart) ----
  static const UiCopy keyTap = (
    'Tap the {v0} key. Choose one of the numbered keys.',
    '{v0} tuşuna dokun. Numaralı tuşlardan birini seç.',
  );
  static const UiCopy keyName = (
    'Which name fits the marked key?',
    'İşaretli tuşa hangi ad uyar?',
  );
  static const UiCopy keyN = ('Key {v0}', 'Tuş {v0}');
  static const UiCopy keyLeftOfGroup = (
    'white key just left of a group of {v0} black keys',
    'beyaz tuş, {v0} siyah tuşluk grubun hemen solunda',
  );
  static const UiCopy keyRightOfGroup = (
    'white key just right of a group of {v0} black keys',
    'beyaz tuş, {v0} siyah tuşluk grubun hemen sağında',
  );
  static const UiCopy keyInGroup = (
    'white key between black keys {v1} and {v2} of a group of {v0}',
    'beyaz tuş, {v0} siyah tuşluk grubun {v1}. ve {v2}. tuşu arasında',
  );
  static const UiCopy keyBlack = (
    'black key {v1} of a group of {v0}',
    'siyah tuş, {v0} siyah tuşluk grubun {v1}. tuşu',
  );
  static const UiCopy handRight = ('Hand: right', 'El: sağ');
  static const UiCopy handLeft = ('Hand: left', 'El: sol');
  static const UiCopy scaleFinger = (
    '{v0} scale going up. Which finger plays the marked key?',
    'Çıkıcı {v0} gamı. İşaretli tuşu hangi parmak çalar?',
  );
  static const UiCopy scaleKey = (
    '{v0} scale going up. Tap the key that finger {v1} plays. Choose one of the marked keys.',
    'Çıkıcı {v0} gamı. {v1}. parmağın çaldığı tuşa dokun. İşaretli tuşlardan birini seç.',
  );
  static const UiCopy handFinger = (
    'What is the number of the marked finger?',
    'İşaretli parmak kaç numara?',
  );
  static const UiCopy harmonicMinor = (
    '{v0} harmonic minor',
    '{v0} armonik minör',
  );
  static const UiCopy fingerThumb = ('thumb', 'başparmak');
  static const UiCopy fingerIndex = ('index finger', 'işaret parmağı');
  static const UiCopy fingerMiddle = ('middle finger', 'orta parmak');
  static const UiCopy fingerRing = ('ring finger', 'yüzük parmağı');
  static const UiCopy fingerLittle = ('little finger', 'serçe parmak');
  static const UiCopy symbolOfNotes = (
    'Which chord symbol stands for these notes? {v0}',
    'Bu notaları hangi akor sembolü gösterir? {v0}',
  );
  static const UiCopy doubleBarSection = (
    'Double bar line (end of a section)',
    'Çift ölçü çizgisi (bölüm sonu)',
  );
  static const UiCopy finalBarLine = (
    'Final bar line (end of the piece)',
    'Bitiş çizgisi (parça sonu)',
  );
  static const UiCopy staffOneThin = (
    'Staff. Highlighted: one thin line.',
    'Porte. Vurgulanan: bir ince çizgi.',
  );
  static const UiCopy staffTwoThin = (
    'Staff. Highlighted: two thin lines.',
    'Porte. Vurgulanan: iki ince çizgi.',
  );
  static const UiCopy staffThinThick = (
    'Staff. Highlighted: a thin line, then a thick line.',
    'Porte. Vurgulanan: bir ince çizgi, ardından bir kalın çizgi.',
  );
  static const UiCopy staffDotsAfter = (
    'Staff. Highlighted: a thick line, a thin line and two dots.',
    'Porte. Vurgulanan: bir kalın çizgi, bir ince çizgi ve iki nokta.',
  );
  static const UiCopy staffDotsBefore = (
    'Staff. Highlighted: two dots, a thin line and a thick line.',
    'Porte. Vurgulanan: iki nokta, bir ince çizgi ve bir kalın çizgi.',
  );
  static const UiCopy pedalWhich = (
    'Which pedal is the sustain pedal?',
    'Uzatma pedalı hangisi?',
  );
  static const UiCopy pedalLeft = ('The left one', 'Soldaki');
  static const UiCopy pedalMiddle = ('The middle one', 'Ortadaki');
  static const UiCopy pedalRight = ('The right one', 'Sağdaki');
  static const UiCopy pedalDoes = (
    'What does the sustain pedal do inside the instrument?',
    'Uzatma pedalı çalgının içinde ne yapar?',
  );
  static const UiCopy pedalLifts = (
    'It lifts all the dampers, so the strings keep ringing',
    'Bütün susturucuları kaldırır, teller çınlamayı sürdürür',
  );
  static const UiCopy pedalPresses = (
    'It presses all the dampers down, so the strings stop',
    'Bütün susturucuları indirir, teller susar',
  );
  static const UiCopy pedalSoftens = (
    'It only makes the sound softer',
    'Yalnızca sesi yumuşatır',
  );
  static const UiCopy pedalSign = (
    'What does this sign mean in a score? {v0}',
    'Notada bu işaret ne demek? {v0}',
  );
  static const UiCopy pedalNotch = (
    'What does a notch in a pedal line mean?',
    'Pedal çizgisindeki çentik ne demek?',
  );
  static const UiCopy pedalDown = ('Pedal down', 'Pedala bas');
  static const UiCopy pedalUp = ('Pedal up', 'Pedalı kaldır');
  static const UiCopy pedalAgain = (
    'Pedal up and quickly down again',
    'Pedalı kaldır ve hemen yeniden bas',
  );
  static const UiCopy pedalChoice = (
    '{v0}. Listen: first without pedal, then with pedal. What fits here?',
    '{v0}. Dinle: önce pedalsız, sonra pedallı. Buraya hangisi uyar?',
  );
  static const UiCopy passageSteps = ('Scale steps', 'Gam basamakları');
  static const UiCopy passageStaccato = (
    'Short notes (staccato)',
    'Kısa notalar (staccato)',
  );
  static const UiCopy passageRests = (
    'Notes with rests between them',
    'Aralarında sus olan notalar',
  );
  static const UiCopy passageChord = (
    'One chord, note by note',
    'Tek akor, notaları sırayla',
  );
  static const UiCopy withPedalChord = (
    'With pedal: the notes of one chord may ring together',
    'Pedallı: tek akorun notaları birlikte çınlayabilir',
  );
  static const UiCopy withoutPedalBlur = (
    'Without pedal: neighbouring notes would blur',
    'Pedalsız: komşu notalar birbirine karışır',
  );
  static const UiCopy withoutPedalSilence = (
    'Without pedal: the pedal would fill the silences',
    'Pedalsız: pedal sessizlikleri doldurur',
  );
  static const UiCopy mapKeyAndTime = (
    'Find the key with its sharps or flats, and the time signature',
    'Tonu, diyez ya da bemolleri ve ölçü işaretini bul',
  );
  static const UiCopy mapHands = (
    'Mark the hand positions and where they move',
    'El konumlarını ve nerede değiştiklerini işaretle',
  );
  static const UiCopy mapSections = ('Mark the sections', 'Bölümleri işaretle');
  static const UiCopy mapHardest = (
    'Find the hardest two bars',
    'En zor iki ölçüyü bul',
  );
  static const UiCopy mapOrder = (
    'Choose the practice order, starting with the hardest bars',
    'Çalışma sırasını seç; en zor ölçülerle başla',
  );

  /// The ordering drill is one task, not a number of questions.
  static const UiCopy startOne = ('Start the drill', 'Alıştırmayı başlat');

  static const List<UiCopy> all = [
    noteAtFret,
    fretOfNote,
    enharmonic,
    scaleStep,
    pentatonicNote,
    chordTones,
    romanNumeral,
    bluesLine,
    bluesBar,
    fretOption,
    stepOption,
    progress,
    review,
    matches,
    differs,
    next,
    seeResult,
    resultTitle,
    resultScore,
    passed,
    passedPlaying,
    passedSinging,
    savedPassed,
    savedPlaying,
    savedSinging,
    passedMeasured,
    passedPart,
    passedCamera,
    notYet,
    newSet,
    backToLesson,
    section,
    start,
    statusPassed,
    bannerSingingAlternative,
    bannerReady,
    bannerReadyDrillOnly,
    bannerReadySinging,
    halfStepPlace,
    degreeOverDrone,
    staffMatch,
    fingerNumber,
    tempoVerySlow,
    tempoSlow,
    tempoWalking,
    tempoMedium,
    tempoFast,
    tempoSlowest,
    tempoFastest,
    strumPattern,
    strumAllDown,
    strumDownUpEighths,
    chordSuffix,
    suffixSus,
    suffixSeventh,
    suffixAdd9,
    pegWind,
    pegUnwind,
    pegTooLow,
    pegTooHigh,
    pegSlack,
    pegTight,
    pegTighter,
    pegLooser,
    tabThree,
    tabE,
    tabZero,
    tabG,
    tabTwo,
    tabNumber,
    noteName,
    betweenNotes,
    noHalfStep,
    staffLabel,
    stepSize,
    staffPlace,
    staffSymbol,
    beatsInBar,
    wholeStep,
    halfStep,
    lineN,
    spaceN,
    barLine,
    doubleBarLine,
    timeSignature44,
    beatsOption,
    tempoCompare,
    pitchDirection,
    pitchContour,
    sameDifferent,
    intervalUp,
    intervalDown,
    chordQuality,
    faster,
    slower,
    same,
    higher,
    lower,
    different,
    moveUp,
    moveDown,
    moveSame,
    minor2,
    major2,
    minor3,
    major3,
    perfect4,
    tritone,
    perfect5,
    minor6,
    major6,
    minor7,
    major7,
    octave,
    qualityMajor,
    qualityMinor,
    qualityDominant7,
    play,
    playAgain,
    playMine,
    playExpected,
    staffNote,
    keySignature,
    staffInterval,
    tonicOrNot,
    keyOption,
    number2,
    number3,
    number4,
    number5,
    number6,
    number7,
    number8,
    tonicYes,
    tonicNo,
    trebleClef,
    bassClef,
    rhythmDictation,
    melodicDictationGiven,
    melodicDictation,
    valueWhole,
    valueHalf,
    valueDottedQuarter,
    valueQuarter,
    valueEighthPair,
    valueEighth,
    valueQuarterRest,
    valueHalfRest,
    valueTie,
    undo,
    clear,
    check,
    beatsWritten,
    notesWritten,
    chordDiagram,
    triadRoman,
    qualityDiminished,
    guitarPart,
    partHeadstock,
    partTuningPeg,
    partNut,
    partNeck,
    partFretWire,
    partBody,
    partBridge,
    pointLabel,
    pointHeadstock,
    pointTuningPeg,
    pointNut,
    pointNeck,
    pointFretWire,
    pointBody,
    pointBridge,
    stringNote,
    careOrder,
    careWipe,
    careLoosen,
    careCase,
    careHumidity,
    careTuning,
    orderPlaced,
    orderScore,
    repeatStart,
    repeatEnd,
    firstEnding,
    secondEnding,
    chartRepeatStart,
    chartRepeatEnd,
    chartEnding,
    chartDoubleBar,
    shapeOpen,
    shapeMuted,
    shapeFret,
    startOne,
    openString,
    openStringAfter,
    openStringOption,
    keyTap,
    keyName,
    keyN,
    keyLeftOfGroup,
    keyRightOfGroup,
    keyInGroup,
    keyBlack,
    handRight,
    handLeft,
    scaleFinger,
    scaleKey,
    handFinger,
    harmonicMinor,
    fingerThumb,
    fingerIndex,
    fingerMiddle,
    fingerRing,
    fingerLittle,
    symbolOfNotes,
    doubleBarSection,
    finalBarLine,
    staffOneThin,
    staffTwoThin,
    staffThinThick,
    staffDotsAfter,
    staffDotsBefore,
    pedalWhich,
    pedalLeft,
    pedalMiddle,
    pedalRight,
    pedalDoes,
    pedalLifts,
    pedalPresses,
    pedalSoftens,
    pedalSign,
    pedalNotch,
    pedalDown,
    pedalUp,
    pedalAgain,
    pedalChoice,
    passageSteps,
    passageStaccato,
    passageRests,
    passageChord,
    withPedalChord,
    withoutPedalBlur,
    withoutPedalSilence,
    mapKeyAndTime,
    mapHands,
    mapSections,
    mapHardest,
    mapOrder,
  ];
}
