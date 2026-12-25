import '../ui_copy.dart';

/// OST-007 copy. Mirrored in `content/ui/crash-report.json`; the body lists
/// exactly the payload of `CrashReporter.report` and nothing more. Who may say
/// yes, how long it lasts and who else gets the report is in [settingWho].
abstract final class CrashReportCopy {
  static const UiCopy settingTitle = (
    'Send crash reports to Yula Lab',
    'Çökme raporlarını Yula Lab\'a gönder',
  );
  static const UiCopy settingBody = (
    'Off by default. When on and the app crashes or runs into an unexpected error, it can send Yula Lab one short report: the app name and version, iOS or Android, the error type name, and where in the app\'s own code it happened (file, line and function names). It also carries a random code that is made new every time the app starts and is never saved, so it cannot be tied to your device across starts. No error message, account detail, recording or file path is sent. Nothing is sent from a device with an age limit or a waiting parental consent.',
    'Varsayılan olarak kapalı. Açıkken uygulama çökerse ya da beklenmedik bir hatayla karşılaşırsa Yula Lab\'a kısa bir rapor gönderebilir: uygulamanın adı ve sürümü, iOS ya da Android, hata türünün adı ve hatanın uygulamanın kendi kodunda nerede olduğu (dosya, satır ve işlev adları). Raporda ayrıca uygulama her açıldığında yeniden üretilen ve hiç kaydedilmeyen rastgele bir kod bulunur; bu yüzden açılışlar arasında cihazına bağlanamaz. Hata iletisi, hesap bilgisi, kayıt ya da dosya yolu gönderilmez. Yaş sınırı olan ya da veli onayı beklenen bir cihazdan hiçbir şey gönderilmez.',
  );

  static const UiCopy settingWho = (
    'Only for signed-in people who are 18 or older. Signing out or changing the account switches it off. Yula Lab may pass the report on to an error reporting service, without the random code.',
    'Yalnız giriş yapmış, 18 yaşında ya da daha büyük kişiler içindir. Çıkış yapınca ya da hesap değişince kapanır. Yula Lab raporu, rastgele kod olmadan, bir hata raporlama hizmetine iletebilir.',
  );

  static const List<UiCopy> all = [settingTitle, settingBody, settingWho];
}
