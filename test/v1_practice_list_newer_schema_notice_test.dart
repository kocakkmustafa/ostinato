// OST-270 — a progress file written by a NEWER app (an int schemaVersion above
// 1, OST-227) shows a "newer version" notice on the course list; the "damaged /
// could not be read" text is NOT shown in this mode; the file stays byte for
// byte untouched. A merely damaged file keeps the old notice. Expected texts
// are LITERAL (not derived from the catalogs).
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/design/ostinato_theme.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_practice_list_screen.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';

import 'support/localized_widget_ready.dart';

const _lessonId = 'gtr-s1-m01-08';
const _progressFile = 'v1_practice_progress.v1.json';
const _checksFile = 'v1_lesson_checks.v1.json';

const _enNewer =
    'Your saved progress was written by a newer version of the app, so this '
    'version does not show it and does not save new progress. Your saved file '
    'is left as it is.';
const _enDamaged =
    'Your saved lesson progress could not be read, so the course starts from '
    'the beginning. The damaged file stays on this device and is not sent '
    'anywhere. You can reset progress in Settings.';
const _trDamaged =
    'Kayıtlı ders ilerlemen okunamadı, bu yüzden kurs baştan başlıyor. Hasarlı '
    'dosya bu cihazda kalır ve hiçbir yere gönderilmez. İlerlemeyi '
    'Ayarlar\'dan sıfırlayabilirsin.';

/// Language tag → expected newer-version text (14 languages).
const _newerByTag = <String, String>{
  'en': _enNewer,
  'tr':
      'Kayıtlı ilerlemen uygulamanın daha yeni bir sürümü tarafından yazılmış; '
      'bu sürüm onu göstermiyor ve yeni ilerlemeni kaydetmiyor. Kayıtlı dosyan '
      'olduğu gibi duruyor.',
  'ar':
      'كُتب تقدّمك المحفوظ بواسطة إصدار أحدث من التطبيق، لذلك لا يعرضه هذا الإصدار ولا يحفظ أي تقدّم جديد. يبقى ملفك المحفوظ كما هو.',
  'de':
      'Dein gespeicherter Fortschritt wurde von einer neueren Version der App geschrieben. Diese Version zeigt ihn nicht an und speichert keinen neuen Fortschritt. Deine gespeicherte Datei bleibt unverändert.',
  'es-419':
      'Tu progreso guardado fue escrito por una versión más reciente de la app, así que esta versión no lo muestra ni guarda progreso nuevo. Tu archivo guardado se queda como está.',
  'fr':
      'Ta progression enregistrée a été écrite par une version plus récente de l\'appli : cette version ne l\'affiche pas et n\'enregistre pas de nouvelle progression. Ton fichier enregistré reste tel quel.',
  'hi':
      'आपकी सहेजी हुई प्रगति ऐप के नए संस्करण ने लिखी थी, इसलिए यह संस्करण उसे नहीं दिखाता और नई प्रगति सहेजता भी नहीं है। आपकी सहेजी हुई फ़ाइल जैसी है वैसी ही रहती है।',
  'id':
      'Kemajuan Anda yang tersimpan ditulis oleh versi aplikasi yang lebih baru, jadi versi ini tidak menampilkannya dan tidak menyimpan kemajuan baru. File tersimpan Anda dibiarkan apa adanya.',
  'it':
      'I tuoi progressi salvati sono stati scritti da una versione più recente dell\'app, quindi questa versione non li mostra e non salva nuovi progressi. Il tuo file salvato resta così com\'è.',
  'ja':
      '保存されている進捗は、より新しいバージョンのアプリによって書き込まれたため、このバージョンでは表示されず、新しい進捗も保存されません。保存済みのファイルはそのまま残ります。',
  'ko':
      '저장된 진행 상황은 더 새로운 버전의 앱이 기록한 것이라, 이 버전에서는 표시되지 않고 새 진행 상황도 저장되지 않습니다. 저장된 파일은 그대로 유지됩니다.',
  'pl':
      'Twoje postępy zostały zapisane przez nowszą wersję aplikacji, więc ta wersja ich nie pokazuje i nie zapisuje nowych postępów. Zapisany plik pozostaje bez zmian.',
  'pt-BR':
      'Seu progresso salvo foi gravado por uma versão mais nova do app, então esta versão não o mostra e não salva progresso novo. Seu arquivo salvo fica como está.',
  'zh-Hans': '你已保存的进度由较新版本的应用写入，因此此版本不会显示它，也不会保存新的进度。已保存的文件保持原样。',
};

/// Message id of the "damaged" text (SettingsCopy.progressQuarantined); its
/// value in each catalog must never be on screen in the newer-version mode.
const _damagedId = '7b36a0779d8cc724';

V1CourseCatalog _catalog() => V1CourseCatalog([
  V1Lesson.fromJson(
    jsonDecode(File('content/v1/gtr/gtr-s1-m02-02.json').readAsStringSync())
      ..['id'] = _lessonId,
  ),
]);

SetupProfileStore _visitedSetup() {
  final skip = SetupStepRecord(
    SetupStepState.skipped,
    DateTime.utc(2026, 11, 1),
  );
  return MemorySetupProfileStore(
    SetupProfile.empty.copyWith(
      placement: skip,
      roomStep: skip,
      latencyStep: skip,
      tuningStep: skip,
    ),
  );
}

Future<void> _settleRealIo(WidgetTester t, Finder until) async {
  for (var i = 0; i < 200 && until.evaluate().isEmpty; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await t.pump();
  }
}

String _damagedFor(String tag) {
  final raw =
      jsonDecode(File('assets/l10n/$tag.json').readAsStringSync())
          as Map<String, dynamic>;
  return (raw['messages'] as Map<String, dynamic>)[_damagedId] as String;
}

void main() {
  late Directory dir;
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await prepareRootTranslations();
  });
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('ost270');
    V1ProgressQuarantineNotice.resetForTest();
    V1ProgressNewerSchemaNotice.resetForTest();
  });
  tearDown(() async => dir.delete(recursive: true));

  Widget screen(String tag) => MaterialApp(
    theme: ostinatoTheme(),
    locale: localeForLanguageTag(tag),
    supportedLocales: appSupportedLocales,
    localizationsDelegates: appLocalizationsDelegates,
    home: V1PracticeListScreen(
      catalog: Future.value(_catalog()),
      progressFactory: (_) => V1PracticeProgressStore(
        directoryProvider: () async => dir,
        now: () => DateTime.utc(2026, 12, 4),
      ),
      checksFactory: (_) =>
          V1LessonCheckStore(directoryProvider: () async => dir),
      setupStore: _visitedSetup(),
      paidFeaturesAvailable: false,
    ),
  );

  String newerFile() => jsonEncode({
    'schemaVersion': 3,
    'records': [
      {'lessonId': 'a', 'runs': 1, 'evidence': 'measured_practice'},
    ],
  });

  Future<void> open(WidgetTester t, String tag) async {
    t.view.physicalSize = const Size(800, 5000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(screen(tag));
    final lesson = find.byKey(const Key('v1-practice-$_lessonId'));
    await _settleRealIo(t, lesson);
    await t.pump();
    expect(lesson, findsOneWidget, reason: '$tag: course opens');
  }

  for (final tag in _newerByTag.keys) {
    testWidgets(
      '$tag: newer-version file shows the newer-version notice, never the '
      'damaged text',
      (t) async {
        final path = '${dir.path}/$_progressFile';
        File(path).writeAsStringSync(newerFile());
        final before = File(path).readAsBytesSync();

        await open(t, tag);

        expect(find.byType(SnackBar), findsOneWidget, reason: tag);
        expect(find.text(_newerByTag[tag]!), findsOneWidget, reason: tag);
        expect(
          find.text(_damagedFor(tag)),
          findsNothing,
          reason: '$tag: "damaged" must not show for a newer-version file',
        );
        if (tag == 'en') expect(find.text(_enDamaged), findsNothing);
        if (tag == 'tr') expect(find.text(_trDamaged), findsNothing);
        expect(File(path).readAsBytesSync(), before, reason: 'bytes untouched');
        expect(
          Directory(dir.path)
              .listSync(recursive: true)
              .whereType<File>()
              .where((f) => f.path.contains('.corrupt-')),
          isEmpty,
          reason: 'not quarantined',
        );
        expect(t.takeException(), isNull, reason: tag);
      },
    );
  }

  testWidgets('only a damaged file: damaged text, no newer-version text', (
    t,
  ) async {
    File('${dir.path}/$_progressFile').writeAsStringSync('{');
    await open(t, 'en');
    expect(find.text(_enDamaged), findsOneWidget);
    expect(find.text(_enNewer), findsNothing);
    expect(find.byType(SnackBar), findsOneWidget);
  });

  testWidgets(
    'both files with a problem: two notices, each with its own text',
    (t) async {
      File('${dir.path}/$_progressFile').writeAsStringSync(newerFile());
      File('${dir.path}/$_checksFile').writeAsStringSync('{');
      await open(t, 'en');
      // ScaffoldMessenger queues: the newer-version one first, then damaged.
      expect(find.text(_enNewer), findsOneWidget);
      expect(
        find.text(_enDamaged),
        findsNothing,
        reason: 'queued, not stacked',
      );
      ScaffoldMessenger.of(
        t.element(find.byType(Scaffold).first),
      ).removeCurrentSnackBar();
      await t.pumpAndSettle();
      expect(find.text(_enDamaged), findsOneWidget);
    },
  );

  testWidgets('the notice stays visible long enough to read (10 s)', (t) async {
    File('${dir.path}/$_progressFile').writeAsStringSync(newerFile());
    await open(t, 'en');
    final bar = t.widget<SnackBar>(find.byType(SnackBar));
    expect(bar.duration, const Duration(seconds: 10));
    // O2-087: the notice also says what the learner can do.
    expect(
      find.text('Update the app to see your saved progress.'),
      findsOneWidget,
    );
  });

  testWidgets('reopening while the file stays newer shows it again', (t) async {
    File('${dir.path}/$_progressFile').writeAsStringSync(newerFile());
    await open(t, 'en');
    ScaffoldMessenger.of(
      t.element(find.byType(Scaffold).first),
    ).removeCurrentSnackBar();
    await t.pumpAndSettle();
    await t.pumpWidget(const SizedBox());
    await open(t, 'en');
    expect(find.text(_enNewer), findsOneWidget, reason: 'still not saving');
  });
}
