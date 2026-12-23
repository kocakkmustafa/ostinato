import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// "İlk açılışı gördü mü" — TEK bit, kendi seam'i.
///
/// **Neden yeni bir paket değil:** `shared_preferences` bu iş için bir
/// bağımlılık daha getirirdi; `path_provider` zaten burada (poz modelini
/// yazan yol onu kullanıyor, `pose_model.dart`). Bu depo bir BİÇİM değil bir
/// İŞARET tutar — dosyanın VARLIĞI cevaptır, içeriği değil. İçerik taşımayan
/// bir işaretin şeması da olamaz, dolayısıyla bayatlayamaz.
///
/// **Neden arayüz:** widget testinde `path_provider` platform kanalı yok. Bir
/// singleton okusaydık onboarding testi ya gerçek dosya sistemine yazardı ya
/// da hiç koşamazdı. [InMemoryOnboardingStore] testin bu biti İSTEDİĞİ gibi
/// kurmasını sağlar — "ilk açılış" ve "ikinci açılış" iki AYRI ölçülebilir
/// durum olur.
abstract interface class OnboardingStore {
  Future<bool> isComplete();
  Future<void> markComplete();

  /// O2-072: whether the one-time "Home has changed" page is behind this
  /// learner. Someone who finished the 2.0 welcome never needs it.
  Future<bool> stageIntroSeen();
  Future<void> markStageIntroSeen();
}

final class FileOnboardingStore implements OnboardingStore {
  const FileOnboardingStore();

  static const String _fileName = 'onboarding-v1.done';
  static const String _welcomeLine = 'Ostinato onboarding v1 seen.\n';

  /// O2-072: a second line in the same marker (no new stored file). A marker
  /// written by 1.0.x holds only the first line.
  static const String _stageIntroLine = 'Ostinato stage intro seen.\n';

  Future<File> _marker() async {
    final Directory dir = await getApplicationSupportDirectory();
    return File('${dir.path}/$_fileName');
  }

  /// Okuma HATASI "görülmedi" sayılır — açılamayan bir işaret, olmayan bir
  /// işaretle aynı bilgiyi taşır. Yanlış tarafa düşerse maliyeti karşılamayı
  /// bir kez daha görmektir; diğer taraf (hata → "görüldü" say) kullanıcıyı
  /// izin gerekçesini hiç görmeden kameranın önüne çıkarırdı.
  @override
  Future<bool> isComplete() async {
    try {
      return await (await _marker()).exists();
    } on Object {
      return false;
    }
  }

  @override
  Future<void> markComplete() => _write();

  /// A read error counts as SEEN (the other way round than [isComplete]): the
  /// page only explains, so showing it at every start would cost more than
  /// missing it once.
  @override
  Future<bool> stageIntroSeen() async {
    try {
      final file = await _marker();
      if (!await file.exists()) return false;
      return (await file.readAsString()).contains(_stageIntroLine);
    } on Object {
      return true;
    }
  }

  @override
  Future<void> markStageIntroSeen() => _write();

  /// Both lines are always written together: the 2.0 welcome already ends on
  /// the stage, and the intro only follows a finished welcome.
  Future<void> _write() async {
    try {
      await (await _marker()).writeAsString(
        '$_welcomeLine$_stageIntroLine',
        flush: true,
      );
    } on Object {
      // Yazamamak akışı DURDURMAZ: kullanıcı karşılamayı gördü, uygulamayı
      // ona kilitlemenin bir gerekçesi yok. Bedeli bir sonraki açılışta onu
      // tekrar görmek — sessiz bir çıkmaz sokaktan iyidir.
    }
  }
}

/// Yalnız test için — üretimde kullanılmaz.
final class InMemoryOnboardingStore implements OnboardingStore {
  InMemoryOnboardingStore({bool complete = false, bool? introSeen})
    : _complete = complete,
      _introSeen = introSeen ?? complete;

  bool _complete;
  bool _introSeen;
  int markCalls = 0;

  @override
  Future<bool> isComplete() async => _complete;

  @override
  Future<void> markComplete() async {
    markCalls++;
    _complete = true;
    _introSeen = true;
  }

  @override
  Future<bool> stageIntroSeen() async => _introSeen;

  @override
  Future<void> markStageIntroSeen() async => _introSeen = true;
}
