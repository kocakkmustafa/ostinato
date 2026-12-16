// OST-193 (hareketi azalt): alıştırma listesindeki birim satırının ok simgesi
// (`AnimatedRotation`) `disableAnimations` açıkken GERÇEK ekranda sıfır süreli
// olmalı. Mevcut kaynak-metin taraması (ost_193_azaltilmis_hareket_r2_test)
// bunu yalnız yazıdan kanıtlar; bu test gerçek `V1PracticeListScreen` ile
// davranışı kanıtlar. Sahte kaynaklar yalnız ilerleme/denetim deposudur.
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_theme.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_practice_list_screen.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';

final class _Checks implements V1LessonChecks {
  @override
  Future<Map<String, V1LessonCheck>> load() async => const {};
  @override
  Future<V1LessonCheck> record(
    String lessonId,
    V1CheckEvidence evidence, {
    DateTime? at,
  }) async => V1LessonCheck(
    lessonId: lessonId,
    evidence: evidence,
    at: at ?? DateTime.utc(2026, 12, 3),
  );
}

final class _Progress implements V1PracticeProgress {
  @override
  Future<Map<String, V1PracticeRecord>> load() async => {};
  @override
  Future<V1PracticeRecord> recordRun(
    String id,
    PracticeRunSummary s, {
    DateTime? at,
  }) async => V1PracticeRecord(lessonId: id).withRun(s, DateTime.utc(2026));
}

/// Üretim temasıyla gerçek liste ekranı; `disableAnimations` MaterialApp'in
/// içinde (builder) verilir ki ekranın gördüğü MediaQuery o olsun.
Widget _host(V1CourseCatalog catalog, {required bool disableAnimations}) =>
    MaterialApp(
      theme: OstinatoThemes.forBrightness(Brightness.light),
      locale: const Locale('en'),
      supportedLocales: const [Locale('en'), Locale('tr')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(disableAnimations: disableAnimations),
        child: child!,
      ),
      home: V1PracticeListScreen(
        catalog: Future.value(catalog),
        progressFactory: (_) => _Progress(),
        checksFactory: (_) => _Checks(),
        setupStore: MemorySetupProfileStore(),
      ),
    );

/// Birim satırlarının ok simgesini saran `AnimatedRotation`lar.
Finder get _arrows => find.ancestor(
  of: find.byIcon(Icons.expand_more),
  matching: find.byType(AnimatedRotation),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late V1CourseCatalog catalog;
  setUpAll(() async {
    catalog = await V1CourseCatalog.load();
  });

  setUp(() {
    final view = TestWidgetsFlutterBinding.ensureInitialized()
        .platformDispatcher
        .views
        .first;
    view.physicalSize = const Size(420, 2400);
    view.devicePixelRatio = 1.0;
    addTearDown(view.resetPhysicalSize);
    addTearDown(view.resetDevicePixelRatio);
  });

  Future<void> pumpScreen(WidgetTester t, {required bool reduce}) async {
    await t.pumpWidget(_host(catalog, disableAnimations: reduce));
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
  }

  testWidgets('hareketi azalt açık: birim oku sıfır süreli ve anında döner', (
    t,
  ) async {
    await pumpScreen(t, reduce: true);

    final arrows = t.widgetList<AnimatedRotation>(_arrows).toList();
    expect(arrows, isNotEmpty, reason: 'birim satırı oku bulunamadı');
    for (final a in arrows) {
      expect(a.duration, Duration.zero);
    }

    final before = arrows.first.turns;
    await t.tap(
      find
          .ancestor(
            of: find.byIcon(Icons.expand_more).first,
            matching: find.byType(ListTile),
          )
          .first,
    );
    await t.pump();

    final after = t.widgetList<AnimatedRotation>(_arrows).first;
    expect(after.turns, isNot(before), reason: 'ok dönmedi (satır açılmadı)');
    expect(after.duration, Duration.zero);
    // `hasScheduledFrame` / pumpAndSettle burada güvenilmez (ink, odak halkası
    // gibi başka animasyonlar da kare ister). Doğrudan okun kendi animasyonuna
    // bakılır: tek pump sonrası tamamlanmış olmalı, çalışıyor olmamalı.
    final rotation = t.widget<RotationTransition>(
      find.descendant(
        of: _arrows.first,
        matching: find.byType(RotationTransition),
      ),
    );
    expect(rotation.turns.status, AnimationStatus.completed);
    expect(rotation.turns.value, after.turns);
  });

  testWidgets('hareketi azalt kapalı: aynı okun süresi sıfırdan büyük', (
    t,
  ) async {
    await pumpScreen(t, reduce: false);

    final arrows = t.widgetList<AnimatedRotation>(_arrows).toList();
    expect(arrows, isNotEmpty, reason: 'birim satırı oku bulunamadı');
    for (final a in arrows) {
      expect(a.duration, greaterThan(Duration.zero));
    }
  });
}
