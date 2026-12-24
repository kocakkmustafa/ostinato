// OST-100 (DEN-AE-16): içerik tabanlı ekranlara dört erişilebilirlik kılavuzu
// (android/iOS hedef boyutu, etiketli hedef, metin kontrastı). Üretim teması
// (`OstinatoThemes`, açık ve koyu) ve gerçek `library.json` ile. Bulgu çıkarsa `_findings`
// içine literal açıklamayla yazılır ve ayrı bilete bağlanır; kılavuz gevşetilmez.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/design/app_scope.dart';
import 'package:ostinato/app/app_theme.dart';
import 'package:ostinato/app/design/ostinato_theme.dart';
import 'package:ostinato/app/onboarding_store.dart';
import 'package:ostinato/app/screens/course_screen.dart';
import 'package:ostinato/app/screens/instrument_screen.dart';
import 'package:ostinato/app/screens/lesson_demo_screen.dart';
import 'package:ostinato/app/screens/lesson_locked_screen.dart';
import 'package:ostinato/app/screens/lesson_scored_screen.dart';
import 'package:ostinato/app/practice/camera/camera_hold_screen.dart';
import 'package:ostinato/app/practice/camera/camera_lesson.dart';
import 'package:ostinato/app/screens/onboarding_screen.dart';
import 'package:ostinato/app/screens/review_screen.dart';
import 'package:ostinato/app/stage/stage_intro_screen.dart';
import 'package:ostinato/main.dart' show OstinatoHome;
import 'package:ostinato_posture/ostinato_posture.dart';

import 'support/labeled_control_guideline.dart';
import 'support/stage_root.dart';

/// Bilinen ürün bulguları: 'ekran/kılavuz' -> açıklama (skip nedeni).
const Map<String, String> _findings = <String, String>{};

final Map<String, AccessibilityGuideline Function()> _guidelines =
    <String, AccessibilityGuideline Function()>{
      'android-hedef': () => androidTapTargetGuideline,
      'ios-hedef': () => iOSTapTargetGuideline,
      'etiketli-hedef': () => labeledTapTargetGuideline,
      'metin-kontrast': () => textContrastGuideline,
      'etiketli-kontrol': () => labeledControlGuideline,
    };

typedef _Build = Widget Function(_Ctx c);

class _Ctx {
  _Ctx(this.repo, this.cue);
  final ContentRepository repo;
  final CueTextResolver cue;

  Discipline get guitar => repo.disciplines.firstWhere((d) => d.id == 'guitar');
  InstrumentHue get hue => InstrumentHues.of('guitar');
  Lesson lesson(LessonKind kind) =>
      guitar.courses.expand((c) => c.lessons).firstWhere((l) => l.kind == kind);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _Ctx ctx;
  setUpAll(() async {
    ctx = _Ctx(await ContentRepository.load(), await CueTextResolver.load());
  });

  setUp(() {
    final view = TestWidgetsFlutterBinding.ensureInitialized()
        .platformDispatcher
        .views
        .first;
    view.physicalSize = const Size(390, 844);
    view.devicePixelRatio = 1.0;
    addTearDown(view.resetPhysicalSize);
    addTearDown(view.resetDevicePixelRatio);
  });

  final Map<String, _Build> screens = <String, _Build>{
    'calgi-sayfasi': (c) => InstrumentScreenRoute(discipline: c.guitar),
    'kurs': (c) =>
        CourseScreenRoute(discipline: c.guitar, course: c.guitar.courses.first),
    'ders-puanli': (c) => LessonScoredScreenRoute(
      discipline: c.guitar,
      lesson: c.lesson(LessonKind.scored),
      hue: c.hue,
    ),
    'ders-demo': (c) => LessonDemoScreenRoute(
      discipline: c.guitar,
      lesson: c.lesson(LessonKind.demoOnly),
      hue: c.hue,
    ),
    'ders-kilitli': (c) => LessonLockedScreenRoute(
      discipline: c.guitar,
      lesson: c.lesson(LessonKind.locked),
      hue: c.hue,
    ),
    'degerlendirme': (c) => ReviewScreenRoute(
      disciplineId: c.guitar.id,
      disciplineName: c.guitar.displayName,
      lessonId: c.lesson(LessonKind.scored).id,
      lessonName: c.lesson(LessonKind.scored).displayName,
      instrumentGap: c.guitar.instrumentSpecificGap,
      onDone: () {},
      summary: const SessionSummary(
        elapsedSeconds: 30,
        sampleCount: 100,
        outCount: 10,
      ),
    ),
    // Kök: karşılama tamamsa sahne, değilse karşılama.
    'ana-kok-sahne': (c) => OstinatoHome(
      repo: c.repo,
      cueText: c.cue,
      store: InMemoryOnboardingStore(),
      alreadyOnboarded: true,
    ),
    'ana-kok-karsilama': (c) => OstinatoHome(
      repo: c.repo,
      cueText: c.cue,
      store: InMemoryOnboardingStore(),
      alreadyOnboarded: false,
    ),
    'yeni-ana-sayfa': (c) =>
        StageIntroScreen(onDone: () {}, onOpenLibrary: () {}),
    'karsilama': (c) => OnboardingScreen(
      repo: c.repo,
      store: InMemoryOnboardingStore(),
      onFinished: () {},
    ),
  };

  // Üretim teması (`OstinatoThemes`), açık VE koyu: kullanıcı ikisini de seçer.
  for (final b in Brightness.values) {
    for (final s in screens.entries) {
      for (final g in _guidelines.entries) {
        final id = '${s.key}/${b.name}/${g.key}';
        testWidgets('$id${_findings.containsKey(id) ? ' [BULGU]' : ''}', (
          t,
        ) async {
          final stage = s.key == 'ana-kok-sahne';
          if (stage) useTemporaryAppFolder();
          final handle = t.ensureSemantics();
          await t.pumpWidget(
            ContentRepositoryScope(
              repo: ctx.repo,
              cueText: ctx.cue,
              child: MaterialApp(
                theme: OstinatoThemes.forBrightness(b),
                home: s.value(ctx),
              ),
            ),
          );
          await t.pump();
          await t.pump();
          if (stage) {
            await settleStageRoot(t);
            expect(find.byKey(const Key('practice-start')), findsOneWidget);
          }
          expect(t.takeException(), isNull, reason: '$id: kurulum istisnasız');
          expect(find.byType(Scaffold), findsWidgets, reason: '$id: çizildi');
          await expectLater(t, meetsGuideline(g.value()));
          handle.dispose();
          if (stage) await dropStage(t);
        }, skip: _findings.containsKey(id));
      }
    }
  }

  // Bekçinin bekçisi: kılavuz eşleştiricileri bilerek bozuk bir hedefte
  // GERÇEKTEN kırmızı verir (yeşil sonuçlar boş geçiş değildir).
  testWidgets('kılavuzlar küçük etiketsiz hedefi yakalar', (t) async {
    final handle = t.ensureSemantics();
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            // Görünüm kenarına değen hedefler kılavuzca atlanır: ortada dur.
            alignment: Alignment.center,
            child: Semantics(
              container: true,
              button: true,
              onTap: () {},
              child: const SizedBox(width: 10, height: 10),
            ),
          ),
        ),
      ),
    );
    await expectLater(
      t,
      doesNotMeetGuideline(androidTapTargetGuideline),
      reason: 'küçük hedef',
    );
    await expectLater(
      t,
      doesNotMeetGuideline(labeledTapTargetGuideline),
      reason: 'etiketsiz hedef',
    );
    handle.dispose();
  });

  // Canlı ekran kamera kaynağı gerektirir; sahte kaynak + geri sayım atlanır.
  for (final b in Brightness.values) {
    for (final g in _guidelines.entries) {
      testWidgets('canli/${b.name}/${g.key}', (t) async {
        final handle = t.ensureSemantics();
        final src = FakePoseSource(<double?>[3.0]);
        await t.pumpWidget(
          ContentRepositoryScope(
            repo: ctx.repo,
            cueText: ctx.cue,
            child: MaterialApp(
              theme: OstinatoThemes.forBrightness(b),
              home: CameraHoldScreen(
                title: 'A comfortable sitting position',
                holdSeconds: 60,
                lessonId: kSittingLessonId,
                source: () => src,
                contract: Future.value(ctx.repo.contractOrNull('guitar')!),
              ),
            ),
          ),
        );
        await t.pump();
        await t.pump();
        expect(t.takeException(), isNull);
        await expectLater(t, meetsGuideline(g.value()));
        handle.dispose();
        await src.dispose();
      });
    }
  }
}
