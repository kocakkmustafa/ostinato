import '../ui_copy.dart';

/// OST-007 copy. Mirrored in `content/ui/crash-report.json`; the body lists
/// exactly the payload of `CrashReporter.report` and nothing more.
abstract final class CrashReportCopy {
  static const UiCopy settingTitle = (
    'Send crash reports to Yula Lab',
    'Çökme raporlarını Yula Lab\'a gönder',
  );
  static const UiCopy settingBody = (
    'Off by default. When on and the app crashes, it sends Yula Lab one short report: the app name and version, iOS or Android, the error type name, and where in the app\'s own code it happened (file, line and function names). It also carries a random code that is made new every time the app starts and is never saved, so it cannot be tied to your device across starts. No error message, account detail, recording or file path is sent. Nothing is sent from a device with an age limit or a waiting parental consent.',
    'Varsayılan olarak kapalı. Açıkken uygulama çökerse Yula Lab\'a kısa bir rapor gönderir: uygulamanın adı ve sürümü, iOS ya da Android, hata türünün adı ve çökmenin uygulamanın kendi kodunda nerede olduğu (dosya, satır ve işlev adları). Raporda ayrıca uygulama her açıldığında yeniden üretilen ve hiç kaydedilmeyen rastgele bir kod bulunur; bu yüzden açılışlar arasında cihazına bağlanamaz. Hata iletisi, hesap bilgisi, kayıt ya da dosya yolu gönderilmez. Yaş sınırı olan ya da veli onayı beklenen bir cihazdan hiçbir şey gönderilmez.',
  );

  static const List<UiCopy> all = [settingTitle, settingBody];
}
