/// OST-080 — kulak eğitimi "zayıf nokta" özeti: saf mantık (Flutter/IO yok).
///
/// Tanım (Yönetim kararı 2026-12-03; sabitler YALNIZ burada, testte sabitlenir):
/// ders başına son [earWeakWindow] sonuç; bir ders ancak en az
/// [earWeakMinResults] sonucu varsa, SON sonuç geçmediyse ve pencere
/// doğruluğu [earWeakAccuracyBelow]'in altındaysa "zayıf" sayılır; en çok
/// [earWeakMaxRows] satır, düşük doğruluk önce. Yalnız İLK DENEME sayılır
/// (`DrillSession` kuralı); zaman puanı yoktur. Kayıt yalnız kulak derslerinde
/// ([earCourseId]) tutulur.
///
/// Gizlilik: sonuç yalnız ders kimliği + sayılar + zaman + "geçti" bilgisidir;
/// soru, cevap, ses, ad ya da cihaz kimliği yoktur ve cihazdan çıkmaz.
library;

/// Kayıt tutulan tek kurs kimliği (ses/piyano/gitar dersleri kaydedilmez).
const String earCourseId = 'ear';

/// Ders başına tutulan son sonuç sayısı.
const int earWeakWindow = 3;

/// Bir dersin zayıf sayılması için gereken en az sonuç (tek kötü oturum
/// zayıf nokta değildir).
const int earWeakMinResults = 2;

/// Pencere doğruluğu bunun ALTINDAYSA (eşit değil) zayıf; `DrillSession`ın
/// geçme eşiği (`passShare`) ile aynı sayı.
const double earWeakAccuracyBelow = 0.8;

/// Gösterilecek en çok satır.
const int earWeakMaxRows = 3;

/// Biten bir ekran alıştırmasının özeti (ilk denemeler).
final class EarDrillResult {
  const EarDrillResult({
    required this.at,
    required this.firstTries,
    required this.matched,
    required this.passed,
  });

  final DateTime at;
  final int firstTries;
  final int matched;
  final bool passed;

  Map<String, Object?> toJson() => <String, Object?>{
    'at': at.toUtc().toIso8601String(),
    'firstTries': firstTries,
    'matched': matched,
    'passed': passed,
  };

  /// Biçim ya da tip bozuksa [FormatException] ya da [TypeError] fırlatır
  /// (depo bunları yakalayıp dosyayı boş sayar).
  factory EarDrillResult.fromJson(Map<String, Object?> json) {
    final firstTries = json['firstTries'] as int;
    final matched = json['matched'] as int;
    if (firstTries < 0 || matched < 0 || matched > firstTries) {
      throw const FormatException('Invalid ear drill result');
    }
    return EarDrillResult(
      at: DateTime.parse(json['at'] as String),
      firstTries: firstTries,
      matched: matched,
      passed: json['passed'] as bool,
    );
  }
}

/// Katalog ders kimliği biçimi: `ear-` ile başlar, küçük harf/rakam öbekleri
/// tire ile bağlanır (`ear-s1-m01-01`), en çok [earLessonIdMaxLength] karakter.
final RegExp _earLessonIdPattern = RegExp(r'^ear(-[a-z0-9]+)+$');

/// Ders kimliği için en çok karakter.
const int earLessonIdMaxLength = 64;

/// Depo kendi girişini doğrular: serbest metin ya da başka kurs kimliği
/// dosyaya giremez.
bool isValidEarLessonId(String id) =>
    id.length <= earLessonIdMaxLength && _earLessonIdPattern.hasMatch(id);

/// Saat sapması payı: bundan fazla ileri tarihli kayıt bozuk sayılır.
const Duration earClockSkewTolerance = Duration(minutes: 5);

/// Bir zayıf noktanın pencere toplamı.
final class EarWeakPoint {
  const EarWeakPoint({
    required this.lessonId,
    required this.matched,
    required this.firstTries,
    required this.lastAt,
  });

  final String lessonId;

  /// Penceredeki ilk denemede doğru sayısı.
  final int matched;

  /// Penceredeki toplam ilk deneme.
  final int firstTries;

  /// Son sonucun zamanı (eşitlikte sıralama).
  final DateTime lastAt;

  double get accuracy => firstTries == 0 ? 0 : matched / firstTries;
}

/// [next]'i pencereye katar: zamana göre sıralar, son [earWeakWindow] kalır.
List<EarDrillResult> foldEarResult(
  List<EarDrillResult> window,
  EarDrillResult next,
) {
  final all = <EarDrillResult>[...window, next]
    ..sort((a, b) => a.at.compareTo(b.at));
  return List<EarDrillResult>.unmodifiable(
    all.length <= earWeakWindow ? all : all.sublist(all.length - earWeakWindow),
  );
}

/// Zayıf noktalar: düşük doğruluk önce, eşitlikte son sonucu daha yeni önce,
/// en çok [earWeakMaxRows]. [knownLessonIds] verilirse kataloğunda olmayan
/// dersler atlanır.
List<EarWeakPoint> earWeakPoints(
  Map<String, List<EarDrillResult>> byLesson, {
  Set<String>? knownLessonIds,
}) {
  final out = <EarWeakPoint>[];
  for (final entry in byLesson.entries) {
    if (knownLessonIds != null && !knownLessonIds.contains(entry.key)) continue;
    final all = [...entry.value]..sort((a, b) => a.at.compareTo(b.at));
    final window = all.length <= earWeakWindow
        ? all
        : all.sublist(all.length - earWeakWindow);
    if (window.length < earWeakMinResults) continue;
    if (window.last.passed) continue;
    var matched = 0;
    var firstTries = 0;
    for (final r in window) {
      matched += r.matched;
      firstTries += r.firstTries;
    }
    if (firstTries == 0) continue;
    if (matched / firstTries >= earWeakAccuracyBelow) continue;
    out.add(
      EarWeakPoint(
        lessonId: entry.key,
        matched: matched,
        firstTries: firstTries,
        lastAt: window.last.at,
      ),
    );
  }
  out.sort((a, b) {
    final byAccuracy = a.accuracy.compareTo(b.accuracy);
    if (byAccuracy != 0) return byAccuracy;
    final byRecency = b.lastAt.compareTo(a.lastAt);
    return byRecency != 0 ? byRecency : a.lessonId.compareTo(b.lessonId);
  });
  return out.length <= earWeakMaxRows ? out : out.sublist(0, earWeakMaxRows);
}
