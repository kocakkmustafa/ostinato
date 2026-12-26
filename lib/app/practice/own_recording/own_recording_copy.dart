import '../../ui_copy.dart';

/// FK2 copy ("listen to my own recording"). Mirrored in
/// `content/ui/own-recording.json`; see `test/ui_copy_catalog_test.dart`.
abstract final class OwnRecordingCopy {
  static const UiCopy settingTitle = (
    'Listen to my own recording',
    'Kendi kaydımı dinle',
  );
  static const UiCopy settingBody = (
    'Off by default. When on, what you play or clap in a measured guitar, ear training or clapping run is kept on this device only, as an unencrypted audio file in the app\'s temporary storage, so you can listen to it on the result screen. It is deleted when you start the next run, leave the lesson or move the app to the background; if the app closes unexpectedly, it is deleted the next time the app opens. It is not uploaded and not used for analysis or training. Other lessons keep no recording.',
    'Varsayılan olarak kapalı. Açıkken ölçülü bir gitar, kulak eğitimi ya da alkış turunda çaldığın ya da alkışladığın, sonuç ekranında dinleyebilmen için yalnız bu cihazda, uygulamanın geçici alanında şifresiz bir ses dosyası olarak tutulur. Sonraki tura başlayınca, dersten çıkınca ya da uygulama arka plana geçince silinir; uygulama beklenmedik biçimde kapanırsa bir sonraki açılışta silinir. Yüklenmez; analiz ya da eğitim için kullanılmaz. Diğer derslerde kayıt tutulmaz.',
  );
  static const UiCopy settingSaveFailed = (
    'The setting could not be saved. Try again.',
    'Ayar kaydedilemedi. Tekrar dene.',
  );
  static const UiCopy takeTitle = ('Your recording', 'Kendi kaydın');
  static const UiCopy takeNote = (
    'Only on this device · deleted when the next run starts, or when you leave the lesson or the app',
    'Yalnız bu cihazda · sonraki tur başlayınca, dersten ya da uygulamadan çıkınca silinir',
  );
  static const UiCopy listen = ('Listen', 'Dinle');
  static const UiCopy pause = ('Pause', 'Duraklat');
  static const UiCopy playFailed = (
    'The recording could not be played. Tap “Listen” to try again.',
    'Kayıt çalınamadı. Tekrar denemek için “Dinle”ye dokun.',
  );

  /// Shown once a take longer than one clip of the output plays (O2-096).
  static const UiCopy inParts = (
    'A long recording plays in parts, with a short break between them.',
    'Uzun kayıt parça parça çalar; aralarda kısa bir boşluk olur.',
  );

  /// A run longer than [OwnRecorder.maxSeconds]. Not "the first 3 minutes":
  /// after a pause and "Continue" the take begins where the run went on.
  static const UiCopy cut = (
    'Only 3 minutes of this run were kept.',
    'Bu turun yalnız 3 dakikası tutuldu.',
  );

  /// The practice screen's footer while the setting is on; off, the footer
  /// says nothing is recorded (practice_loop_screen.dart).
  static const UiCopy practiceFooterOn = (
    'Stop for pain, numbness or tingling. Audio is processed on this device and not sent. "Listen to my own recording" is on: this run is kept on this device as a temporary audio file until the next run starts, until you leave the lesson or move the app to the background, or, after an unexpected close, until the app next opens.',
    'Ağrı, uyuşma ya da karıncalanmada dur. Ses bu cihazda işlenir, gönderilmez. "Kendi kaydımı dinle" açık: bu tur, geçici bir ses dosyası olarak bu cihazda tutulur; sonraki tur başlayana, dersten çıkana ya da uygulama arka plana geçene kadar, beklenmedik bir kapanıştan sonra ise uygulama bir sonraki açılana kadar kalır.',
  );

  static const List<UiCopy> all = [
    settingTitle,
    settingBody,
    settingSaveFailed,
    takeTitle,
    takeNote,
    listen,
    pause,
    playFailed,
    inParts,
    cut,
    practiceFooterOn,
  ];
}
