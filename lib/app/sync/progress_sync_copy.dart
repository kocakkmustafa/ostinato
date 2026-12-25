import '../ostinato_release_policy.dart';
import '../ui_copy.dart';

/// O2-089: lesson progress between two phones (`ProgressSyncCard`), the reset
/// while it is on, and the note of the progress copy. Mirrored in
/// `content/ui/progress-sync.json`; see `test/ui_copy_catalog_test.dart`.
abstract final class ProgressSyncCopy {
  static const UiCopy title = (
    'Sync lesson progress',
    'Ders ilerlemesini eşitle',
  );
  static const UiCopy body = (
    'Keeps your lesson progress the same on every phone where you sign in to this account and turn this on. Your lesson results, self-checks and test parts are then also stored in your Yula Lab account. Sound and video are never part of it.',
    'Bu hesapla giriş yapıp bunu açtığın her telefonda ders ilerlemeni aynı tutar. Ders sonuçların, öz-kontrollerin ve test bölümlerin o zaman Yula Lab hesabında da saklanır. Ses ve video buna hiçbir zaman dahil değildir.',
  );
  static const UiCopy off = (
    'Off. New results are saved on this phone and are not synced. Turning this off does not delete what is already in your account.',
    'Kapalı. Yeni sonuçların bu telefona kaydedilir ve eşitlenmez. Bunu kapatmak hesabında zaten olanı silmez.',
  );
  static const UiCopy syncing = ('Syncing…', 'Eşitleniyor…');
  static const UiCopy upToDate = (
    'This phone and your account are the same.',
    'Bu telefon ve hesabın aynı.',
  );
  static const UiCopy waiting = (
    'Waiting to sync. Your results are saved on this phone, and the app tries again by itself.',
    'Eşitleme bekliyor. Sonuçların bu telefonda kayıtlı ve uygulama kendiliğinden yeniden dener.',
  );
  static const UiCopy question = (
    'Syncing waits for your answer below.',
    'Eşitleme aşağıdaki yanıtını bekliyor.',
  );
  static const UiCopy pending = (
    'Lessons waiting to sync: {v0}',
    'Eşitlemeyi bekleyen ders: {v0}',
  );
  static const UiCopy lastSuccess = ('Last synced: {v0}', 'Son eşitleme: {v0}');
  static const UiCopy never = (
    'Never synced on this phone.',
    'Bu telefonda hiç eşitlenmedi.',
  );
  static const UiCopy syncNow = ('Sync now', 'Şimdi eşitle');
  static const UiCopy signInAgain = (
    'Your account did not accept the sign-in. Sign out and sign in again under Account to sync.',
    'Hesabın oturumu kabul etmedi. Eşitlemek için Hesap bölümünden çıkış yapıp yeniden giriş yap.',
  );
  static const UiCopy ageRequired = (
    'Syncing needs your birth month and year. You can enter them under Account. Until then your progress stays on this phone.',
    'Eşitleme için doğum ayın ve yılın gerekir. Bunları Hesap bölümünde girebilirsin. O zamana kadar ilerlemen bu telefonda kalır.',
  );
  static const UiCopy openAccount = ('Open Account', 'Hesabı aç');
  static const UiCopy closed = (
    'Syncing is not open for this account. Your progress stays on this phone, and everything else works as before.',
    'Eşitleme bu hesap için açık değil. İlerlemen bu telefonda kalır, diğer her şey eskisi gibi çalışır.',
  );
  static const UiCopy updateApp = (
    'The saved progress on this phone was written by a newer version of the app. Update the app to sync.',
    'Bu telefondaki kayıtlı ilerleme uygulamanın daha yeni bir sürümüyle yazılmış. Eşitlemek için uygulamayı güncelle.',
  );
  static const UiCopy phoneFailed = (
    'The saved progress on this phone could not be read or saved, so nothing was synced. Check that the phone has free space and try again.',
    'Bu telefondaki kayıtlı ilerleme okunamadı ya da kaydedilemedi, bu yüzden eşitleme yapılmadı. Telefonda boş yer olduğunu denetle ve yeniden dene.',
  );
  static const UiCopy joined = (
    'Lessons you practised on another phone too: {v0}. The results of both phones were kept and joined.',
    'Başka bir telefonda da çalıştığın ders: {v0}. İki telefonun sonuçları da korundu ve birleştirildi.',
  );
  static const UiCopy deletedElsewhere = (
    'Lessons whose progress you deleted on another phone: {v0}. It was removed here too.',
    'İlerlemesini başka bir telefonda sildiğin ders: {v0}. Buradan da kaldırıldı.',
  );
  static const UiCopy dismiss = ('OK', 'Tamam');
  static const UiCopy deletionPending = (
    'Your deletion has not reached your account. It is carried out there the next time this phone syncs.',
    'Silme işlemin hesabına ulaşmadı. Bu telefon bir sonraki eşitlemede onu orada da uygular.',
  );
  static const UiCopy older = (
    'This phone has results that are not in your account, for lessons whose progress was deleted there. Lessons: {v0}. They are not sent until you decide.',
    'Bu telefonda, ilerlemesi hesabından silinmiş dersler için hesabında olmayan sonuçlar var. Ders: {v0}. Sen karar verene kadar gönderilmezler.',
  );
  static const UiCopy olderKeep = ('Add them to my account', 'Hesabıma ekle');
  static const UiCopy olderDrop = ('Delete them from this phone', 'Bu telefondan sil');
  static const UiCopy olderDropConfirm = (
    'Deletes these results from this phone. They are not in your account, and this cannot be undone.',
    'Bu sonuçları bu telefondan siler. Hesabında yoklar ve bu işlem geri alınamaz.',
  );
  static const UiCopy resetQuestion = (
    'You reset your lesson progress on this phone while syncing was off, but your account still has progress. What should happen to it?',
    'Eşitleme kapalıyken bu telefonda ders ilerlemeni sıfırladın, ama hesabında hâlâ ilerleme var. Ona ne olsun?',
  );
  static const UiCopy resetKeep = (
    'Bring it back to this phone',
    'Bu telefona geri getir',
  );
  static const UiCopy resetEverywhere = (
    'Delete it everywhere',
    'Her yerden sil',
  );
  static const UiCopy resetEverywhereBody = (
    'Deletes your lesson progress, self-checks and passed test parts from this phone, from your account and from your other phones that sync. The ear-training weak points, the bar waiting to be played again and the camera summaries of the sitting lesson on this phone are deleted too. This cannot be undone. Your account itself stays.',
    'Ders ilerlemeni, öz-kontrollerini ve geçtiğin test bölümlerini bu telefondan, hesabından ve eşitlenen diğer telefonlarından siler. Bu telefondaki kulak eğitimi zayıf noktaların, yeniden çalınmayı bekleyen ölçü ve oturuş dersinin kamera özetleri de silinir. Bu işlem geri alınamaz. Hesabının kendisi kalır.',
  );

  /// Shown only while [ostinatoVoiceAvailable] is true (`docs/openings/README.md`).
  static const UiCopy resetEverywhereBodyVoice = (
    'Deletes your lesson progress, self-checks and passed test parts from this phone, from your account and from your other phones that sync. The ear-training weak points, the bar waiting to be played again, the camera summaries of the sitting lesson and the speaking pitch, the range and the age answer saved for the voice course are deleted from this phone too. If singing is closed for now, for example for a rest, the reset does not open it earlier. This cannot be undone. Your account itself stays.',
    'Ders ilerlemeni, öz-kontrollerini ve geçtiğin test bölümlerini bu telefondan, hesabından ve eşitlenen diğer telefonlarından siler. Kulak eğitimindeki zayıf noktaların, yeniden çalınmayı bekleyen ölçü, oturuş dersinin kamera özetleri ve ses kursu için kaydedilen konuşma perden, ses aralığın ve yaş yanıtın da bu telefondan silinir. Söyleme şu an kapalıysa, örneğin dinlenme için, sıfırlama onu daha erken açmaz. Bu işlem geri alınamaz. Hesabının kendisi kalır.',
  );

  /// The same answer, given to [resetQuestion]: practice after the reset stays.
  static const UiCopy resetAnswerBody = (
    'Deletes the lesson progress, self-checks and passed test parts in your account, also from your other phones that sync. What you practised on this phone after the reset stays. This cannot be undone. Your account itself stays.',
    'Hesabındaki ders ilerlemesini, öz-kontrolleri ve geçilen test bölümlerini siler; eşitlenen diğer telefonlarından da. Sıfırlamadan sonra bu telefonda çalıştıkların kalır. Bu işlem geri alınamaz. Hesabının kendisi kalır.',
  );
  static const UiCopy guestOffer = (
    'This phone has lesson progress made without signing in. It is not in your account.',
    'Bu telefonda giriş yapmadan oluşmuş ders ilerlemesi var. Hesabında değil.',
  );
  static const UiCopy guestAdd = ('Add it to this account', 'Bu hesaba ekle');
  static const UiCopy guestLeave = ('Leave it out', 'Dışarıda bırak');
  static const UiCopy guestConfirm = (
    'Add it only if it is your own practice. Once it is joined with your account it cannot be separated again. It also stays on this phone for use without signing in.',
    'Yalnız kendi çalışmansa ekle. Hesabınla birleştikten sonra yeniden ayrılamaz. Giriş yapmadan kullanım için bu telefonda da kalır.',
  );
  static const UiCopy refused = (
    'Lessons your account did not accept: {v0}. Their results stay on this phone.',
    'Hesabının kabul etmediği ders: {v0}. Sonuçları bu telefonda kalıyor.',
  );
  static const UiCopy accountFull = (
    'Your account has no room for more progress. New results stay on this phone.',
    'Hesabında daha fazla ilerleme için yer yok. Yeni sonuçlar bu telefonda kalıyor.',
  );
  static const UiCopy newerRecords = (
    'Lessons saved by a newer version of the app: {v0}. Update the app on this phone to sync them.',
    'Uygulamanın daha yeni bir sürümüyle kaydedilen ders: {v0}. Eşitlemek için bu telefonda uygulamayı güncelle.',
  );
  static const UiCopy answerFailed = (
    'That could not be saved. Try again.',
    'Bu kaydedilemedi. Yeniden dene.',
  );
  static const UiCopy copyNotFresh = (
    'Syncing did not finish first, so newer results from your other phones may be missing from this copy.',
    'Önce eşitleme tamamlanmadı; diğer telefonlarındaki daha yeni sonuçlar bu kopyada eksik olabilir.',
  );

  static UiCopy resetEverywhereNow({bool voice = ostinatoVoiceAvailable}) =>
      voice ? resetEverywhereBodyVoice : resetEverywhereBody;

  static const List<UiCopy> all = [
    title,
    body,
    off,
    syncing,
    upToDate,
    waiting,
    question,
    pending,
    lastSuccess,
    never,
    syncNow,
    signInAgain,
    ageRequired,
    openAccount,
    closed,
    updateApp,
    phoneFailed,
    joined,
    deletedElsewhere,
    dismiss,
    deletionPending,
    older,
    olderKeep,
    olderDrop,
    olderDropConfirm,
    resetQuestion,
    resetKeep,
    resetEverywhere,
    resetEverywhereBody,
    resetEverywhereBodyVoice,
    resetAnswerBody,
    guestOffer,
    guestAdd,
    guestLeave,
    guestConfirm,
    refused,
    accountFull,
    newerRecords,
    answerFailed,
    copyNotFresh,
  ];
}
