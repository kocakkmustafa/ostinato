import '../ui_copy.dart';

/// OST-UX-05b stage copy. Pairs marked "shared" are identical to pairs that
/// already carry a message id (OST-UX-04, the practice screen), so they reuse
/// those ids and translations; the rest are new reviewed pairs with ids in
/// all 14 catalogs. Nothing here promises a future feature or says "wrong".
abstract final class StageCopy {
  // shared
  static const UiCopy play = ('Play', 'Çal');
  static const UiCopy handleOther = ('Another practice', 'Başka çalış');
  static const UiCopy handlePath = ('My path', 'Yolum');
  static const UiCopy handleSetup = ('Setup', 'Kurulum');
  static const UiCopy continueLine = (
    'Continue: level {v0}, module {v1}',
    'Devam: {v0}. seviye, {v1}. modül',
  );
  static const UiCopy reference = ('Reference', 'Referans');
  static const UiCopy tryAgain = ('Try again', 'Tekrar dene');
  static const UiCopy loading = ('Loading…', 'Yükleniyor…');
  // new (05h2: the stage could not read its data / took too long)
  static const UiCopy loadFailed = (
    'Your practice could not be loaded.',
    'Çalışman yüklenemedi.',
  );
  // shared (v1 practice list: same pair, same id; the read worked and there
  // is no measured lesson, which is not a load failure)
  static const UiCopy noMeasuredLesson = (
    'No measured lessons in this build.',
    'Bu sürümde ölçülü ders yok.',
  );
  static const UiCopy guitar = ('Guitar', 'Gitar');
  static const UiCopy historyTitle = ('History', 'Geçmiş');

  // new
  static const UiCopy justStarting = ('Just starting', 'Yeni başlıyorsun');
  static const UiCopy tools = ('Tools', 'Araçlar');
  static const UiCopy metronome = ('Metronome', 'Metronom');
  static const UiCopy loop = ('Loop', 'Döngü');
  static const UiCopy help = ('Help', 'Yardım');
  static const UiCopy pinMetronome = (
    'Keep the metronome in view',
    'Metronomu görünür tut',
  );
  static const UiCopy runNotCompleted = (
    'Run not completed: not measured, no pass recorded.',
    'Tur tamamlanmadı: ölçülmedi, geçiş kaydedilmedi.',
  );

  // new (05d, ek A: Play could not verify the membership; not a refusal)
  static const UiCopy startNotVerified = (
    'The membership could not be checked just now. Tap Play to try again.',
    'Üyelik şu an doğrulanamadı. Çal\'a dokunup tekrar dene.',
  );

  // new (05d: "My path" drawer)
  static const UiCopy historyEmpty = (
    'Play once; your run shows up here.',
    'Bir kez çal; turun burada görünür.',
  );
  static const UiCopy pathReadFailed = (
    'Your path could not be read.',
    'Yolun okunamadı.',
  );
  static const UiCopy whyFirstModule = (
    'Why this one: it is the first module of the course.',
    'Neden bu: kursun ilk modülü.',
  );
  static const UiCopy whyGateMeasured = (
    'Why this one: the checkpoint before it was passed by measurement.',
    'Neden bu: ondan önceki geçiş dersi ölçümle geçildi.',
  );
  static const UiCopy whyGateNotMeasured = (
    'Why this one: the checkpoint before it was done as a self-check, not measured.',
    'Neden bu: ondan önceki geçiş dersi öz-kontrolle yapıldı, ölçülmedi.',
  );
  static const UiCopy whyGateAnswered = (
    'Why this one: you passed the questions of the checkpoint before it; it was not measured.',
    'Neden bu: ondan önceki geçiş dersinin sorularını geçtin; ölçülmedi.',
  );
  static const UiCopy whyEarlierProgress = (
    'Why this one: you already have progress in this module.',
    'Neden bu: bu modülde zaten ilerlemen var.',
  );
  static const UiCopy earLine = (
    '{v0} lessons played, {v1} runs',
    '{v0} ders çalındı, {v1} tur',
  );
  static const UiCopy bestTempo = ('Best tempo ♩={v0}', 'En iyi tempo ♩={v0}');
  // O2-085-T2: one real run, or separate highs with a label each (ShownBest).
  static const UiCopy fastestPassedRun = (
    'Fastest passed run ♩={v0}',
    'Geçtiğin en hızlı tur ♩={v0}',
  );
  static const UiCopy bestRunNotPassed = (
    'Best full run so far ♩={v0}, not passed',
    'Şimdiye kadarki en iyi tam tur ♩={v0}, geçilmedi',
  );
  static const UiCopy highestHeard = ('Heard (highest)', 'Duyulma (en yüksek)');
  static const UiCopy highestAccuracy = (
    'Accuracy (highest)',
    'Doğruluk (en yüksek)',
  );
  static const UiCopy oneRunNote = (
    'Where a row names a run, heard and accuracy are both from that run. Of the runs you passed, the fastest is shown. Another run may have had higher values, so a number here can be lower than before.',
    'Satırda bir tur yazıyorsa duyulma ve doğruluk o turdan gelir. Geçtiğin turlardan en hızlısı gösterilir. Başka bir turda daha yüksek değerler çıkmış olabilir; bu yüzden buradaki bir sayı öncekinden düşük olabilir.',
  );
  static const UiCopy highsNote = (
    'The highest values and the best tempo can come from different runs. Pass a full run at your best tempo or faster, and that one run is shown here instead.',
    'En yüksek değerler ve en iyi tempo farklı turlardan gelebilir. En iyi temponda ya da daha hızlı tam bir turu geçersen burada onların yerine o tek tur gösterilir.',
  );
  static const UiCopy highsNoteNoTempo = (
    'The highest values can come from different runs. Play one full run without a loop or waiting, and that one run is shown here instead.',
    'En yüksek değerler farklı turlardan gelebilir. Döngü ve bekleme olmadan tam bir tur çalarsan burada onların yerine o tek tur gösterilir.',
  );
  static const UiCopy weeklyLine = (
    'Weekly goal: {v0} of {v1} days this week',
    'Haftalık hedef: bu hafta {v1} günden {v0}',
  );
  static const UiCopy heardLabel = ('Heard', 'Duyulma');
  static const UiCopy accuracyLabel = ('Accuracy', 'Doğruluk');

  // new (05c: the "Another practice" layer's suggestion line)
  static const UiCopy suggestPickUp = (
    'Pick up where you stopped.',
    'Kaldığın yerden devam et.',
  );
  static const UiCopy suggestMoveCloser = (
    'Some notes were not heard. Move closer to the microphone and play again.',
    'Bazı notalar duyulmadı. Mikrofona yaklaşıp yeniden çal.',
  );
  static const UiCopy suggestListenFirst = (
    'Some notes sounded different. Listen to the reference first, then play.',
    'Bazı notalar farklı çıktı. Önce referansı dinle, sonra çal.',
  );
  static const UiCopy suggestSlowDown = (
    'The timing drifted. Lower the tempo a little.',
    'Zamanlama kaydı. Tempoyu biraz düşür.',
  );

  // shared (05f: the same pairs the settings screens already carry)
  static const UiCopy settings = ('Settings', 'Ayarlar');
  static const UiCopy account = ('Account', 'Hesap');
  static const UiCopy membership = ('Membership', 'Üyelik');
  static const UiCopy microphone = ('Microphone', 'Mikrofon');

  // new (05f: microphone refusal mode and the setup / device layer). Plain
  // statements of what is and is not measured; no blame, no future promise.
  static const UiCopy listeningOff = ('Listening is off', 'Dinleme kapalı');
  static const UiCopy listeningOffWhy = (
    "The microphone is not allowed, so nothing is measured. The metronome and the reference work; the tuner needs the microphone. You can allow it in the phone's settings.",
    'Mikrofon izni verilmediği için ölçüm yapılmıyor. Metronom ve referans çalışır; akort aleti mikrofon ister. Telefonun ayarlarından izin verebilirsin.',
  );
  static const UiCopy counterOff = (
    'Counter: not measured',
    'Sayaç: ölçülmüyor',
  );
  static const UiCopy goToSettings = (
    'Go to phone settings',
    'Telefon ayarlarına git',
  );
  static const UiCopy muteHint = ('Hide', 'Gizle');
  static const UiCopy deviceTitle = ('Setup and device', 'Kurulum ve cihaz');
  static const UiCopy micAllowed = (
    'Microphone: allowed',
    'Mikrofon: izin verildi',
  );
  static const UiCopy micDenied = (
    'Microphone: no permission',
    'Mikrofon: izin yok',
  );
  static const UiCopy micBlocked = (
    'Microphone: permission off',
    'Mikrofon: izin kapalı',
  );
  static const UiCopy micRestricted = (
    'Microphone: restricted',
    'Mikrofon: kısıtlı',
  );
  static const UiCopy latencyCalibration = (
    'Latency calibration',
    'Gecikme kalibrasyonu',
  );
  static const UiCopy noiseUnknown = (
    'Room noise: not measured',
    'Ortam gürültüsü: ölçülmedi',
  );
  static const UiCopy noiseQuiet = (
    'Room noise: quiet',
    'Ortam gürültüsü: sessiz',
  );
  static const UiCopy noiseSome = (
    'Room noise: a little noisy',
    'Ortam gürültüsü: biraz gürültülü',
  );
  static const UiCopy noiseLoud = (
    'Room noise: very noisy',
    'Ortam gürültüsü: çok gürültülü',
  );

  /// Pairs that need a new message id (not yet in the table).
  static const List<UiCopy> newPairs = [
    justStarting,
    tools,
    metronome,
    loop,
    help,
    pinMetronome,
    runNotCompleted,
    suggestPickUp,
    suggestMoveCloser,
    suggestListenFirst,
    suggestSlowDown,
    startNotVerified,
    historyEmpty,
    pathReadFailed,
    whyFirstModule,
    whyGateMeasured,
    whyGateNotMeasured,
    whyEarlierProgress,
    earLine,
    bestTempo,
    fastestPassedRun,
    bestRunNotPassed,
    highestHeard,
    highestAccuracy,
    oneRunNote,
    highsNote,
    highsNoteNoTempo,
    weeklyLine,
    listeningOff,
    listeningOffWhy,
    counterOff,
    goToSettings,
    muteHint,
    deviceTitle,
    micAllowed,
    micDenied,
    micBlocked,
    micRestricted,
    latencyCalibration,
    noiseUnknown,
    noiseQuiet,
    noiseSome,
    noiseLoud,
    loadFailed,
  ];

  static const List<UiCopy> all = [
    play,
    handleOther,
    handlePath,
    handleSetup,
    continueLine,
    reference,
    tryAgain,
    loading,
    noMeasuredLesson,
    guitar,
    historyTitle,
    heardLabel,
    accuracyLabel,
    settings,
    account,
    membership,
    microphone,
    ...newPairs,
  ];
}

/// O2-079 copy. No "wrong", no "fail", no lost streak: a bar that is not there
/// yet or was not heard is said plainly and costs nothing.
abstract final class NextDayRepeatCopy {
  static const UiCopy title = (
    'One bar to play again',
    'Yeniden çalınacak tek ölçü',
  );
  static const UiCopy target = (
    'Target: bar {v0} at {v1}',
    'Hedef: {v0}. ölçü, {v1}',
  );
  static const UiCopy targetFree = (
    'Target: bar {v0}, at your own pace',
    'Hedef: {v0}. ölçü, kendi hızında',
  );
  static const UiCopy withHelp = ('With help', 'Yardımla');
  static const UiCopy laterDay = ('On a later day', 'Sonraki bir gün');
  static const UiCopy attempt = ('Try {v0}', '{v0}. deneme');
  static const UiCopy matched = ('Matched the line', 'Yazılanla örtüştü');
  static const UiCopy matchedAlone = (
    'Matched the line, without help',
    'Yazılanla örtüştü, yardımsız',
  );
  static const UiCopy practising = ('Still practising', 'Çalışma sürüyor');
  static const UiCopy unclear = ('Unclear: no result', 'Belirsiz: sonuç yok');
  static const UiCopy onMyOwn = (
    'On your own: not measured',
    'Kendin çalıştın: ölçülmedi',
  );
  static const UiCopy notPlayed = ('Not played yet', 'Henüz çalınmadı');
  static const UiCopy comesBack = (
    'It comes back tomorrow, without the notes.',
    'Yarın, notalar olmadan geri gelir.',
  );
  static const UiCopy dueNow = (
    'Play it once from memory. The example opens after your try.',
    'Bir kez ezberden çal. Örnek, denemenden sonra açılır.',
  );
  static const UiCopy unclearHelp = (
    'I could not hear enough to tell. It does not count against you. Try again, check the setup or practise on your own.',
    'Karar verecek kadar duyamadım. Bu aleyhine sayılmaz. Tekrar dene, kurulumu kontrol et ya da kendin çalış.',
  );
  static const UiCopy playFromMemory = ('Play from memory', 'Ezberden çal');
  static const UiCopy practiseBar = ('Practise this bar', 'Bu ölçüyü çalış');
  static const UiCopy practisedAlone = (
    'I practised on my own',
    'Kendim çalıştım',
  );
  static const UiCopy logTitle = (
    'Bars played again on a later day',
    'Sonraki bir gün yeniden çalınan ölçüler',
  );
  static const UiCopy logRow = ('{v0}, bar {v1}', '{v0}, {v1}. ölçü');

  static const List<UiCopy> all = [
    title,
    target,
    targetFree,
    withHelp,
    laterDay,
    attempt,
    matched,
    matchedAlone,
    practising,
    unclear,
    onMyOwn,
    notPlayed,
    comesBack,
    dueNow,
    unclearHelp,
    playFromMemory,
    practiseBar,
    practisedAlone,
    logTitle,
    logRow,
  ];
}
