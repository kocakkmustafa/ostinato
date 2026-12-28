import '../ui_copy.dart';

/// O2-162: the music keyboard page. EN/TR source pairs, also in
/// `content/ui/midi-keyboard.json`; the 14 catalogs hold the translations.
abstract final class MidiKeyboardCopy {
  static const UiCopy title = ('Music keyboard', 'Müzik klavyesi');
  static const UiCopy intro = (
    'Connect a piano or a keyboard with a MIDI output, so the app gets its notes without the microphone.',
    'MIDI çıkışı olan bir piyano ya da klavye bağla; uygulama notaları mikrofon olmadan alsın.',
  );
  static const UiCopy noneConnected = (
    'No keyboard is connected.',
    'Bağlı klavye yok.',
  );
  static const UiCopy byCable = ('Connected by cable', 'Kabloyla bağlı');
  static const UiCopy byBluetooth = (
    'Connected over Bluetooth',
    'Bluetooth ile bağlı',
  );
  static const UiCopy connect = (
    'Connect a keyboard over Bluetooth',
    'Bluetooth ile klavye bağla',
  );
  static const UiCopy reason = (
    'Your phone may ask for Bluetooth access. Ostinato uses it only to find and connect your keyboard.',
    'Telefonun Bluetooth izni isteyebilir. Ostinato bunu yalnız klavyeni bulup bağlamak için kullanır.',
  );
  static const UiCopy choosing = (
    'Choose your keyboard in the phone\'s list.',
    'Telefonun listesinden klavyeni seç.',
  );
  static const UiCopy connecting = (
    'Connecting the keyboard…',
    'Klavye bağlanıyor…',
  );
  static const UiCopy denied = (
    'Without Bluetooth access the app can\'t find your keyboard. You can try again and allow it.',
    'Bluetooth izni olmadan uygulama klavyeni bulamaz. Tekrar deneyip izin verebilirsin.',
  );
  static const UiCopy blocked = (
    'Bluetooth access is off for Ostinato. You can allow it in the phone\'s settings.',
    'Ostinato için Bluetooth izni kapalı. Telefonun ayarlarından izin verebilirsin.',
  );
  static const UiCopy off = (
    'Bluetooth is off on this phone. Turn it on, then try again.',
    'Bu telefonda Bluetooth kapalı. Aç, sonra tekrar dene.',
  );
  static const UiCopy unsupported = (
    'This phone can\'t connect a keyboard over Bluetooth.',
    'Bu telefon Bluetooth ile klavye bağlayamıyor.',
  );
  static const UiCopy notConnected = (
    'No keyboard was connected. Switch the keyboard and its Bluetooth on and keep it close to the phone.',
    'Klavye bağlanmadı. Klavyeyi ve Bluetooth’unu aç, telefona yakın tut.',
  );
  static const UiCopy androidLocation = (
    'If your keyboard is not in the list, switch on Location in the phone\'s settings: Android may need it for the search. Ostinato does not ask for your location.',
    'Klavyen listede yoksa telefonun ayarlarından Konum’u aç: Android arama için buna ihtiyaç duyabilir. Ostinato konumunu istemez.',
  );
  static const UiCopy otherWays = (
    'You can also use a cable. Where a lesson offers them, the on-screen keys or the microphone work too.',
    'Kablo da kullanabilirsin. Dersin sunduğu yerde ekrandaki tuşlar ya da mikrofon da olur.',
  );
  static const UiCopy forget = (
    'Forget paired keyboards',
    'Eşleşmiş klavyeleri unut',
  );
  static const UiCopy timingNotJudged = (
    'Timing not judged: the delay of this keyboard has not been measured for this sound output.',
    'Zamanlama değerlendirilmedi: bu klavyenin gecikmesi bu ses çıkışı için ölçülmedi.',
  );
  static const UiCopy timingMeasured = (
    'The delay of this keyboard has been measured for this sound output.',
    'Bu klavyenin gecikmesi bu ses çıkışı için ölçüldü.',
  );
  static const UiCopy measure = ('Measure the delay', 'Gecikmeyi ölç');
  static const UiCopy measureHow = (
    'Listen to four clicks. Then strike any key together with each of the next eight clicks.',
    'Dört klik dinle. Sonra gelen sekiz kliğin her biriyle birlikte herhangi bir tuşa bas.',
  );
  static const UiCopy measureMicrophone = (
    'The clicks run together with the microphone, so your phone may ask for microphone access. What the microphone hears then is not used or kept.',
    'Klikler mikrofonla birlikte çalışır; bu yüzden telefonun mikrofon izni isteyebilir. Bu sırada gelen ses kullanılmaz ve saklanmaz.',
  );
  static const UiCopy keysHeard = ('Keys received: {v0}', 'Gelen tuş: {v0}');
  static const UiCopy tooFewTaps = (
    'Too few keys came together with the clicks. Try again when you\'re ready.',
    'Kliklerle birlikte gelen tuş sayısı az kaldı. Hazır olunca tekrar dene.',
  );
  static const UiCopy uneven = (
    'The distances to the clicks varied too much to measure a delay. You can try again.',
    'Tuşların kliklere uzaklığı çok değişti; bu yüzden gecikme ölçülemedi. Tekrar deneyebilirsin.',
  );
  static const UiCopy measureNoMicrophone = (
    'Without microphone access the delay can\'t be measured. Your notes still arrive; only their timing is not judged.',
    'Mikrofon izni olmadan gecikme ölçülemez. Notaların yine gelir; yalnız zamanlaması değerlendirilmez.',
  );
  static const UiCopy measureFailed = (
    'The delay could not be measured this time. You can try again.',
    'Gecikme bu kez ölçülemedi. Tekrar deneyebilirsin.',
  );
  static const UiCopy androidNearby = (
    'Android calls this permission “Nearby devices”.',
    'Android bu izne “Yakındaki cihazlar” der.',
  );
  static const UiCopy unavailable = (
    'The keyboard input of this phone did not start.',
    'Bu telefonun klavye girişi başlamadı.',
  );
  static const UiCopy cannotMeasure = (
    'The delay can\'t be measured here: the keyboard gives no name, or the sound output is not known.',
    'Gecikme burada ölçülemiyor: klavye adını vermiyor ya da ses çıkışı bilinmiyor.',
  );

  static const List<UiCopy> all = [
    title,
    intro,
    noneConnected,
    byCable,
    byBluetooth,
    connect,
    reason,
    choosing,
    connecting,
    denied,
    blocked,
    off,
    unsupported,
    notConnected,
    androidLocation,
    otherWays,
    forget,
    timingNotJudged,
    timingMeasured,
    measure,
    measureHow,
    measureMicrophone,
    keysHeard,
    tooFewTaps,
    uneven,
    measureNoMicrophone,
    measureFailed,
    androidNearby,
    unavailable,
    cannotMeasure,
  ];
}
