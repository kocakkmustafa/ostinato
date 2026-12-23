// OST-100 (DEN-AE-16): çalışma/pratik tarafı ekranlara dört erişilebilirlik
// kılavuzu. Üretim teması (`OstinatoThemes`, açık ve koyu), gerçek v1 içerik
// dosyaları. Sahte kaynaklar yalnız ses/kamera kapısını kapatır; ekran kodu
// gerçektir. Bulgu çıkarsa `_findings` içine literal açıklamayla yazılır.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_theme.dart';
import 'package:ostinato/app/audio/audio_capture_channel.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/drill/drill_screen.dart';
import 'package:ostinato/app/practice/camera/camera_hold_screen.dart';
import 'package:ostinato/app/practice/camera/mirror_camera.dart';
import 'package:ostinato/app/practice/camera/mirror_hold_screen.dart';
import 'package:ostinato/app/practice/loop/practice_loop_screen.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_lesson_reader_screen.dart';
import 'package:ostinato/app/practice/loop/v1_practice_list_screen.dart';
import 'package:ostinato/app/practice/setup/audio_environment.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';
import 'package:ostinato/app/practice/setup/setup_wizard_screen.dart';
import 'package:ostinato/app/test_flow/test_flow_screen.dart';
import 'package:ostinato/app/test_flow/test_flow_store.dart';
import 'package:ostinato_posture/ostinato_posture.dart';
import 'package:permission_handler/permission_handler.dart';

import 'package:ostinato/app/voice/voice_rules.dart';
import 'package:ostinato/app/voice/voice_state.dart';

import 'support/labeled_control_guideline.dart';
import 'support/ux_05f_rig.dart';
import 'support/voice_screen_rig.dart';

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

V1Lesson _lesson(String course, String id) => V1Lesson.fromJson(
  jsonDecode(File('content/v1/$course/$id.json').readAsStringSync()),
);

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

final class _Flow implements TestFlowProgress {
  @override
  Future<Map<int, TestSectionResult>> load(String lessonId) async => {};
  @override
  Future<TestSectionResult> record(
    String lessonId,
    int index, {
    required bool passed,
    DateTime? at,
  }) async =>
      TestSectionResult(index: index, passed: passed, at: DateTime.utc(2026));
}

final class _Mirror implements MirrorCamera {
  @override
  Future<SurfaceState?> open() async => null;
  @override
  Widget preview() => const SizedBox(key: Key('script-preview'), height: 40);
  @override
  Future<void> close() async {}
}

final class _Probe extends AudioEnvironmentProbe {
  const _Probe();
  @override
  Future<AudioEnvironment> read() async => AudioEnvironment.unknown;
}

AudioInputController _audio() => AudioInputController(
  channel: FakeAudioCaptureChannel(),
  requestMicrophonePermission: () async => PermissionStatus.granted,
);

typedef _Build = Widget Function();

/// `practiceHost` ile aynı yerelleştirme, ama üretim teması (açık/koyu).
Widget _host(Brightness b, Widget home) => MaterialApp(
  theme: OstinatoThemes.forBrightness(b),
  locale: const Locale('en'),
  supportedLocales: const [Locale('en'), Locale('tr')],
  localizationsDelegates: const [
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ],
  home: home,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late V1CourseCatalog gtr;
  late PostureContract guitar;
  setUpAll(() async {
    gtr = await V1CourseCatalog.load();
    guitar = PostureContract.fromJson(
      File('assets/config/posture-contract.json').readAsStringSync(),
      'guitar',
    );
  });

  setUp(() {
    resetAudioCaptureCoordinatorForTest();
    final view = TestWidgetsFlutterBinding.ensureInitialized()
        .platformDispatcher
        .views
        .first;
    view.physicalSize = const Size(420, 2400);
    view.devicePixelRatio = 1.0;
    addTearDown(view.resetPhysicalSize);
    addTearDown(view.resetDevicePixelRatio);
  });

  final Map<String, _Build> screens = <String, _Build>{
    'alistirma-drill': () => DrillScreen(
      drill: _lesson('gtr', 'gtr-s2-m09-02').practice.drill!,
      title: 'Drill',
      seed: 11,
    ),
    // O2-155: the first-time text, and a task that is ready to sing.
    'ses-ilk': () => VoiceScreenRig(
      kVoiceFirstHum,
      state: const VoiceState(adult: true),
    ).screen,
    'ses-gorev': () => VoiceScreenRig('voc-s2-m08-01').screen,
    'kamera-tutma': () => CameraHoldScreen(
      title: 'A comfortable sitting position',
      holdSeconds: 60,
      lessonId: 'gtr-s1-m01-02',
      source: FakePoseSource(<double?>[3.0, 3.0]),
      contract: Future.value(guitar),
    ),
    'ayna-tutma': () => MirrorHoldScreen(
      title: 'Pick and fretting hand',
      holdSeconds: 30,
      camera: _Mirror.new,
    ),
    // OST-074 wave 2: the practice screen with the mirror card visible.
    'pratik-ayna-karti': () => PracticeLoopScreen(
      lesson: _lesson('gtr', 'gtr-s1-m03-07'),
      progress: _Progress(),
      seed: 1,
      setupStore: MemorySetupProfileStore(),
      controllerFactory: Rig05f().factory,
      cameraLessonsOpen: true,
      mirrorCamera: _Mirror.new,
    ),
    'ders-okuyucu': () => V1LessonReaderScreen(
      lesson: gtr.lesson('gtr-s1-m01-02')!,
      checks: _Checks(),
    ),
    'v1-liste': () => V1PracticeListScreen(
      catalog: Future.value(gtr),
      progressFactory: (_) => _Progress(),
      checksFactory: (_) => _Checks(),
      setupStore: MemorySetupProfileStore(),
    ),
    'kurulum-sihirbazi': () => SetupWizardScreen(
      store: MemorySetupProfileStore(),
      audioFactory: _audio,
      environment: const _Probe(),
    ),
    'test-akisi': () => TestFlowScreen(
      lesson: _lesson('ear', 'ear-s2-m08-06'),
      store: _Flow(),
      checks: _Checks(),
      runPart: (context, part) async => true,
    ),
  };

  // Üretim teması (`OstinatoThemes`), açık VE koyu.
  for (final b in Brightness.values) {
    for (final s in screens.entries) {
      for (final g in _guidelines.entries) {
        final id = '${s.key}/${b.name}/${g.key}';
        testWidgets('$id${_findings.containsKey(id) ? ' [BULGU]' : ''}', (
          t,
        ) async {
          final handle = t.ensureSemantics();
          await t.pumpWidget(_host(b, s.value()));
          await t.pump();
          await t.pump(const Duration(milliseconds: 300));
          expect(t.takeException(), isNull, reason: '$id: kurulum istisnasız');
          expect(find.byType(Scaffold), findsWidgets, reason: '$id: çizildi');
          await expectLater(t, meetsGuideline(g.value()));
          handle.dispose();
          await t.pumpWidget(const SizedBox());
          await t.pump();
        }, skip: _findings.containsKey(id));
      }
    }
  }

  // Öz-kontrol bölümü (`SelfCheckPart`, test akışının içinden açılır): bölüm
  // satırına dokunulur, onay kutulu sayfa açılır.
  for (final b in Brightness.values) {
    for (final g in _guidelines.entries) {
      final id = 'oz-kontrol-bolumu/${b.name}/${g.key}';
      testWidgets('$id${_findings.containsKey(id) ? ' [BULGU]' : ''}', (
        t,
      ) async {
        final handle = t.ensureSemantics();
        final lesson = _lesson('ear', 'ear-s2-m08-06');
        final i = lesson.practice.sections.indexWhere(
          (p) => p.kind == V1SectionKind.selfCheck,
        );
        expect(i, isNonNegative, reason: 'derste öz-kontrol bölümü var');
        await t.pumpWidget(
          _host(
            b,
            TestFlowScreen(lesson: lesson, store: _Flow(), checks: _Checks()),
          ),
        );
        await t.pump();
        await t.pump(const Duration(milliseconds: 300));
        await t.ensureVisible(find.byKey(Key('test-flow-part-$i')));
        await t.tap(find.byKey(Key('test-flow-part-$i')));
        await t.pumpAndSettle();
        expect(
          find.byType(CheckboxListTile),
          findsWidgets,
          reason: 'öz-kontrol sayfası açıldı',
        );
        expect(t.takeException(), isNull, reason: '$id: istisnasız');
        await expectLater(t, meetsGuideline(g.value()));
        handle.dispose();
        await t.pumpWidget(const SizedBox());
        await t.pump();
      }, skip: _findings.containsKey(id));
    }
  }
}
