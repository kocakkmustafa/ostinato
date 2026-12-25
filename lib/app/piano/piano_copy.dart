import '../ui_copy.dart';

/// O2-164: the piano line page. EN/TR source pairs, also in
/// `content/ui/piano-task.json`; the 14 catalogs hold the translations.
abstract final class PianoCopy {
  static const UiCopy section = ('At the piano', 'Piyanoda');
  static const UiCopy open = ('Play this line', 'Bu satırı çal');
  static const UiCopy banner = (
    'Play the line at your piano. The next page shows whether the app can check it, and with what. You tick the lesson off yourself.',
    'Satırı piyanonda çal. Sonraki sayfa, uygulamanın bunu denetleyip denetleyemeyeceğini ve neyle denetleyeceğini gösterir. Dersi tamamlandı diye kendin işaretlersin.',
  );
  static const UiCopy inputTitle = (
    'What tells the app which keys you play?',
    'Uygulama hangi tuşlara bastığını nereden öğrensin?',
  );
  static const UiCopy microphone = ('Microphone', 'Mikrofon');
  static const UiCopy cable = ('Keyboard with a cable', 'Kablolu klavye');
  static const UiCopy bluetooth = (
    'Keyboard over Bluetooth',
    'Bluetooth klavye',
  );
  static const UiCopy inUse = ('In use now: {v0}', 'Şu an kullanılan: {v0}');
  static const UiCopy noneInUse = (
    'In use now: nothing. You can listen to the line and play along; nothing is judged.',
    'Şu an hiçbiri kullanılmıyor. Satırı dinleyip birlikte çalabilirsin; hiçbir şey değerlendirilmez.',
  );
  static const UiCopy microphoneHow = (
    'The microphone hears one key at a time. Play clearly and put the phone close to the piano.',
    'Mikrofon tuşları tek tek duyar. Net çal ve telefonu piyanoya yakın koy.',
  );
  static const UiCopy microphoneNot = (
    'The microphone can\'t judge this line. It only recognises single keys that don\'t overlap.',
    'Mikrofon bu satırı değerlendiremez. Yalnız üst üste binmeyen tek tuşları tanır.',
  );
  static const UiCopy goesAwayKeyboard = (
    'If the keyboard disconnects while you play, the run stops and nothing is judged. The app doesn\'t switch to the microphone by itself.',
    'Çalarken klavyenin bağlantısı koparsa deneme durur ve hiçbir şey değerlendirilmez. Uygulama kendiliğinden mikrofona geçmez.',
  );
  static const UiCopy goesAwayMicrophone = (
    'If the microphone stops while you play, the run ends and nothing is judged.',
    'Çalarken mikrofon durursa deneme biter ve hiçbir şey değerlendirilmez.',
  );
  static const UiCopy notConnected = ('Not connected', 'Bağlı değil');
  static const UiCopy connect = ('Connect a keyboard', 'Klavye bağla');
  static const UiCopy click = ('Play with a click', 'Klikle çal');
  static const UiCopy clickMicrophone = (
    'The click runs together with the microphone, so your phone may ask for microphone access. Its sound is not used or kept.',
    'Klik mikrofonla birlikte çalışır; bu yüzden telefonun mikrofon izni isteyebilir. Bu sırada gelen ses değerlendirilmez ve saklanmaz.',
  );
  static const UiCopy noClick = (
    'Without the click the app checks which keys you play, their order, and whether keys written together are pressed together.',
    'Klik olmadan uygulama hangi tuşlara bastığına, sırasına ve birlikte yazılan tuşlara birlikte basılıp basılmadığına bakar.',
  );
  static const UiCopy bar = ('Bar {v0}', '{v0}. ölçü');
  static const UiCopy rightHand = ('Hand: right', 'El: sağ');
  static const UiCopy leftHand = ('Hand: left', 'El: sol');
  static const UiCopy countIn = ('Get ready: {v0}', 'Hazırlan: {v0}');
  static const UiCopy playing = ('Play now.', 'Şimdi çal.');
  static const UiCopy freePlaying = (
    'Play the line at your own pace.',
    'Satırı kendi hızında çal.',
  );
  static const UiCopy done = ('I\'m done', 'Bitirdim');
  static const UiCopy keyboardLost = (
    'The keyboard has disconnected. The run stopped and nothing was judged.',
    'Klavyenin bağlantısı koptu. Deneme durdu, hiçbir şey değerlendirilmedi.',
  );
  static const UiCopy interrupted = (
    'The run was interrupted and nothing was judged. You can start again.',
    'Deneme yarıda kesildi, hiçbir şey değerlendirilmedi. Yeniden başlayabilirsin.',
  );
  static const UiCopy noMicrophone = (
    'Without microphone access the app can\'t hear the piano. You can still listen to the line and play along.',
    'Mikrofon izni olmadan uygulama piyanoyu duyamaz. Yine de satırı dinleyip birlikte çalabilirsin.',
  );
  static const UiCopy noMicrophoneClick = (
    'Without microphone access the click can\'t run. You can play without the click.',
    'Mikrofon izni olmadan klik çalışmaz. Klik olmadan çalabilirsin.',
  );
  static const UiCopy resultTitle = ('This run', 'Bu deneme');
  static const UiCopy judgedBy = ('Judged by: {v0}', 'Değerlendiren: {v0}');
  static const UiCopy rightKeys = (
    'Right keys: {v0} of {v1}',
    'Doğru tuş: {v0} / {v1}',
  );
  static const UiCopy otherNotes = (
    'Another note heard: {v0}',
    'Başka nota duyuldu: {v0}',
  );
  static const UiCopy extraKeys = ('Extra keys: {v0}', 'Fazladan tuş: {v0}');
  static const UiCopy together = (
    'Pressed together: {v0} of {v1}',
    'Birlikte basılan: {v0} / {v1}',
  );
  static const UiCopy lengths = (
    'Held as long as written: {v0} of {v1}',
    'Yazıldığı kadar basılı tutulan: {v0} / {v1}',
  );
  static const UiCopy onTime = (
    'In time with the click: {v0} of {v1}',
    'Klikle aynı anda: {v0} / {v1}',
  );
  static const UiCopy notJudgedMicrophone = (
    'Not judged: timing, how long you hold the keys, loudness, pedal and fingering.',
    'Değerlendirilmedi: zamanlama, tuşları ne kadar tuttuğun, ses gücü, pedal ve parmak numaraları.',
  );
  static const UiCopy notJudgedKeyboard = (
    'Not judged: loudness, pedal and fingering.',
    'Değerlendirilmedi: ses gücü, pedal ve parmak numaraları.',
  );
  static const UiCopy soundSynth = (
    'The piano sound of the app is made by a synthesizer. It is not a recording of a real piano.',
    'Uygulamanın piyano sesini bir sentezleyici üretir. Gerçek bir piyanonun kaydı değildir.',
  );
  static const UiCopy soundSample = (
    'The piano sound of the app is a recording of a real piano.',
    'Uygulamanın piyano sesi gerçek bir piyanonun kaydıdır.',
  );
  static const UiCopy notSaved = (
    'This result is not saved. Go back and tick the lesson off yourself when you\'re ready.',
    'Bu sonuç saklanmaz. Hazır olduğunda geri dönüp dersi tamamlandı diye kendin işaretle.',
  );
  static const UiCopy unavailable = (
    'This line can\'t be judged on this phone right now.',
    'Bu satır şu an bu telefonda değerlendirilemiyor.',
  );
  static const UiCopy noteRight = ('{v0}: right', '{v0}: doğru');
  static const UiCopy noteMissed = ('{v0}: not played', '{v0}: çalınmadı');
  static const UiCopy noteOther = (
    '{v0}: another note heard',
    '{v0}: başka nota duyuldu',
  );
  static const UiCopy noteUnheard = (
    '{v0}: not heard clearly',
    '{v0}: net duyulmadı',
  );
  static const UiCopy micOpen = (
    'The microphone is open only from Start to the end of the run.',
    'Mikrofon yalnız Başlat’tan denemenin sonuna kadar açıktır.',
  );
  static const UiCopy waiting = (
    'Waiting for this key: {v0}',
    'Beklenen tuş: {v0}',
  );
  static const UiCopy firstCounts = (
    'For each note, the first key heard clearly counts. Correcting it afterwards doesn\'t change the result.',
    'Her nota için net duyulan ilk tuş sayılır. Sonradan düzeltmek sonucu değiştirmez.',
  );
  static const UiCopy heard = (
    'Heard clearly: {v0} of {v1}. Only these are judged.',
    'Net duyulan: {v0} / {v1}. Yalnız bunlar değerlendirildi.',
  );
  static const UiCopy heardTip = (
    'Move the phone closer or play a little stronger, then try again.',
    'Telefonu yaklaştır ya da biraz daha güçlü çal, sonra yeniden dene.',
  );
  static const UiCopy marks = (
    '✓ right · ◆ another note · ◯ not played or not heard clearly',
    '✓ doğru · ◆ başka nota · ◯ çalınmadı ya da net duyulmadı',
  );
  static const UiCopy lengthsKey = (
    'The number after a note is how many beats it lasts; no number means one beat. A dash is a rest.',
    'Notanın yanındaki sayı kaç vuruş sürdüğünü gösterir; sayı yoksa bir vuruştur. Çizgi sus demektir.',
  );
  static const UiCopy micClick = (
    'You hear one bar of clicks first, then you play along with the click. Your timing is not judged.',
    'Önce bir ölçü klik duyarsın, sonra klikle birlikte çalarsın. Zamanlaman değerlendirilmez.',
  );
  static const UiCopy backToTest = ('Back to the test', 'Teste dön');
  static const UiCopy oneTry = (
    'This is one try. When it ends, go back to the test; for another try, start the part again.',
    'Bu tek bir deneme. Bitince teste dön; yeni bir deneme için bölümü yeniden başlat.',
  );
  static const UiCopy testNotCounted = (
    'This try doesn\'t count. Go back to the test and start the part again.',
    'Bu deneme sayılmaz. Teste dön ve bölümü yeniden başlat.',
  );
  static const UiCopy testMicrophone = (
    "This part can't run without microphone access. Allow it in the phone's settings, then press Start again. Nothing was judged.",
    "Bu bölüm mikrofon izni olmadan çalışmaz. Telefonun ayarlarından izin ver, sonra Başlat'a tekrar bas. Hiçbir şey değerlendirilmedi.",
  );
  static const UiCopy testNoneInUse = (
    'In use now: nothing. Connect a keyboard or choose the microphone to start.',
    'Şu an hiçbiri kullanılmıyor. Başlamak için klavye bağla ya da mikrofonu seç.',
  );
  static const UiCopy eitherHand = (
    'Play the keys one after another, with either hand. There is no beat to follow.',
    'Tuşları birer birer, istediğin elle çal. Uyman gereken bir vuruş yok.',
  );
  static const UiCopy testHeard = (
    'Heard clearly: {v0} of {v1}. In a test the others count as missed.',
    'Net duyulan: {v0} / {v1}. Testte ötekiler çalınmamış sayılır.',
  );

  static const UiCopy lineOf = ('Line {v0} of {v1}', 'Satır {v0} / {v1}');
  static const UiCopy nextLine = ('Next line', 'Sonraki satır');
  static const UiCopy newLine = ('Get a new line', 'Yeni bir satır al');
  static const UiCopy backToLesson = ('Back to the lesson', 'Derse dön');
  static const UiCopy readingNotCounted = (
    'This try doesn\'t count. You get a new line for the next one.',
    'Bu deneme sayılmaz. Sonraki deneme için yeni bir satır alırsın.',
  );
  static const UiCopy chordHint = (
    'Bass: one note on beat 1 of each bar that has a chord symbol, the letter of the symbol or the letter after the slash. Play it on the left, from {v0} up to {v1}. You see the bass notes after the try.',
    'Bas: akor sembolü olan her ölçünün 1. vuruşunda tek nota; sembolün harfi ya da eğik çizgiden sonraki harf. Onu solda, {v0} ile {v1} arasında çal. Bas notalarını denemeden sonra görürsün.',
  );
  static const UiCopy pickup = ('Pickup', 'Ön çekim');
  static const UiCopy spokenRest = ('rest', 'sus');
  static const UiCopy spokenBeats = ('beats: {v0}', 'vuruş: {v0}');
  static const UiCopy spokenStaccato = ('staccato', 'staccato');
  static const UiCopy spokenAccent = ('accent', 'aksan');
  static const UiCopy openLines = ('Read new lines', 'Yeni satırlar oku');

  static const List<UiCopy> all = [
    section,
    open,
    banner,
    inputTitle,
    microphone,
    cable,
    bluetooth,
    inUse,
    noneInUse,
    microphoneHow,
    microphoneNot,
    goesAwayKeyboard,
    goesAwayMicrophone,
    notConnected,
    connect,
    click,
    clickMicrophone,
    noClick,
    bar,
    rightHand,
    leftHand,
    countIn,
    playing,
    freePlaying,
    done,
    keyboardLost,
    interrupted,
    noMicrophone,
    noMicrophoneClick,
    resultTitle,
    judgedBy,
    rightKeys,
    otherNotes,
    extraKeys,
    together,
    lengths,
    onTime,
    notJudgedMicrophone,
    notJudgedKeyboard,
    soundSynth,
    soundSample,
    notSaved,
    unavailable,
    noteRight,
    noteMissed,
    noteOther,
    noteUnheard,
    micOpen,
    waiting,
    firstCounts,
    heard,
    heardTip,
    marks,
    lengthsKey,
    micClick,
    backToTest,
    oneTry,
    lineOf,
    nextLine,
    newLine,
    backToLesson,
    readingNotCounted,
    chordHint,
    pickup,
    spokenRest,
    spokenBeats,
    spokenStaccato,
    spokenAccent,
    openLines,
    testNotCounted,
    testMicrophone,
    testNoneInUse,
    eitherHand,
    testHeard,
  ];
}
