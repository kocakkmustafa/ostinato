// O2-072: the stage is the root of the app with no switch and no way back to
// the old root. What the old root offered must stay reachable from the stage:
// old lessons, the course lists, Settings, the note tool, the tuner, ear
// training and the weekly goal. Every way is walked with real taps, there and
// back; also at large text, right to left, and when the stage cannot load.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/account_connection.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/design/app_scope.dart';
import 'package:ostinato/app/first_minutes/first_three_minutes_screen.dart';
import 'package:ostinato/app/onboarding_store.dart';
import 'package:ostinato/app/practice/loop/practice_loop_screen.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/v1_practice_list_screen.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';
import 'package:ostinato/app/recommended_update.dart';
import 'package:ostinato/app/retention/weekly_goal_card.dart';
import 'package:ostinato/app/screens/course_screen.dart';
import 'package:ostinato/app/screens/instrument_screen.dart';
import 'package:ostinato/app/screens/lesson_scored_screen.dart';
import 'package:ostinato/app/screens/lesson_demo_screen.dart';
import 'package:ostinato/app/screens/lesson_locked_screen.dart';
import 'package:ostinato/app/screens/library_screen.dart';
import 'package:ostinato/app/screens/onboarding_screen.dart';
import 'package:ostinato/app/screens/settings_screen.dart';
import 'package:ostinato/app/stage/ghost_policy.dart';
import 'package:ostinato/app/stage/ghost_store.dart';
import 'package:ostinato/app/stage/next_day_repeat.dart';
import 'package:ostinato/app/stage/stage_home_screen.dart';
import 'package:ostinato/app/stage/stage_intro_screen.dart';
import 'package:ostinato/app/tuner/tuner_screen.dart';
import 'package:ostinato/main.dart';
import 'package:permission_handler/permission_handler.dart';

import 'support/localized_widget_ready.dart';
import 'support/pump_until.dart';
import 'support/slow_disk.dart';
import 'support/stage_root.dart';
import 'support/ux_05f_rig.dart';

/// Records the test can change while another screen is open.
final class _Records implements V1PracticeProgress {
  final Map<String, V1PracticeRecord> records = {};
  bool fails = false;
  int failed = 0;

  void complete(String id) => records[id] = V1PracticeRecord.fromFormat1({
    'lessonId': id,
    'runs': 1,
    'bestAccuracy': .95,
    'bestHeard': .95,
    'bestBpm': 60,
    'lastRunAt': '2026-10-20T18:30:00.000Z',
    'passedAt': '2026-10-20T18:30:00.000Z',
    'passedBpm': 60,
    'completedAt': '2026-10-20T18:30:00.000Z',
    'completedBpm': 60,
    'evidence': 'measured_practice',
  });

  @override
  Future<Map<String, V1PracticeRecord>> load() async {
    await slowDisk();
    if (fails) {
      failed++;
      throw const FileSystemException('fixture');
    }
    return Map.of(records);
  }

  @override
  Future<V1PracticeRecord> recordRun(
    String id,
    PracticeRunSummary s, {
    DateTime? at,
  }) => throw StateError('no run in this file');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ContentRepository repo;
  late CueTextResolver cueText;
  final catalog = catalog05f();

  setUpAll(() async {
    await prepareRootTranslations();
    repo = await ContentRepository.load();
    cueText = await CueTextResolver.load();
  });
  setUp(resetAudioCaptureCoordinatorForTest);

  // The screens under the library open their real file stores.
  late Directory dir;
  setUp(() => dir = useTemporaryAppFolder());

  void view(WidgetTester t, [Size size = const Size(390, 844)]) {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
  }

  Widget app(
    Widget home, {
    String locale = 'en',
    double scale = 1,
    bool content = true,
  }) {
    final material = MaterialApp(
      locale: Locale(locale),
      supportedLocales: appSupportedLocales,
      localizationsDelegates: appLocalizationsDelegates,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: home,
    );
    return content
        ? ContentRepositoryScope(repo: repo, cueText: cueText, child: material)
        : material;
  }

  Widget stage(
    Rig05f rig,
    V1PracticeProgress records, {
    Future<void> Function(BuildContext)? settingsOpener,
    bool openLibraryOnStart = false,
    GhostStore? ghostStore,
  }) => StageHomeScreen(
    ghostStore: ghostStore,
    catalog: catalog,
    progressFactory: (_) => records,
    checksFactory: (_) => Checks05f(),
    controllerFactory: rig.factory,
    seed: 1,
    setupStore: MemorySetupProfileStore(),
    micStatus: () async => PermissionStatus.granted,
    weeklyGoalLoader: () async => null,
    settingsOpener: settingsOpener,
    openLibraryOnStart: openLibraryOnStart,
  );

  Future<void> frames(WidgetTester t) async {
    for (var i = 0; i < 6; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 2)),
      );
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> tap(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pump();
    await t.tap(f);
    await frames(t);
  }

  /// The visible back control, found by the name a screen reader says.
  Future<void> back(WidgetTester t, String label) async {
    // Some pages read their files before they show anything.
    await waitFor(t, find.byTooltip(label), what: 'a way back');
    // Headers scroll with their page, so the learner scrolls up to them.
    await t.ensureVisible(find.byTooltip(label).last);
    await t.pump();
    final button = find.byTooltip(label).hitTestable();
    expect(button, findsOneWidget, reason: 'a visible way back');
    await t.tap(button);
    await frames(t);
  }

  String shownLesson(WidgetTester t) => t
      .widget<PracticeLoopScreen>(
        find.byType(PracticeLoopScreen, skipOffstage: false),
      )
      .lesson
      .id;

  for (final (tag, scale, label) in const [
    ('en', 1.0, 'Back'),
    ('en', 3.0, 'Back'),
    ('ar', 1.0, null),
    ('ar', 2.0, null),
  ]) {
    testWidgets('every old way is reachable from the stage and leads back '
        '($tag, text x$scale)', (t) async {
      view(t);
      final semantics = t.ensureSemantics();
      final rig = Rig05f();
      await t.pumpWidget(
        app(stage(rig, _Records()), locale: tag, scale: scale),
      );
      await waitForLocalizedFixture(
        t,
        languageTag: tag,
        anchor: find.byKey(const Key('stage-home')),
        reason: 'stage',
      );
      final context = t.element(find.byKey(const Key('stage-home')));
      final backName = localized(context, 'Back', 'Geri');
      if (label != null) expect(backName, label);
      expect(
        Directionality.of(context),
        tag == 'ar' ? TextDirection.rtl : TextDirection.ltr,
      );

      // Settings, from the stage itself.
      await openSettingsFromStage(t);
      await back(t, backName);
      expect(find.byKey(const Key('stage-device-layer')), findsOneWidget);
      await tap(t, find.byKey(const Key('stage-layer-close')));

      // The library: its row is one named button.
      await tap(t, find.byKey(const Key('stage-handle-other')));
      final row = find.byKey(const Key('stage-library-entry'));
      await t.ensureVisible(row);
      await t.pump();
      expect(t.getSize(row).height, greaterThanOrEqualTo(48));
      expect(
        t.getSemantics(row),
        isSemantics(
          label: localized(context, 'Open the library', 'Kütüphaneyi aç'),
          isButton: true,
          hasTapAction: true,
        ),
      );
      await tap(t, row);
      expect(find.byType(LibraryScreen), findsOneWidget);
      expect(find.byType(WeeklyGoalCard), findsOneWidget);

      Future<void> thereAndBack(
        Finder entry,
        Type screen, {
        Future<void> Function()? inside,
        String? closeName,
      }) async {
        await tap(t, entry);
        expect(find.byType(screen), findsOneWidget, reason: '$screen');
        await inside?.call();
        await back(t, closeName ?? backName);
        expect(find.byType(screen), findsNothing, reason: '$screen closed');
      }

      // The starter lesson.
      await thereAndBack(
        find.byKey(const Key('starter-guitar')),
        LessonScoredScreenRoute,
      );
      // The tuner and ear training.
      await tap(t, find.byKey(const Key('tuner-entry')));
      expect(find.byType(TunerScreen), findsOneWidget);
      await tap(t, find.byKey(const Key('tuner-back')));
      await thereAndBack(
        find.byKey(const Key('ear-training-entry')),
        V1PracticeListScreen,
      );
      // Settings, from the library as before.
      await thereAndBack(find.text('⚙'), SettingsScreen);

      // Guitar: the measured course list, the note tool, the old course.
      await tap(t, find.byKey(const Key('guitar-card-measured')));
      expect(find.byType(InstrumentScreenRoute), findsOneWidget);
      await thereAndBack(
        find.byKey(const Key('guitar-course-entry')),
        V1PracticeListScreen,
      );
      await tap(t, find.byKey(const Key('guitar-note-observation-entry')));
      expect(find.byType(InstrumentScreenRoute), findsNothing);
      await back(t, backName);
      final guitar = repo.disciplines.firstWhere((d) => d.id == 'guitar');
      final course = guitar.courses.first;
      final inInstrument = t.element(find.byType(InstrumentScreenRoute));
      await thereAndBack(
        find.text(catalogName(inInstrument, course.id, course.displayName)),
        CourseScreenRoute,
      );
      await back(
        t,
        localized(inInstrument, 'Back to library', 'Kütüphaneye dön'),
      );
      expect(find.byType(LibraryScreen), findsOneWidget);
      await back(t, backName);

      // And the stage is there again, whole.
      expect(find.byType(LibraryScreen), findsNothing);
      expect(find.byKey(const Key('stage-headline')), findsOneWidget);
      expect(find.byKey(const Key('practice-start')), findsOneWidget);
      expect(t.takeException(), isNull);
      semantics.dispose();
      await dispose05f(t, rig);
    });
  }

  testWidgets('O2-079: a reset in the Settings of the library also takes the '
      'bar that comes back off the stage', (t) async {
    view(t);
    final rig = Rig05f();
    final ghost = MemoryGhostStore(
      const GhostState(
        repeats: RepeatState(
          item: NextDayRepeat(
            lessonId: 'gtr-s1-m02-02',
            bar: 0,
            bpm: 50,
            day: '2020-01-01',
            tries: [],
          ),
        ),
      ),
    );
    await t.pumpWidget(app(stage(rig, _Records(), ghostStore: ghost)));
    await waitForLocalizedFixture(
      t,
      languageTag: 'en',
      anchor: find.byKey(const Key('stage-repeat-due')),
      reason: 'the bar that comes back',
    );
    await tap(t, find.byKey(const Key('stage-handle-other')));
    await tap(t, find.byKey(const Key('stage-library-entry')));
    expect(find.byType(LibraryScreen), findsOneWidget);
    ghost.state = const GhostState(); // what the reset leaves
    await back(t, 'Back');
    expect(find.byType(LibraryScreen), findsNothing);
    expect(find.byKey(const Key('stage-repeat-due')), findsNothing);
    await dispose05f(t, rig);
  });

  for (final (tag, scale) in const [('en', 1.0), ('en', 3.0), ('ar', 2.0)]) {
    testWidgets('every old guitar lesson is three pages from the stage: the '
        'guitar page, its course, the lesson ($tag, text x$scale)', (t) async {
      view(t);
      final semantics = t.ensureSemantics();
      final rig = Rig05f();
      await t.pumpWidget(
        app(stage(rig, _Records()), locale: tag, scale: scale),
      );
      await waitForLocalizedFixture(
        t,
        languageTag: tag,
        anchor: find.byKey(const Key('stage-home')),
        reason: 'stage',
      );
      final context = t.element(find.byKey(const Key('stage-home')));
      final backName = localized(context, 'Back', 'Geri');
      await tap(t, find.byKey(const Key('stage-handle-other')));
      final row = find.byKey(const Key('stage-guitar-courses-entry'));
      await t.ensureVisible(row);
      await t.pump();
      expect(t.getSize(row).height, greaterThanOrEqualTo(48));
      expect(
        t.getSemantics(row),
        isSemantics(
          label:
              '${localized(context, 'Guitar', 'Gitar')} · '
              '${localized(context, 'Courses', 'Kurslar')}',
          isButton: true,
          hasTapAction: true,
        ),
      );
      await tap(t, row);
      expect(find.byType(InstrumentScreenRoute), findsOneWidget);
      expect(find.byType(LibraryScreen), findsNothing);

      final course = repo.disciplines
          .firstWhere((d) => d.id == 'guitar')
          .courses
          .first;
      final page = t.element(find.byType(InstrumentScreenRoute));
      await tap(t, find.text(catalogName(page, course.id, course.displayName)));
      expect(find.byType(CourseScreenRoute), findsOneWidget);
      for (final (kind, screen) in const [
        (LessonKind.demoOnly, LessonDemoScreenRoute),
        (LessonKind.locked, LessonLockedScreenRoute),
        (LessonKind.scored, LessonScoredScreenRoute),
      ]) {
        final lesson = course.lessons.firstWhere((l) => l.kind == kind);
        final list = t.element(find.byType(CourseScreenRoute));
        await tap(
          t,
          find.text(catalogName(list, lesson.id, lesson.displayName)),
        );
        expect(find.byType(screen), findsOneWidget, reason: '$kind');
        await back(t, backName);
        expect(find.byType(screen), findsNothing, reason: '$kind closed');
      }
      await back(t, backName);
      // Opened from the stage: back is "Back", not "Back to library".
      await back(t, backName);
      expect(find.byType(InstrumentScreenRoute), findsNothing);
      expect(find.byKey(const Key('practice-start')), findsOneWidget);
      expect(t.takeException(), isNull);
      semantics.dispose();
      await dispose05f(t, rig);
    });
  }

  for (final (tag, scale) in const [('en', 1.0), ('ar', 3.0)]) {
    testWidgets('a stage that cannot read its records still opens the library, '
        'Settings and "My path" ($tag, text x$scale)', (t) async {
      view(t);
      final rig = Rig05f();
      final records = _Records()..fails = true;
      await t.pumpWidget(app(stage(rig, records), locale: tag, scale: scale));
      await waitForLocalizedFixture(
        t,
        languageTag: tag,
        anchor: find.byKey(const Key('stage-home')),
        reason: 'stage',
      );
      expect(find.byKey(const Key('stage-load-error')), findsOneWidget);
      expect(t.takeException(), isNull, reason: 'no overflow');

      await openSettingsFromStage(t);
      await t.binding.handlePopRoute();
      await frames(t);
      await t.binding.handlePopRoute(); // closes the layer
      await frames(t);
      expect(find.byKey(const Key('stage-device-layer')), findsNothing);
      await openLibraryFromStage(t);
      await t.binding.handlePopRoute();
      await frames(t);
      await tap(t, find.byKey(const Key('stage-handle-path')));
      expect(find.byKey(const Key('stage-path-layer')), findsOneWidget);
      await tap(t, find.byKey(const Key('stage-layer-close')));

      // The records are readable again: "Try again" brings the lesson.
      records.fails = false;
      await tap(t, find.byKey(const Key('stage-retry')));
      expect(find.byKey(const Key('stage-headline')), findsOneWidget);
      await dispose05f(t, rig);
    });
  }

  testWidgets('without packaged content there is no dead library row', (
    t,
  ) async {
    view(t);
    final rig = Rig05f();
    await t.pumpWidget(app(stage(rig, _Records()), content: false));
    await settleStageRoot(t);
    await tap(t, find.byKey(const Key('stage-handle-other')));
    expect(find.byKey(const Key('stage-tuner-entry')), findsOneWidget);
    expect(find.byKey(const Key('stage-library-entry')), findsNothing);
    expect(find.byKey(const Key('stage-guitar-courses-entry')), findsNothing);
    await dispose05f(t, rig);
  });

  testWidgets('what was done in the library or reset in Settings moves the '
      'stage to the lesson that is next now', (t) async {
    view(t);
    final rig = Rig05f();
    final records = _Records();
    await t.pumpWidget(
      app(
        stage(
          rig,
          records,
          settingsOpener: (_) async => records.records.clear(),
        ),
      ),
    );
    await settleStageRoot(t);
    final first = shownLesson(t);

    await openLibraryFromStage(t);
    final before = catalog.lessons.takeWhile((l) => l.id != first);
    for (final l in [...before, catalog.lesson(first)!]) {
      records.complete(l.id);
    }
    await back(t, 'Back');
    await pumpUntilTrue(
      t,
      () => shownLesson(t) != first,
      'the stage moves to the next lesson',
    );
    final second = shownLesson(t);
    expect(second, isNot(first));
    expect(records.records.containsKey(second), isFalse);

    await tap(t, find.byKey(const Key('stage-handle-setup')));
    await tap(t, find.byKey(const Key('stage-device-settings')));
    await pumpUntilTrue(
      t,
      () => shownLesson(t) == first,
      'the stage goes back after the reset',
    );
    expect(shownLesson(t), first, reason: 'the progress was reset');

    // A read that fails on the way back keeps what is shown.
    await tap(t, find.byKey(const Key('stage-layer-close')));
    await openLibraryFromStage(t);
    records.fails = true;
    await back(t, 'Back');
    await pumpUntilTrue(t, () => records.failed > 0, 'the read that fails');
    await frames(t);
    expect(shownLesson(t), first);
    expect(find.byKey(const Key('stage-load-error')), findsNothing);
    await dispose05f(t, rig);
  });

  testWidgets('the update notice shows on the stage and can be closed', (
    t,
  ) async {
    addTearDown(RecommendedUpdateNotice.resetForTest);
    view(t);
    final rig = Rig05f();
    await t.pumpWidget(app(stage(rig, _Records())));
    await settleStageRoot(t);
    final close = find.descendant(
      of: find.byType(RecommendedUpdateBanner),
      matching: find.byType(IconButton),
    );
    expect(close, findsNothing);
    RecommendedUpdateNotice.visible.value = true;
    await t.pump();
    expect(close, findsOneWidget);
    await t.tap(close);
    await t.pump();
    expect(close, findsNothing);
    expect(find.byKey(const Key('practice-start')), findsOneWidget);
    await dispose05f(t, rig);
  });

  group('"Home has changed", once for an updating learner', () {
    Widget home(InMemoryOnboardingStore store, Rig05f rig) => OstinatoHome(
      repo: repo,
      cueText: cueText,
      store: store,
      alreadyOnboarded: true,
      stageIntroPending: true,
      stageHomeBuilder: (_) => stage(rig, _Records()),
    );

    for (final (tag, scale) in const [('en', 1.0), ('en', 3.0), ('ar', 3.0)]) {
      testWidgets('it can be read and closed ($tag, text x$scale)', (t) async {
        view(t, const Size(320, 568));
        final semantics = t.ensureSemantics();
        final rig = Rig05f();
        final store = InMemoryOnboardingStore(complete: true, introSeen: false);
        await t.pumpWidget(app(home(store, rig), locale: tag, scale: scale));
        await waitForLocalizedFixture(
          t,
          languageTag: tag,
          anchor: find.byKey(const Key('stage-intro')),
          reason: 'intro',
        );
        expect(
          t.getSemantics(find.byKey(const Key('stage-intro-title'))),
          isSemantics(isHeader: true),
        );
        for (final key in ['stage-intro-library', 'stage-intro-done']) {
          final button = find.byKey(Key(key));
          await t.ensureVisible(button);
          await t.pump();
          expect(button.hitTestable(), findsOneWidget);
          expect(t.getSize(button).height, greaterThanOrEqualTo(48));
        }
        expect(await store.stageIntroSeen(), isFalse);
        await t.tap(find.byKey(const Key('stage-intro-done')));
        await settleStageRoot(t);
        expect(find.byType(StageIntroScreen), findsNothing);
        expect(find.byType(StageHomeScreen), findsOneWidget);
        expect(await store.stageIntroSeen(), isTrue);
        expect(t.takeException(), isNull);
        semantics.dispose();
        await dispose05f(t, rig);
      });
    }

    testWidgets('its "Open the library" opens the library over the stage', (
      t,
    ) async {
      view(t);
      final store = InMemoryOnboardingStore(complete: true, introSeen: false);
      await t.pumpWidget(
        app(
          OstinatoHome(
            repo: repo,
            cueText: cueText,
            store: store,
            alreadyOnboarded: true,
            stageIntroPending: true,
          ),
        ),
      );
      await frames(t);
      await tap(t, find.byKey(const Key('stage-intro-library')));
      expect(find.byType(LibraryScreen), findsOneWidget);
      expect(await store.stageIntroSeen(), isTrue);
      await back(t, 'Back');
      await settleStageRoot(t);
      expect(find.byType(LibraryScreen), findsNothing);
      expect(find.byType(StageHomeScreen), findsOneWidget);
      await dropStage(t);
    });
  });

  group('the app shell', () {
    Future<void> boot(
      WidgetTester t,
      OnboardingStore store,
      ValueNotifier<String?> user,
      Finder until,
    ) async {
      view(t);
      await t.pumpWidget(
        OstinatoApp(
          store: store,
          accountConnection: AccountConnection(
            userId: user,
            pageBuilder: (_) => const Scaffold(body: Text('ACCOUNT')),
          ),
        ),
      );
      await waitFor(t, until);
    }

    Future<void> end(WidgetTester t, ValueNotifier<String?> user) async {
      await settleStageRoot(t);
      await dropStage(t);
      user.dispose();
    }

    testWidgets('a finished welcome does not come back when the learner signs '
        'in in the same session, and no "Home has changed" follows', (t) async {
      final user = ValueNotifier<String?>(null);
      await boot(
        t,
        InMemoryOnboardingStore(),
        user,
        find.byKey(const Key('onboarding-primary')),
      );
      await tap(t, find.byKey(const Key('onboarding-primary')));
      await skipFirstMinutes(t);
      await settleStageRoot(t);
      user.value = '11111111-1111-4111-8111-111111111111';
      await frames(t);
      expect(find.byType(OnboardingScreen), findsNothing);
      expect(find.byType(FirstThreeMinutesScreen), findsNothing);
      expect(find.byType(StageIntroScreen), findsNothing);
      await end(t, user);
    });

    testWidgets('an updating learner sees "Home has changed" once, also across '
        'an account change', (t) async {
      final user = ValueNotifier<String?>(null);
      await boot(
        t,
        InMemoryOnboardingStore(complete: true, introSeen: false),
        user,
        find.byType(StageIntroScreen),
      );
      await tap(t, find.byKey(const Key('stage-intro-done')));
      await settleStageRoot(t);
      user.value = '11111111-1111-4111-8111-111111111111';
      await frames(t);
      expect(find.byType(StageIntroScreen), findsNothing);
      await end(t, user);
    });
  });

  group('the marker file', () {
    const store = FileOnboardingStore();

    test('a 1.0.x marker means: welcome seen, changed home not seen', () async {
      File(
        '${dir.path}/onboarding-v1.done',
      ).writeAsStringSync('Ostinato onboarding v1 seen.\n');
      expect(await store.isComplete(), isTrue);
      expect(await store.stageIntroSeen(), isFalse);
      await store.markStageIntroSeen();
      expect(await store.isComplete(), isTrue);
      expect(await store.stageIntroSeen(), isTrue);
      expect(dir.listSync(), hasLength(1), reason: 'no new stored file');
    });

    test('a new learner who finished the 2.0 welcome never sees it', () async {
      expect(await store.isComplete(), isFalse);
      expect(await store.stageIntroSeen(), isFalse);
      await store.markComplete();
      expect(await store.isComplete(), isTrue);
      expect(await store.stageIntroSeen(), isTrue);
    });

    test('an unreadable marker shows the welcome, never the notice', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            appFolderChannel,
            (_) async => throw PlatformException(code: 'fixture'),
          );
      expect(await store.isComplete(), isFalse);
      expect(await store.stageIntroSeen(), isTrue);
      await store.markStageIntroSeen(); // never throws
    });
  });

  test('no switch is left that could bring the old root back', () {
    final code = [
      for (final f in Directory(
        'lib',
      ).listSync(recursive: true).whereType<File>())
        if (f.path.endsWith('.dart')) f.readAsStringSync(),
    ].join('\n');
    for (final name in [
      'ostinatoStageHomeEnabled',
      'OSTINATO_DEVDAY_STAGE_HOME',
      'stageHomeOpen',
    ]) {
      expect(code, isNot(contains(name)));
    }
  });
}
