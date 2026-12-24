// O2-087-T2: the three new file notices on a small screen (360x640), at normal
// and large text, in all 14 languages (Arabic: right to left), in real fonts.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/course/ear_weak_points_copy.dart';
import 'package:ostinato/app/design/ostinato_theme.dart';
import 'package:ostinato/app/practice/loop/ear_weak_points_card.dart';
import 'package:ostinato/app/practice/loop/practice_loop_screen.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';
import 'package:ostinato/app/retention/retention_copy.dart';
import 'package:ostinato/app/retention/weekly_goal_card.dart';
import 'package:ostinato/app/retention/weekly_goal_store.dart';
import 'package:ostinato/app/screens/settings_copy.dart';
import 'package:ostinato/app/stage/listening_off_store.dart';
import 'package:ostinato/app/stage/stage_home_screen.dart';
import 'package:ostinato/app/ui_copy.dart';
import 'package:permission_handler/permission_handler.dart';

import 'support/localized_widget_ready.dart';
import 'support/overflow_rig.dart';
import 'support/pump_until.dart';
import 'support/ux_05f_rig.dart';

void main() {
  late Directory dir;
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadRealFonts();
    await prepareRootTranslations();
  });
  setUp(() {
    dir = Directory.systemTemp.createTempSync('o2087t2_layout');
    V1ProgressQuarantineNotice.resetForTest();
    V1ProgressNewerSchemaNotice.resetForTest();
  });
  tearDown(() => dir.deleteSync(recursive: true));

  Future<Directory> root() async => dir;
  void damage(String name) =>
      File('${dir.path}/$name').writeAsStringSync('{ half');

  Future<void> show(
    WidgetTester t,
    Widget home,
    String tag,
    double scale,
  ) async {
    t.view.physicalSize = const Size(360, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: ostinatoTheme(),
        locale: localeForLanguageTag(tag),
        supportedLocales: appSupportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        builder: (c, child) => MediaQuery(
          data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)),
          child: Builder(builder: (c) => ostinatoAppBuilder(c, child)),
        ),
        home: home,
      ),
    );
    await waitForLocalizedFixture(
      t,
      languageTag: tag,
      anchor: find.byType(home.runtimeType),
      reason: tag,
    );
  }

  /// The whole translated text is inside the screen's width, nothing cut.
  void expectWhole(
    WidgetTester t,
    Finder notice,
    List<UiCopy> lines,
    String tag,
  ) {
    final context = t.element(notice);
    expect(
      Directionality.of(context),
      tag == 'ar' ? TextDirection.rtl : TextDirection.ltr,
    );
    for (final line in lines) {
      final text = uiText(context, line);
      if (tag != 'en') expect(text, isNot(line.$1), reason: tag);
      final shown = find.descendant(of: notice, matching: find.text(text));
      expect(shown, findsOneWidget, reason: '$tag: $text');
      final box = t.getRect(shown);
      expect(box.left, greaterThanOrEqualTo(0));
      expect(box.right, lessThanOrEqualTo(360));
    }
    expect(clippedParagraphs(t), isEmpty, reason: tag);
    expect(t.takeException(), isNull, reason: tag);
  }

  for (final tag in supportedLanguageTags) {
    for (final scale in [1.0, 2.0, 3.0]) {
      testWidgets('ear list [$tag] ${scale}x', (t) async {
        await show(
          t,
          const Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  EarWeakPointsNotice(copy: EarWeakPointsCopy.listNewerVersion),
                  EarWeakPointsNotice(copy: EarWeakPointsCopy.listDamaged),
                ],
              ),
            ),
          ),
          tag,
          scale,
        );
        final both = find.byKey(const Key('ear-weak-notice'));
        expect(both, findsNWidgets(2));
        expectWhole(t, both.first, [EarWeakPointsCopy.listNewerVersion], tag);
        expectWhole(t, both.last, [EarWeakPointsCopy.listDamaged], tag);
      });

      testWidgets('weekly goal card [$tag] ${scale}x', (t) async {
        damage(WeeklyGoalStore.fileName);
        await show(
          t,
          Scaffold(
            body: SingleChildScrollView(
              child: WeeklyGoalCard(
                storeFactory: (_) => WeeklyGoalStore(directoryProvider: root),
              ),
            ),
          ),
          tag,
          scale,
        );
        final notice = find.byKey(const Key('weekly-goal-file-notice'));
        await pumpUntilTrue(t, () => notice.evaluate().isNotEmpty, 'notice');
        expectWhole(t, notice, [RetentionCopy.goalQuarantined], tag);
      });
    }

    // Everything the stage can have to say at once, at the largest text.
    testWidgets('stage, all notices [$tag] 3.0x: Play works', (t) async {
      final rig = Rig05f();
      damage('v1_practice_progress.v1.json');
      damage(WeeklyGoalStore.fileName);
      File(
        '${dir.path}/${V1LessonCheckStore.fileName}',
      ).writeAsStringSync('{"schemaVersion":3}');
      await show(
        t,
        StageHomeScreen(
          catalog: catalog05f(),
          progressFactory: (_) =>
              V1PracticeProgressStore(directoryProvider: root),
          checksFactory: (_) => V1LessonCheckStore(directoryProvider: root),
          weeklyGoalRecorder: (_) => WeeklyGoalStore(directoryProvider: root),
          weeklyGoalLoader: () async => null,
          controllerFactory: rig.factory,
          seed: 1,
          paidFeaturesAvailable: false,
          setupStore: MemorySetupProfileStore(),
          listeningOffStore: MemoryListeningOffStore(),
          micStatus: () async => PermissionStatus.granted,
        ),
        tag,
        3,
      );
      final loop = find.byType(PracticeLoopScreen, skipOffstage: false);
      await pumpUntilTrue(t, () => loop.evaluate().isNotEmpty, 'the stage');
      t.widget<PracticeLoopScreen>(loop).onSessionFinished!(_finished());
      final notice = find.byKey(const Key('stage-file-notice'));
      final lines = find.descendant(of: notice, matching: find.byType(Text));
      await pumpUntilTrue(t, () => lines.evaluate().length == 4, 'four lines');
      expectWhole(t, notice, [
        ...SettingsCopy.newerVersionLines,
        SettingsCopy.progressQuarantined,
        RetentionCopy.goalQuarantined,
      ], tag);
      await t.ensureVisible(find.byKey(const Key('practice-start')));
      await t.pump();
      await play05f(t);
      expect(rig.controller!.running, isTrue);
      expect(t.takeException(), isNull);
      await dispose05f(t, rig);
    });
  }
}

PracticeSessionFinished _finished() => PracticeSessionFinished(
  lessonId: 'gtr-s1-m02-02',
  course: 'guitar',
  activeDuration: const Duration(seconds: 75),
  heardEvents: 8,
  summary: PracticeRunSummary.of(
    score: PracticeScore.parse('E2 F2 G2 F2 | E2 F2 G2 F2'),
    outcomes: const [],
    bpm: 60,
    openBpm: 50,
    targetBpm: 60,
    completed: true,
    loopUsed: false,
    waitUsed: false,
    criteria: const PassCriteria(minAccuracy: .8),
  ),
);
