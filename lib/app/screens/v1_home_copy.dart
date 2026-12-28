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

  /// Shown only while `ostinatoOpenedCourses` names a course (`docs/openings/README.md`).
  static const UiCopy welcomeBodyMore = (
    'In lessons with the microphone you play along with a click and a scrolling tab; the app listens to each note and marks it correct, different note or couldn’t hear. Guitar, ear training and more are open.',
    'Mikrofonlu derslerde klik ve akan tabla çalarsın; uygulama çaldığın her notayı dinler ve doğru, farklı nota ya da duyamadım diye işaretler. Gitar, kulak eğitimi ve daha fazlası açık.',
  );
  static const UiCopy welcomeNote = (
    'To pass a measured lesson, enough of its notes or beats must be correct. Level 1 needs the smallest share, level 4 the largest. Level 1 of each course is free; later levels need an Ostinato or Motion+ subscription.',
    'Ölçülen bir dersi geçmek için notalarının ya da vuruşlarının yeterli bir kısmı doğru olmalı. En düşük oran 1. seviyede, en yüksek oran 4. seviyede istenir. Her kursun 1. seviyesi ücretsizdir; sonraki seviyeler Ostinato veya Motion+ aboneliği gerektirir.',
  );
  static const UiCopy micTitle = ('Microphone', 'Mikrofon');
  static const UiCopy micBody = (
    'In measured practice the microphone listens to the notes you play and the rhythms you clap. Audio is processed on this device and is not sent. What you play is not recorded unless you turn on listening back to your own recording; then your guitar playing and clapping is kept only in this device\'s temporary storage and deleted when you leave the lesson or the app, or the next time the app opens after an unexpected close. We ask for permission the first time something in the app needs the microphone, for example the tuner or a measured lesson. Without it you can still read the lessons and use the self-checks.',
    'Ölçülü pratikte mikrofon çaldığın notaları ve alkışladığın ritimleri dinler. Ses bu cihazda işlenir; gönderilmez. Kendi kaydını dinleme seçeneğini açmadıkça çaldığın kaydedilmez; açarsan gitar çalışın ve alkışların yalnız bu cihazın geçici alanında tutulur, dersten ya da uygulamadan çıkınca silinir, uygulama beklenmedik biçimde kapanırsa bir sonraki açılışta silinir. İzni, uygulamada bir şey mikrofona ilk kez ihtiyaç duyduğunda isteriz; örneğin akort aletinde ya da ölçülü bir derste. Vermezsen dersleri okuyup öz-kontrolle çalışabilirsin.',
  );

  /// Shown only while `ostinatoVoiceAvailable` is true (`docs/openings/README.md`).
  static const UiCopy micBodyVoice = (
    'In measured practice the microphone listens to the notes you play or sing and the rhythms you clap. Audio is processed on this device and is not sent. The singing tasks are not recorded. What you play is not recorded unless you turn on listening back to your own recording; then your guitar playing and clapping is kept only in this device\'s temporary storage and deleted when you leave the lesson or the app, or the next time the app opens after an unexpected close. We ask for permission the first time something in the app needs the microphone, for example the tuner or a measured lesson. Without it you can still read the lessons and use the self-checks.',
    'Ölçülü pratikte mikrofon çaldığın ya da söylediğin notaları ve alkışladığın ritimleri dinler. Ses bu cihazda işlenir; gönderilmez. Söyleme görevleri kaydedilmez. Kendi kaydını dinleme seçeneğini açmadıkça çaldığın da kaydedilmez; açarsan gitar çalışın ve alkışların yalnız bu cihazın geçici alanında tutulur, dersten ya da uygulamadan çıkınca silinir, uygulama beklenmedik biçimde kapanırsa bir sonraki açılışta silinir. İzni, uygulamada bir şey mikrofona ilk kez ihtiyaç duyduğunda isteriz; örneğin akort aletinde ya da ölçülü bir derste. Vermezsen dersleri okuyup öz-kontrolle çalışabilirsin.',
  );
  static const UiCopy cameraTitle = ('Camera', 'Kamera');
  static const UiCopy cameraBody = (
    'The camera is optional. In a few guitar lessons it works as a mirror for your hands; in the sitting lesson it can give a hint when you lean away from how you first sat. We ask for permission when you start it there. The image is processed on this device. Every lesson can also be done without the camera.',
    'Kamera isteğe bağlıdır. Birkaç gitar dersinde ellerin için ayna olur; oturuş dersinde, ilk oturuşuna göre eğildiğinde ipucu verebilir. İzni, kamerayı orada başlattığında isteriz. Görüntü bu cihazda işlenir. Her ders kamerasız da yapılabilir.',
  );
  static const UiCopy progressTitle = ('Your progress', 'İlerlemen');

  /// True with lesson sync off and on: also when it is on, each person turns it
  /// on for each account on each phone, and the streak and the weekly goal are
  /// not part of it (O2-091).
  static const UiCopy progressBody = (
    'Your lesson results, streak and weekly goal are saved on this device and can be in its own backup. Signing in to a Yula Lab account does not copy them to the account or to another device. LifeOS and Braavolabs accounts are separate.',
    'Ders sonuçların, serin ve haftalık hedefin bu cihazda saklanır ve cihazın kendi yedeğinde bulunabilir. Yula Lab hesabına giriş yapmak onları hesaba ya da başka bir cihaza kopyalamaz. LifeOS ve Braavolabs hesapları ayrıdır.',
  );
  static const UiCopy homeSubtitle = (
    'Guitar practice. Tuner. Weekly goal.',
    'Gitar çalışması. Akort. Haftalık hedef.',
  );
  static const UiCopy homeIntro = (
    'In lessons with the microphone we show what we heard on every note. Ear training is open too.',
    'Mikrofonlu derslerde her notada ne duyduğumuzu gösteririz. Kulak eğitimi de açık.',
  );

  /// Shown only while `ostinatoOpenedCourses` names a course (`docs/openings/README.md`).
  static const UiCopy homeIntroMore = (
    'In lessons with the microphone we show what we heard on every note. Ear training and more are open too.',
    'Mikrofonlu derslerde her notada ne duyduğumuzu gösteririz. Kulak eğitimi ve daha fazlası da açık.',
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
    'Önce ölçülü pratikle temel notaları ve ritmi oturt; yazılı derslerle okuma, akor, melodi ve parmak stilini genişlet.',
  );
  static const UiCopy noteToolBody = (
    'Check the pitch of a single note with the microphone. It doesn’t count toward a lesson.',
    'Mikrofonla tek bir notanın perdesine bak. Derse sayılmaz.',
  );

  static const List<UiCopy> all = [
    welcomeTitle,
    welcomeBody,
    welcomeBodyMore,
    welcomeNote,
    micTitle,
    micBody,
    micBodyVoice,
    cameraTitle,
    cameraBody,
    progressTitle,
    progressBody,
    homeSubtitle,
    homeIntro,
    homeIntroMore,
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
