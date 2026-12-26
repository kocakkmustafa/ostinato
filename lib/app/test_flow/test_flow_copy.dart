import '../ui_copy.dart';

/// Test-flow copy (checkpoints run part by part). Mirrored in
/// `content/ui/test-flow.json`; see `test/ui_copy_catalog_test.dart`.
abstract final class TestFlowCopy {
  static const UiCopy title = ('Test, part by part', 'Test, bölüm bölüm');
  static const UiCopy intro = (
    'Each part is checked on its own. If a part does not pass, repeat only that part; your progress is kept on this phone.',
    'Her bölüm ayrı değerlendirilir. Bir bölüm geçmezse yalnız o bölümü tekrarla; ilerlemen bu telefonda saklanır.',
  );
  static const UiCopy banner = (
    'This test runs part by part. Clapping is measured, on-screen parts are answered, singing is your own check and does not decide the result.',
    'Bu test bölüm bölüm ilerler. Alkış ölçülür, ekran bölümleri cevaplanır; söylemeyi kendin kontrol edersin ve sonucu belirlemez.',
  );

  /// The same for a test without a clapping part.
  static const UiCopy bannerAnswers = (
    'This test runs part by part. On-screen parts are answered, singing is your own check and does not decide the result.',
    'Bu test bölüm bölüm ilerler. Ekran bölümleri cevaplanır; söylemeyi kendin kontrol edersin ve sonucu belirlemez.',
  );

  /// O2-166: a test with parts at the piano.
  static const UiCopy bannerPlayed = (
    'This test runs part by part. You play or clap each part and the app judges it. The page of each part shows what the app uses for that.',
    'Bu test bölüm bölüm ilerler. Her bölümü çalar ya da alkışlarsın, uygulama değerlendirir. Bunun için neyi kullandığını her bölümün sayfası gösterir.',
  );

  /// O2-116 P3: a test whose parts the learner checks; on the lesson page and
  /// above the parts.
  static const UiCopy own = (
    'This test runs part by part. You check your playing yourself; the app does not measure it. Finished parts are kept on this phone, so later you only do the rest.',
    'Bu test bölüm bölüm ilerler. Çaldığını kendin kontrol edersin; uygulama ölçmez. Bitirdiğin bölümler bu telefonda saklanır, sonra yalnız kalanları yaparsın.',
  );
  static const UiCopy ownProgress = (
    'Parts done: {v0} of {v1}',
    'Biten bölüm: {v0} / {v1}',
  );
  static const UiCopy open = (
    'Take the test part by part',
    'Testi bölüm bölüm yap',
  );
  static const UiCopy continueWith = ('Continue: {v0}', 'Devam et: {v0}');
  static const UiCopy partPassed = ('MEASURED · PASSED', 'ÖLÇÜLDÜ · GEÇİLDİ');
  static const UiCopy partNotYet = (
    'NOT YET · REPEAT THIS PART',
    'HENÜZ DEĞİL · BU BÖLÜMÜ TEKRARLA',
  );
  static const UiCopy partToDo = ('TO DO', 'YAPILACAK');
  static const UiCopy partSelfCheck = (
    'SELF-CHECK · NOT MEASURED',
    'ÖZ-KONTROL · ÖLÇÜLMEDİ',
  );
  static const UiCopy partSelfDone = ('PRACTISED BY MYSELF', 'KENDİM ÇALIŞTIM');
  static const UiCopy selfCheckDone = (
    'Done: I checked this myself',
    'Yaptım: kendim kontrol ettim',
  );
  static const UiCopy resultPassed = (
    'Test passed: {v0} measured, {v1} answered.',
    'Test geçildi: {v0} ölçüldü, {v1} cevaplandı.',
  );

  /// [resultPassed] for a test without a measured part.
  static const UiCopy resultAnswered = (
    'You passed the test with your answers.',
    'Testi cevaplarınla geçtin.',
  );
  static const UiCopy resultProgress = (
    '{v0} of {v1} required parts passed.',
    'Gereken {v1} bölümden {v0} tanesi geçildi.',
  );
  static const UiCopy statusPassed = ('TEST PASSED', 'TEST GEÇİLDİ');
  static const UiCopy statusPassedCounts = (
    'TEST PASSED · {v0} MEASURED, {v1} ANSWERED',
    'TEST GEÇİLDİ · {v0} ÖLÇÜLDÜ, {v1} CEVAPLANDI',
  );
  static const UiCopy statusPassedAnswers = (
    'TEST PASSED · ANSWERED',
    'TEST GEÇİLDİ · CEVAPLANDI',
  );

  /// O2-087: one-time notice after a damaged test-part file was set aside.
  static const UiCopy partsQuarantined = (
    'Your saved test parts could not be read, so your tests start from the first part. The damaged file stays on this device.',
    'Kayıtlı test bölümlerin okunamadı, bu yüzden testlerin ilk bölümden başlıyor. Hasarlı dosya bu cihazda kalır.',
  );

  static const List<UiCopy> all = [
    title,
    intro,
    banner,
    bannerPlayed,
    bannerAnswers,
    own,
    ownProgress,
    open,
    continueWith,
    partPassed,
    partNotYet,
    partToDo,
    partSelfCheck,
    partSelfDone,
    selfCheckDone,
    resultPassed,
    resultAnswered,
    resultProgress,
    statusPassed,
    statusPassedCounts,
    statusPassedAnswers,
    partsQuarantined,
  ];
}
