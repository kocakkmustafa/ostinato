import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../account_data_directory.dart';
import '../account_data_operations.dart';
import '../practice/loop/practice_progress_store.dart'
    show NewerSchemaFile, isNewerSchema, loadOrQuarantine;
import 'ear_review_schedule.dart';
import 'ear_weak_points.dart';

/// OST-080 — kulak zayıf nokta kaydı: YALNIZ cihazda, hesap klasöründe
/// (`accounts/<uuid>/`; misafir kökünde `accountUserId == null`). Dosya:
/// `{schemaVersion: 1, records: [{lessonId, results: [{at, firstTries,
/// matched, passed}]}]}` — ders kimliği, sayılar, zaman, geçti bilgisi; soru,
/// cevap, ses, ad ya da cihaz kimliği YOKTUR. Ağa, Motion Core'a ve sunucuya
/// çıkmaz. Aynı klasördeki ilerleme dosyalarıyla aynı yedekleme kuralına tabidir
/// (ayrı bir kural yoktur). "İlerlemeyi sıfırla" ve hesap silme dosyayı siler.
///
/// Bozuk, okunamayan ya da bilinmeyen şemalı dosya uygulamayı ÇÖKERTMEZ: boş
/// sayılır. O2-087: sonraki kayıt bozuk dosyayı `.corrupt-<tarih>` adıyla
/// kenara koyup yeniden yazar; DAHA YENİ sürümün dosyasına hiç yazmaz.
final class EarWeakPointsStore {
  EarWeakPointsStore({this.directoryProvider, this.accountUserId, this.now})
    : _operations = AccountDataOperations(() async {
        final root =
            await (directoryProvider ?? getApplicationSupportDirectory)();
        return accountDataDirectory(root, accountUserId);
      });

  static const String fileName = 'v1_ear_weak_points.v1.json';

  /// Testler gerçek `getApplicationSupportDirectory()` yerine geçici dizin verir.
  final Future<Directory> Function()? directoryProvider;

  /// Null = bu cihazın hesapsız yerel kökü.
  final String? accountUserId;

  /// Testler için saat; null = `DateTime.now()`.
  final DateTime Function()? now;
  final AccountDataOperations _operations;

  DateTime _now() => (now ?? DateTime.now)().toUtc();

  Future<T> _run<T>(
    Future<T> Function(File file) operation, {
    bool writing = false,
  }) => _operations.run(
    (directory) => operation(File('${directory.path}/$fileName')),
    writing: writing,
  );

  /// Cihaz sıfırlama / hesap silme yolu: dosyayı ve yarım `.tmp` dosyasını siler.
  Future<void> reset() => _run((file) async {
    for (final f in [file, File('${file.path}.tmp')]) {
      if (await f.exists()) await f.delete();
    }
  }, writing: true);

  /// Ders kimliği → son sonuçlar. Bozuk/okunamayan dosya → boş (fırlatmaz).
  Future<Map<String, List<EarDrillResult>>> load() => _run(
    _loadQuietly,
  ).catchError((Object _) => <String, List<EarDrillResult>>{});

  Future<Map<String, List<EarDrillResult>>> _loadQuietly(File file) async {
    try {
      if (!await file.exists()) return {};
      return _parse(await file.readAsString(), _now());
    } on Object {
      return {};
    }
  }

  static Map<String, List<EarDrillResult>> _parse(String text, DateTime now) {
    final latest = now.add(earClockSkewTolerance);
    final decoded = jsonDecode(text) as Map<String, Object?>;
    if (isNewerSchema(decoded['schemaVersion'], 1))
      throw const NewerSchemaFile();
    if (decoded['schemaVersion'] != 1) {
      throw const FormatException('Unsupported ear weak points schema');
    }
    final result = <String, List<EarDrillResult>>{};
    for (final item in decoded['records']! as List<Object?>) {
      final record = item! as Map<String, Object?>;
      final lessonId = record['lessonId']! as String;
      if (!isValidEarLessonId(lessonId) || result.containsKey(lessonId)) {
        throw const FormatException('Invalid ear weak points record');
      }
      result[lessonId] = [
        for (final r in record['results']! as List<Object?>)
          EarDrillResult.fromJson(r! as Map<String, Object?>),
      ];
      // Gelecek tarihli kayıt pencereyi kilitlerdi: dosya bozuk sayılır.
      if (result[lessonId]!.any((r) => r.at.isAfter(latest))) {
        throw const FormatException('Ear result dated in the future');
      }
    }
    return result;
  }

  /// Biten bir kulak alıştırmasını katar. Kulak dışı kurs, geçersiz girdi,
  /// emekli (silinmiş) hesap ya da yazma hatasında `false` döner; fırlatmaz.
  Future<bool> record({
    required String course,
    required String lessonId,
    required int firstTries,
    required int matched,
    required bool passed,
    DateTime? at,
  }) async {
    if (course != earCourseId) return false;
    if (!isValidEarLessonId(lessonId)) return false;
    if (firstTries <= 0 || matched < 0 || matched > firstTries) return false;
    try {
      return await _run((file) async {
        final loaded = await loadOrQuarantine(
          file,
          now,
          (text) => _parse(text, _now()),
          notify: false,
        );
        if (loaded.newerSchema) return false;
        final all = loaded.records;
        // Gelecek tarihli "at" şimdiye kırpılır (saat ileri alınmışsa pencere
        // kilitlenmesin).
        final nowUtc = _now();
        final stamp = (at ?? nowUtc).toUtc();
        all[lessonId] = foldEarResult(
          all[lessonId] ?? const <EarDrillResult>[],
          EarDrillResult(
            at: stamp.isAfter(nowUtc) ? nowUtc : stamp,
            firstTries: firstTries,
            matched: matched,
            passed: passed,
          ),
        );
        await file.parent.create(recursive: true);
        final body = jsonEncode(<String, Object?>{
          'schemaVersion': 1,
          'records': [
            for (final e in all.entries)
              <String, Object?>{
                'lessonId': e.key,
                'results': [for (final r in e.value) r.toJson()],
              },
          ],
        });
        final temp = File('${file.path}.tmp');
        await temp.writeAsString('$body\n', flush: true);
        await temp.rename(file.path);
        return true;
      }, writing: true);
    } on Object {
      return false;
    }
  }

  /// Zayıf noktalar ([earWeakPoints]); [knownLessonIds] kataloğunda olmayan
  /// dersleri süzer. [scheduler] verilirse aynı satırlar en düşük hatırlama
  /// olasılığı önce yeniden dizilir ([rankByRecall]); zamanlayıcı yanıt
  /// vermezse bugünkü sıralama kalır.
  Future<List<EarWeakPoint>> weakPoints({
    Set<String>? knownLessonIds,
    EarReviewScheduler? scheduler,
  }) async {
    final byLesson = await load();
    final points = earWeakPoints(byLesson, knownLessonIds: knownLessonIds);
    if (scheduler == null) return points;
    return rankByRecall(points, byLesson, scheduler, _now());
  }
}
