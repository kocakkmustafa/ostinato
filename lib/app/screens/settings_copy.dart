import '../ostinato_release_policy.dart';
import '../ui_copy.dart';

/// Settings copy. Mirrored in `content/ui/settings.json`; see
/// `test/ui_copy_catalog_test.dart`.
abstract final class SettingsCopy {
  /// Settings → Microphone (store review 2026-11-02): measured practice
  /// uses the share of notes heard as correct, and permission is asked at
  /// the first measurement (setup, tuner or lesson).
  static const UiCopy micBody = (
    'In measured practice the microphone listens to the notes you play and the rhythms you clap. A lesson is passed when a high enough share of its notes is heard as correct; the share needed rises with the level. Permission is asked the first time something is measured. Audio is processed on this device and is not uploaded; what you play is not recorded unless you turn on listening back to your own recording. Stopping, leaving the screen, changing account or moving the app to the background closes the microphone.',
    'Ölçülü pratikte mikrofon çaldığın notaları ve alkışladığın ritimleri dinler. Notalarının yeterli bir kısmı doğru duyulduğunda ders geçilir; gereken oran seviyeyle artar. İzin, ilk ölçümde istenir. Ses bu cihazda işlenir ve yüklenmez; kendi kaydını dinleme seçeneğini açmadıkça çaldığın kaydedilmez. Durdurmak, ekrandan çıkmak, hesap değiştirmek veya uygulamayı arka plana almak mikrofonu kapatır.',
  );

  /// Shown only while [ostinatoVoiceAvailable] is true (`docs/openings/README.md`).
  static const UiCopy micBodyVoice = (
    'In measured practice the microphone listens to the notes you play or sing and the rhythms you clap. A lesson is passed when a high enough share of its notes is heard as correct; the share needed rises with the level. Permission is asked the first time something is measured. Audio is processed on this device and is not uploaded; the singing tasks are not recorded, and what you play is not recorded unless you turn on listening back to your own recording. Stopping, leaving the screen, changing account or moving the app to the background closes the microphone.',
    'Ölçülü pratikte mikrofon çaldığın ya da söylediğin notaları ve alkışladığın ritimleri dinler. Notalarının yeterli bir kısmı doğru duyulduğunda ders geçilir; gereken oran seviyeyle artar. İzin, ilk ölçümde istenir. Ses bu cihazda işlenir ve yüklenmez; söyleme görevleri kaydedilmez, kendi kaydını dinleme seçeneğini açmadıkça çaldığın da kaydedilmez. Durdurmak, ekrandan çıkmak, hesap değiştirmek veya uygulamayı arka plana almak mikrofonu kapatır.',
  );

  /// OST-017: the honest label. All 690 lessons carry `expertPending: true`
  /// (no music teacher has signed off), so the app never says its content was
  /// designed, reviewed or approved by experts and says this instead. No time
  /// word ("yet", "soon"), no number. Also for the course list / reader (the
  /// interface owner places it there).
  static const UiCopy expertReviewPending = (
    'No outside expert has reviewed the lessons.',
    'Dersleri dışarıdan bir uzman gözden geçirmedi.',
  );

  /// Settings → About this build; followed by [DeviceAccuracyCopy.note]. Carries
  /// [expertReviewPending] word for word (test-bound, 14 languages).
  static const UiCopy aboutPosture = (
    'No outside expert has reviewed the lessons. Every posture reference is built from teaching footage filmed waist-up, which is why nothing below your hips is read.',
    'Dersleri dışarıdan bir uzman gözden geçirmedi. Tüm duruş referansları belden yukarı çekilmiş eğitim görüntülerine dayanır; bu yüzden kalçanın altı okunmaz.',
  );

  /// OST-131 — Settings → reset lesson progress (card, confirm dialog,
  /// result) and the one-time notice after a damaged progress file was set
  /// aside. No promise wording; the dialog says plainly it cannot be undone.
  static const UiCopy progressResetTitle = (
    'Reset lesson progress',
    'Ders ilerlemesini sıfırla',
  );

  static const UiCopy progressResetBody = (
    'Removes your lesson progress, self-checks, passed test parts, ear-training weak points and the camera summaries of the sitting lesson from this device. Your streak and weekly goal stay. This cannot be undone. Your account is not affected.',
    'Ders ilerlemeni, öz-kontrollerini, geçtiğin test bölümlerini, kulak eğitimindeki zayıf noktalarını ve oturuş dersinin kamera özetlerini bu cihazdan siler. Serin ve haftalık hedefin kalır. Bu işlem geri alınamaz. Hesabın etkilenmez.',
  );

  /// Shown only while [ostinatoVoiceAvailable] is true (`docs/openings/README.md`).
  static const UiCopy progressResetBodyVoice = (
    'Removes your lesson progress, self-checks, passed test parts, ear-training weak points, the bar waiting to be played again, the camera summaries of the sitting lesson and the speaking pitch, the range and the age answer saved for the voice course from this device. If singing is closed for now, for example for a rest, the reset does not open it earlier. Your streak and weekly goal stay. This cannot be undone. Your account is not affected.',
    'Ders ilerlemeni, öz-kontrollerini, geçtiğin test bölümlerini, kulak eğitimindeki zayıf noktalarını, yeniden çalınmayı bekleyen ölçüyü, oturuş dersinin kamera özetlerini ve ses kursu için kaydedilen konuşma perdeni, ses aralığını ve yaş yanıtını bu cihazdan siler. Söyleme şu an kapalıysa, örneğin dinlenme için, sıfırlama onu daha erken açmaz. Serin ve haftalık hedefin kalır. Bu işlem geri alınamaz. Hesabın etkilenmez.',
  );

  static const UiCopy cameraBody = (
    'The camera is optional and opens only when you start it in a guitar lesson. The image is processed on this device; Ostinato never saves it and never sends it. When the camera part of the sitting lesson runs to its end, a short summary is saved on this phone and is not synced: the date, the length, how many readings were taken and how many of them showed a lean. You can delete these summaries here; “Reset lesson progress” removes them too.',
    'Kamera isteğe bağlıdır; yalnız bir gitar dersinde sen başlatınca açılır. Görüntü bu cihazda işlenir; Ostinato onu asla kaydetmez, asla göndermez. Oturuş dersinin kamera bölümü sonuna kadar çalışınca kısa bir özet bu telefona kaydedilir ve eşitlenmez: tarihi, süresi, kaç okuma yapıldığı ve bunların kaçında eğilme görüldüğü. Bu özetleri buradan silebilirsin; “Ders ilerlemesini sıfırla” da siler.',
  );

  /// O2-078: the learner deletes only the camera summaries.
  static const UiCopy cameraDelete = (
    'Delete camera summaries',
    'Kamera özetlerini sil',
  );

  static const UiCopy cameraDeleteBody = (
    'Deletes the saved camera summaries of the sitting lesson from this phone. Each account, and practice without an account, has its own summaries: only the current ones are deleted. Your lesson progress stays. This cannot be undone.',
    'Oturuş dersinin kayıtlı kamera özetlerini bu telefondan siler. Her hesabın ve hesapsız çalışmanın özetleri ayrıdır; yalnız şu an kullandığının özetleri silinir. Ders ilerlemen kalır. Bu işlem geri alınamaz.',
  );

  static const UiCopy cameraDeleteDone = (
    'Camera summaries deleted.',
    'Kamera özetleri silindi.',
  );

  static const UiCopy cameraDeleteFailed = (
    'Camera summaries could not be deleted. Try again.',
    'Kamera özetleri silinemedi. Tekrar dene.',
  );

  static const UiCopy progressResetConfirm = (
    'Reset progress',
    'İlerlemeyi sıfırla',
  );

  static const UiCopy progressResetCancel = ('Cancel', 'Vazgeç');

  static const UiCopy progressResetDone = (
    'Lesson progress reset.',
    'Ders ilerlemesi sıfırlandı.',
  );

  static const UiCopy progressResetFailed = (
    'Progress could not be reset. Try again.',
    'İlerleme sıfırlanamadı. Tekrar dene.',
  );

  static const UiCopy progressQuarantined = (
    'Your saved lesson progress could not be read, so the course starts from the beginning. The damaged file stays on this device and is not sent anywhere. You can reset progress in Settings.',
    'Kayıtlı ders ilerlemen okunamadı, bu yüzden kurs baştan başlıyor. Hasarlı dosya bu cihazda kalır ve hiçbir yere gönderilmez. İlerlemeyi Ayarlar\'dan sıfırlayabilirsin.',
  );

  /// OST-270: the one-time notice when the saved progress was written by a
  /// NEWER version of the app (OST-227). It is not damage, so it never says
  /// "damaged" or "could not be read"; it only states what this version does.
  static const UiCopy progressNewerVersion = (
    'Your saved progress was written by a newer version of the app, so this version does not show it and does not save new progress. Your saved file is left as it is.',
    'Kayıtlı ilerlemen uygulamanın daha yeni bir sürümü tarafından yazılmış; bu sürüm onu göstermiyor ve yeni ilerlemeni kaydetmiyor. Kayıtlı dosyan olduğu gibi duruyor.',
  );

  /// O2-087: the line under [progressNewerVersion]: what the learner can do.
  static const UiCopy progressUpdateToSee = (
    'Update the app to see your saved progress.',
    'Kayıtlı ilerlemeni görmek için uygulamayı güncelle.',
  );

  /// What happened to a newer app's file and what the learner can do.
  static const List<UiCopy> newerVersionLines = [
    progressNewerVersion,
    progressUpdateToSee,
  ];

  /// O2-087: Settings → copy the lesson progress as text (`ProgressExport`).
  static const UiCopy progressCopyTitle = (
    'Copy your progress',
    'İlerlemeni kopyala',
  );

  static const UiCopy progressCopyBody = (
    'Copies your lesson results, self-checks and test parts as readable text (JSON). Paste it where you want to keep it. The copy has no email address, purchase or sound recording. This version cannot load the copy back into the app.',
    'Ders sonuçlarını, öz-kontrollerini ve test bölümlerini okunabilir metin (JSON) olarak kopyalar. Saklamak istediğin yere yapıştır. Kopyada e-posta adresi, satın alma bilgisi veya ses kaydı yoktur. Bu sürüm kopyayı uygulamaya geri yükleyemez.',
  );

  static const UiCopy progressCopyButton = (
    'Copy progress',
    'İlerlemeyi kopyala',
  );

  static const UiCopy progressCopyDone = (
    'Progress copied. Paste it where you want to keep it.',
    'İlerleme kopyalandı. Saklamak istediğin yere yapıştır.',
  );

  static const UiCopy progressCopyNothing = (
    'There is no saved lesson progress to copy.',
    'Kopyalanacak kayıtlı ders ilerlemesi yok.',
  );

  static const UiCopy progressCopyFailed = (
    'Progress could not be copied. Try again.',
    'İlerleme kopyalanamadı. Tekrar dene.',
  );

  static const List<UiCopy> progressCopy = [
    progressResetTitle,
    progressResetBody,
    progressResetBodyVoice,
    cameraBody,
    cameraDelete,
    cameraDeleteBody,
    cameraDeleteDone,
    cameraDeleteFailed,
    progressResetConfirm,
    progressResetCancel,
    progressResetDone,
    progressResetFailed,
    progressQuarantined,
    progressNewerVersion,
    progressUpdateToSee,
    progressCopyTitle,
    progressCopyBody,
    progressCopyButton,
    progressCopyDone,
    progressCopyNothing,
    progressCopyFailed,
  ];

  /// OST-205: advisory notice when the server recommends a newer version.
  static const UiCopy updateRecommended = (
    'A new version is available. We recommend updating the app. You can keep using it as before.',
    'Yeni bir sürüm var; uygulamayı güncellemeni öneririz. Eskisi gibi kullanmaya devam edebilirsin.',
  );

  static UiCopy micNow({bool voice = ostinatoVoiceAvailable}) =>
      voice ? micBodyVoice : micBody;

  static UiCopy progressResetNow({bool voice = ostinatoVoiceAvailable}) =>
      voice ? progressResetBodyVoice : progressResetBody;

  static const List<UiCopy> all = [
    micBody,
    micBodyVoice,
    updateRecommended,
    expertReviewPending,
    aboutPosture,
    ...progressCopy,
  ];
}
