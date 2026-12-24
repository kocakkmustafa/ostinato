import '../ui_copy.dart';

/// v1 copy of the onboarding, home and guitar pages (approved by the founder
/// on 2026-11-01). Mirrored in `content/ui/v1-home.json`; see
/// `test/ui_copy_catalog_test.dart`.
abstract final class V1HomeCopy {
  static const UiCopy welcomeTitle = (
    'Learn guitar by playing.',
    'Gitarı çalarak öğren.',
  );
  static const UiCopy welcomeBody = (
    'In lessons with the microphone you play along with a click and a scrolling tab; the app listens to each note and marks it correct, different note or couldn’t hear. Guitar and ear training are open.',
    'Mikrofonlu derslerde klik ve akan tabla çalarsın; uygulama çaldığın her notayı dinler ve doğru, farklı nota ya da duyamadım diye işaretler. Gitar ve kulak eğitimi açık.',
  );
  static const UiCopy welcomeNote = (
    'To pass a measured lesson, enough of its notes or beats must be correct. Level 1 needs the smallest share, level 4 the largest. Level 1 of each course is free; later levels need an Ostinato or Motion+ subscription.',
    'Ölçülen bir dersi geçmek için notalarının ya da vuruşlarının yeterli bir kısmı doğru olmalı. En düşük oran 1. seviyede, en yüksek oran 4. seviyede istenir. Her kursun 1. seviyesi ücretsizdir; sonraki seviyeler Ostinato veya Motion+ aboneliği gerektirir.',
  );
  static const UiCopy micTitle = ('Microphone', 'Mikrofon');
  static const UiCopy micBody = (
    'In measured practice the microphone listens to the notes you play and the rhythms you clap. Audio is processed on this device and is not sent. What you play is not recorded unless you turn on listening back to your own recording; then it is kept only in this device\'s temporary storage and deleted when you leave the lesson or the app, or the next time the app opens after an unexpected close. We ask for permission the first time something in the app needs the microphone, for example the tuner or a measured lesson. Without it you can still read the lessons and use the self-checks.',
    'Ölçülü pratikte mikrofon çaldığın notaları ve alkışladığın ritimleri dinler. Ses bu cihazda işlenir; gönderilmez. Kendi kaydını dinleme seçeneğini açmadıkça çaldığın kaydedilmez; açarsan kayıt yalnız bu cihazın geçici alanında tutulur, dersten ya da uygulamadan çıkınca silinir, uygulama beklenmedik biçimde kapanırsa bir sonraki açılışta silinir. İzni, uygulamada bir şey mikrofona ilk kez ihtiyaç duyduğunda isteriz; örneğin akort aletinde ya da ölçülü bir derste. Vermezsen dersleri okuyup öz-kontrolle çalışabilirsin.',
  );
  static const UiCopy cameraTitle = ('Camera', 'Kamera');
  static const UiCopy cameraBody = (
    'The camera is used only in a few setup lessons: as a mirror for your hands and, in the sitting lesson, for a hint about how far you lean. We ask for permission in that lesson. Video is processed on this device. All other lessons work without the camera.',
    'Kamera yalnız birkaç kurulum dersinde kullanılır: ellerin için ayna olarak, oturuş dersinde de ne kadar eğildiğine dair ipucu için. İzni o derste isteriz. Görüntü cihazda işlenir. Diğer dersler kamerasız çalışır.',
  );

  /// [cameraBody] while every camera switch of this build is off.
  static const UiCopy cameraBodyOff = (
    'This version does not use the camera.',
    'Bu sürüm kamerayı kullanmaz.',
  );
  static const UiCopy progressTitle = ('Your progress', 'İlerlemen');
  static const UiCopy progressBody = (
    'Your lesson results, streak and weekly goal are kept on this device. If you sign in to a Yula Lab account and agree, they sync to your account so you can continue on another device. LifeOS and Braavolabs accounts are separate.',
    'Ders sonuçların, serin ve haftalık hedefin bu cihazda tutulur. Yula Lab hesabına giriş yapıp onay verirsen hesabına eşitlenir ve başka cihazda devam edebilirsin. LifeOS ve Braavolabs hesapları ayrıdır.',
  );

  /// [progressBody] while `ostinatoProgressSyncAvailable` is false: this
  /// release keeps progress on the device (store review 2026-11-02).
  static const UiCopy progressBodyLocal = (
    'Your lesson results, streak and weekly goal stay on this device; this release does not sync them to an account. Your Yula Lab account is used for your membership. LifeOS and Braavolabs accounts are separate.',
    'Ders sonuçların, serin ve haftalık hedefin bu cihazda kalır; bu sürüm bunları hesaba eşitlemez. Yula Lab hesabın üyeliğin için kullanılır. LifeOS ve Braavolabs hesapları ayrıdır.',
  );
  static const UiCopy homeSubtitle = (
    'Guitar practice. Tuner. Weekly goal.',
    'Gitar çalışması. Akort. Haftalık hedef.',
  );
  static const UiCopy homeIntro = (
    'In lessons with the microphone we show what we heard on every note. Ear training is open too.',
    'Mikrofonlu derslerde her notada ne duyduğumuzu gösteririz. Kulak eğitimi de açık.',
  );
  static const UiCopy guitarCardOpen = (
    'Guitar course open',
    'Gitar kursu açık',
  );
  static const UiCopy guitarCardNext = (
    'Next lesson: {v0}',
    'Sıradaki ders: {v0}',
  );
  static const UiCopy earCardTitle = ('Ear training', 'Kulak eğitimi');
  static const UiCopy earCardOpen = (
    'Drills, clapping and tests open',
    'Alıştırmalar, alkış ve testler açık',
  );
  static const UiCopy earCardNext = (
    'Ear training open · next lesson: {v0}',
    'Kulak eğitimi açık · sıradaki ders: {v0}',
  );
  static const UiCopy measuredTitle = ('Guitar practice', 'Gitar çalışması');
  static const UiCopy measuredBody = (
    'In lessons with the microphone every note is marked correct, different note or couldn’t hear. To pass a measured lesson, enough of its notes or beats must be correct. Level 1 needs the smallest share, level 4 the largest.',
    'Mikrofonlu derslerde her nota doğru, farklı nota ya da duyamadım diye işaretlenir. Ölçülen bir dersi geçmek için notalarının ya da vuruşlarının yeterli bir kısmı doğru olmalı. En düşük oran 1. seviyede, en yüksek oran 4. seviyede istenir.',
  );
  static const UiCopy startNext = ('Start next lesson', 'Sıradaki derse başla');
  static const UiCopy heroBody = (
    'Settle the basic notes and rhythm with measured practice first; widen reading, chords, melody and fingerstyle with the written lessons.',
    'Önce ölçülü pratikle temel notaları ve ritmi otur; yazılı derslerle okuma, akor, melodi ve parmak stilini genişlet.',
  );
  static const UiCopy noteToolBody = (
    'Check the pitch of a single note with the microphone. It doesn’t count toward a lesson.',
    'Mikrofonla tek bir notanın perdesine bak. Derse sayılmaz.',
  );

  static const List<UiCopy> all = [
    welcomeTitle,
    welcomeBody,
    welcomeNote,
    micTitle,
    micBody,
    cameraTitle,
    cameraBody,
    cameraBodyOff,
    progressTitle,
    progressBody,
    progressBodyLocal,
    homeSubtitle,
    homeIntro,
    guitarCardOpen,
    guitarCardNext,
    earCardTitle,
    earCardOpen,
    earCardNext,
    measuredTitle,
    measuredBody,
    startNext,
    heroBody,
    noteToolBody,
  ];
}
