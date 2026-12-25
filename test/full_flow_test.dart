import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/design/app_scope.dart';
import 'package:ostinato/app/onboarding_store.dart';
import 'package:ostinato/app/practice/camera/camera_lesson.dart';
import 'package:ostinato/app/practice/loop/v1_lesson_reader_screen.dart';
import 'package:ostinato/main.dart';

import 'support/stage_root.dart';

/// **A1 — TAM AKIŞ: ilk açılış → seçim → oturum → sonuç.** (O-122)
///
/// Ölçüt (`YAYIN-HAZIRLIK-OLCUTU.md` A1): *"En az bir TAM AKIŞ baştan sona
/// çalışıyor"*, kanıt: *"yürüyüş testi, **taze kurulumdan**,
/// `NavigatorObserver` tanığıyla"*.
///
/// ─────────────────────────────────────────────────────────────────────
/// O2-078: canlı puanlama yolu (kurulum kontrolü → canlı oturum) kaldırıldı.
/// Akış artık taze kurulum → karşılama → kütüphane → Gitar → kurs → duruş
/// notları → **kursun gerçek oturuş dersi**; her bacak GERÇEK DOKUNUŞ.
/// Kameranın kendisi burada açılmaz: ipucu ve özet `k8_camera_lesson_test`,
/// gerçek kare ise cihaz koşusunun (A12) işidir.
class _FlowWitness extends NavigatorObserver {
  final List<String> events = <String>[];
  @override
  void didPush(Route<dynamic> r, Route<dynamic>? p) {
    if (r is PageRoute) events.add('push');
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (newRoute is PageRoute) events.add('replace');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ContentRepository repo;
  late CueTextResolver cueText;
  late Discipline guitar;
  setUpAll(() async {
    repo = await ContentRepository.load();
    cueText = await CueTextResolver.load();
    guitar = repo.disciplines.firstWhere((Discipline d) => d.id == 'guitar');
  });

  setUp(() {
    final TestWidgetsFlutterBinding b =
        TestWidgetsFlutterBinding.ensureInitialized();
    final Directory dir = Directory.systemTemp.createTempSync('full_flow_');
    const MethodChannel paths = MethodChannel(
      'plugins.flutter.io/path_provider',
    );
    b.defaultBinaryMessenger.setMockMethodCallHandler(
      paths,
      (MethodCall call) async => dir.path,
    );
    addTearDown(() {
      b.defaultBinaryMessenger.setMockMethodCallHandler(paths, null);
      dir.deleteSync(recursive: true);
    });
    b.platformDispatcher.views.first.physicalSize = const Size(375, 812);
    b.platformDispatcher.views.first.devicePixelRatio = 1.0;
    addTearDown(b.platformDispatcher.views.first.resetPhysicalSize);
    addTearDown(b.platformDispatcher.views.first.resetDevicePixelRatio);
  });

  testWidgets('A1 — taze kurulumdan gerçek oturuş dersine tek TAM AKIŞ', (
    WidgetTester t,
  ) async {
    final _FlowWitness w = _FlowWitness();
    final List<String> leg = <String>[];

    Future<void> tap(Finder f, String what) async {
      expect(f.evaluate(), isNotEmpty, reason: '"$what" ekranda YOK');
      try {
        await t.ensureVisible(f.first);
        await t.pump();
      } on Object {
        /* kaydırılabilir ata yok — zaten görünür olabilir */
      }
      await t.tap(f.first, warnIfMissed: true);
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      leg.add('👆 $what');
    }

    /// Ekranın KENDİ ÖZÜNDEN bir cümle — *ulaşmak ≠ çalışmak.*
    void substance(String where, Pattern must) {
      final Iterable<String> texts = t
          .widgetList<Text>(find.byType(Text))
          .map((Text x) => x.data ?? '');
      expect(
        texts.any((String x) => x.contains(must)),
        isTrue,
        reason:
            '$where yüzeyine varıldı ama ÖZÜ yok — kabuk çizilmiş, '
            'içerik boş',
      );
      leg.add('   ✓ $where: özü var');
    }

    // ── ① TAZE KURULUM ────────────────────────────────────────────────
    // `alreadyOnboarded: false` + boş depo = ilk açılış. Onboarding
    // BAYRAK SET EDİLEREK değil, DÜĞMEYE BASILARAK geçilecek (A2).
    await t.pumpWidget(
      ContentRepositoryScope(
        repo: repo,
        cueText: cueText,
        child: MaterialApp(
          navigatorObservers: <NavigatorObserver>[w],
          home: OstinatoHome(
            repo: repo,
            cueText: cueText,
            store: InMemoryOnboardingStore(),
            alreadyOnboarded: false,
          ),
        ),
      ),
    );
    await t.pump();
    expect(
      find.byKey(const Key('onboarding-primary')),
      findsOneWidget,
      reason: 'taze kurulumda onboarding AÇILMADI — akışın başı yok',
    );
    leg.add('① taze kurulum → Onboarding');

    // YENİ-20: karşılama tek perde.
    await tap(
      find.byKey(const Key('onboarding-primary')),
      'onboarding perde 1',
    );
    await skipFirstMinutes(t);
    leg.add('👆 İlk üç dakika: Atla');
    // O2-072: kök sahnedir; eski duruş dersine kütüphaneden gidilir.
    await settleStageRoot(t);
    await openLibraryFromStage(t);
    leg.add('👆 Başka çalış → Kütüphaneyi aç');
    substance('Kütüphane', 'Guitar practice. Tuner. Weekly goal.');

    // ── ② SEÇİM ──────────────────────────────────────────────────────
    await tap(find.text('Guitar'), 'Gitar');
    // Store build (2026-11-02): the page's own short line.
    substance('Çalgı', 'Guitar practice. Tuner. Weekly goal.');

    final Course course = guitar.courses.first;
    await tap(find.text(course.displayName), 'kurs: ${course.displayName}');

    final Lesson lesson = course.lessons.firstWhere(
      (Lesson l) => l.kind == LessonKind.scored,
    );
    await tap(find.text(lesson.displayName), 'ders: ${lesson.displayName}');
    substance('Ders', lesson.displayName);

    // ── ③ GERÇEK DERS (O2-078): eski duruş sayfası okunacak nottur; tek
    // düğmesi kursun oturuş dersine götürür, çıkmaz sokak yoktur.
    substance('Ders', 'nothing is measured here');
    await tap(find.byKey(const Key('open-sitting-lesson')), 'oturuş dersi');
    for (
      int i = 0;
      i < 60 && find.byType(V1LessonReaderScreen).evaluate().isEmpty;
      i++
    ) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await t.pump(const Duration(milliseconds: 50));
    }
    await t.pump(const Duration(milliseconds: 500));
    expect(
      t
          .widget<V1LessonReaderScreen>(find.byType(V1LessonReaderScreen))
          .lesson
          .id,
      kSittingLessonId,
    );
    await t.scrollUntilVisible(
      find.byKey(const Key('v1-reader-camera')),
      200,
      scrollable: find
          .descendant(
            of: find.byType(V1LessonReaderScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.byKey(const Key('v1-reader-camera')), findsOneWidget);

    // ── ⑦ TANIK ──────────────────────────────────────────────────────
    // ignore: avoid_print
    print('\n═══ A1 — TAM AKIŞ ═══');
    for (final String l in leg) {
      // ignore: avoid_print
      print('   $l');
    }
    // ignore: avoid_print
    print('   tanık: ${w.events.length} rota olayı ${w.events}\n');
  });
}
