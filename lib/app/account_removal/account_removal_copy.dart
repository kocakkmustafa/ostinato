import '../ui_copy.dart';

/// O2-060: the question at a sign-out, the receipt after a removal and the
/// recent sign-in for a new password. Mirrored in
/// `content/ui/account-removal.json`; see `test/ui_copy_catalog_test.dart`.
abstract final class AccountRemovalCopy {
  static const UiCopy askTitle = (
    'Sign out of this phone?',
    'Bu telefondan çıkış yapılsın mı?',
  );
  static const UiCopy askHistory = (
    'Your lesson results and practice data are saved on this phone, not in your Yula Lab account. If you remove them, they cannot be brought back.',
    'Ders sonuçların ve çalışma verilerin Yula Lab hesabında değil, bu telefonda kayıtlı. Kaldırırsan geri getirilemez.',
  );
  static const UiCopy askHistorySync = (
    'If lesson sync is on, lesson progress that was already synced comes back when you sign in again. Everything else you remove from this phone cannot be brought back.',
    'Ders eşitlemesi açıksa, önceden eşitlenmiş ders ilerlemen yeniden giriş yaptığında geri gelir. Bu telefondan kaldırdığın diğer her şey geri getirilemez.',
  );
  static const UiCopy askKeep = (
    'If you keep your data, it stays on this phone and opens again when you sign in to this account.',
    'Verilerini saklarsan bu telefonda kalır ve bu hesaba yeniden giriş yaptığında açılır.',
  );
  static const UiCopy removeData = (
    'Sign out and remove my data',
    'Çıkış yap ve verilerimi kaldır',
  );
  static const UiCopy keepData = (
    'Sign out and keep my data',
    'Çıkış yap ve verilerimi sakla',
  );
  static const UiCopy deletedTitle = (
    'Your account is deleted',
    'Hesabın silindi',
  );
  static const UiCopy removedTitle = (
    'Your data is removed from this phone',
    'Verilerin bu telefondan kaldırıldı',
  );
  static const UiCopy date = (
    'Removed from this phone: {v0}',
    'Bu telefondan kaldırıldı: {v0}',
  );
  static const UiCopy number = (
    'Receipt number: {v0}',
    'Makbuz numarası: {v0}',
  );
  static const UiCopy deletedWhat = (
    'Deleted: your Yula Lab account and what Ostinato saved for it on this phone.',
    "Silinenler: Yula Lab hesabın ve Ostinato'nun bu hesap için bu telefona kaydettikleri.",
  );
  static const UiCopy deletedReturn = (
    'A deleted account cannot be brought back, and neither can its practice history.',
    'Silinen hesap ve çalışma geçmişi geri getirilemez.',
  );
  static const UiCopy deletedSubscription = (
    'Deleting the account does not end a store subscription. Cancel it in the App Store or on Google Play. If you want to keep using it, create a new account and restore your purchases on the membership page.',
    "Hesabı silmek mağaza aboneliğini bitirmez. Aboneliği App Store'da ya da Google Play'de iptal et. Kullanmayı sürdürmek istersen yeni bir hesap oluştur ve üyelik sayfasında satın alımlarını geri yükle.",
  );
  static const UiCopy removedWhat = (
    'You signed out and chose to remove your data. Removed from this phone: your lesson results, practice history, goals and choices of this account.',
    'Çıkış yaptın ve verilerini kaldırmayı seçtin. Bu telefondan kaldırılanlar: bu hesabın ders sonuçları, çalışma geçmişi, hedefleri ve tercihleri.',
  );
  static const UiCopy removedReturn = (
    'Your Yula Lab account and your membership are not deleted. Sign in again to use them.',
    'Yula Lab hesabın ve üyeliğin silinmedi. Kullanmak için yeniden giriş yap.',
  );
  static const UiCopy stays = (
    'Still on this phone: some app settings (such as the language), the results of Setup, practice done without an account, and the data of other accounts.',
    'Bu telefonda kalanlar: bazı uygulama ayarları (dil gibi), Kurulum sonuçları, hesapsız yapılan çalışmalar ve diğer hesapların verileri.',
  );
  static const UiCopy numberUse = (
    'With the receipt number, support can check that the account was deleted. It contains no name and no e-mail address.',
    'Destek ekibi makbuz numarasıyla hesabın silindiğini doğrulayabilir. Numarada ad ya da e-posta adresi yoktur.',
  );
  static const UiCopy unfinished = (
    'Some files are still on this phone. Open the app again with an internet connection, and it removes them by itself.',
    'Bazı dosyalar hâlâ bu telefonda. Uygulamayı internet bağlantısıyla yeniden aç, kalanları kendiliğinden kaldırır.',
  );
  static const UiCopy notSaved = (
    'The app does not save this receipt. Copy it if you want to keep it.',
    'Uygulama bu makbuzu saklamaz. Saklamak istersen kopyala.',
  );
  static const UiCopy copy = ('Copy receipt', 'Makbuzu kopyala');
  static const UiCopy copied = ('Receipt copied.', 'Makbuz kopyalandı.');
  static const UiCopy copyFailed = (
    'The receipt could not be copied. You can take a screenshot instead.',
    'Makbuz kopyalanamadı. Bunun yerine ekran görüntüsü alabilirsin.',
  );
  static const UiCopy recentTitle = (
    'Your password has not changed',
    'Şifren değişmedi',
  );
  static const UiCopy recentBody = (
    'For your safety, a password can be changed only shortly after you sign in. Sign out, then ask for a new password link on the sign-in page and open it right away. Your data stays on this phone.',
    'Güvenliğin için şifre yalnız giriş yaptıktan sonraki kısa süre içinde değiştirilebilir. Çıkış yap, giriş sayfasında yeni bir şifre bağlantısı iste ve bağlantıyı hemen aç. Verilerin bu telefonda kalır.',
  );
  static const UiCopy recentSignOut = ('Sign out', 'Çıkış yap');

  static const List<UiCopy> all = [
    askTitle,
    askHistory,
    askHistorySync,
    askKeep,
    removeData,
    keepData,
    deletedTitle,
    removedTitle,
    date,
    number,
    deletedWhat,
    deletedReturn,
    deletedSubscription,
    removedWhat,
    removedReturn,
    stays,
    numberUse,
    unfinished,
    notSaved,
    copy,
    copied,
    copyFailed,
    recentTitle,
    recentBody,
    recentSignOut,
  ];
}
