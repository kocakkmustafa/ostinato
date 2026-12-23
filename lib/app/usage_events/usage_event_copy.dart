import '../ui_copy.dart';

/// O2-131 copy, mirrored in `content/ui/usage-events.json`. The body lists the
/// four events and exactly what `UsageEventReporter` sends and keeps.
abstract final class UsageEventCopy {
  static const UiCopy settingTitle = (
    'Share four usage events with Yula Lab',
    'Dört kullanım olayını Yula Lab\'la paylaş',
  );
  static const UiCopy settingBody = (
    'Off by default. When on, the app tells Yula Lab that one of four things happened: you finished your first lesson, you opened the app on the seventh day after it, a subscription you chose has started, or “Restore purchases” brought a membership back. Each message holds the name of the event, the app name and version, iOS or Android, and a random code that is made new every time the app starts and is never saved. No account detail, lesson, result or recording is sent. On this device the app keeps the day of your first lesson, until you next open the app on or after that seventh day, and a note not to count a first lesson again. Switching this off removes both. What cannot be sent at that moment is not sent later. This choice is separate from crash reports.',
    'Varsayılan olarak kapalı. Açıkken uygulama, şu dört şeyden biri olduğunda bunu Yula Lab\'a bildirir: ilk dersini bitirdin, bundan sonraki yedinci günde uygulamayı açtın, seçtiğin abonelik başladı ya da “Satın almaları geri yükle” bir üyeliği geri getirdi. Her iletide olayın adı, uygulamanın adı ve sürümü, iOS ya da Android ve uygulama her baştan başlatıldığında yeniden üretilen, hiç kaydedilmeyen rastgele bir kod bulunur. Hesap bilgisi, ders, sonuç ya da kayıt gönderilmez. Uygulama bu cihazda ilk dersinin gününü, o yedinci günde ya da daha sonra uygulamayı ilk açışına kadar tutar; bir de ilk dersin yeniden sayılmaması için bir not tutar. Bunu kapatınca ikisi de silinir. O anda gönderilemeyen, sonra gönderilmez. Bu seçim çökme raporlarından ayrıdır.',
  );
  static const UiCopy settingWho = (
    'Only for signed-in people who are 18 or older. Signing out or changing the account switches it off.',
    'Yalnız giriş yapmış, 18 yaşında ya da daha büyük kişiler içindir. Çıkış yapınca ya da hesap değişince kapanır.',
  );

  static const List<UiCopy> all = [settingTitle, settingBody, settingWho];
}
