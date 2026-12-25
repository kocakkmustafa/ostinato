// O2-087-T1: the stage home tells the learner about a newer app's progress
// file and about a damaged one, with the course list's own sentences.
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/account_connection.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/course_access.dart';
import 'package:ostinato/app/design/ostinato_theme.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';
import 'package:ostinato/app/screens/settings_copy.dart';
import 'package:ostinato/app/stage/device_layer.dart';
import 'package:ostinato/app/stage/listening_off_store.dart';
import 'package:ostinato/app/stage/stage_home_screen.dart';
import 'package:ostinato/app/ui_copy.dart';
import 'package:permission_handler/permission_handler.dart';

import 'support/localized_widget_ready.dart';
import 'support/pump_until.dart';
import 'support/ux_05f_rig.dart';

const _progressFile = 'v1_practice_progress.v1.json';
const _newer = '{"schemaVersion":3,"records":"new shape"}';
final _notice = find.byKey(const Key('stage-file-notice'));
final _play = find.byKey(const Key('practice-start'));

void main() {
  late Directory dir;
  late V1CourseCatalog catalog;
  late Rig05f rig;
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await prepareRootTranslations();
    catalog = catalog05f();
  });
  setUp(() {
    dir = Directory.systemTemp.createTempSync('o2087t1_stage');
    rig = Rig05f();
    V1ProgressQuarantineNotice.resetForTest();
    V1ProgressNewerSchemaNotice.resetForTest();
  });
  tearDown(() => dir.deleteSync(recursive: true));

  Directory account(String? id) =>
      Directory('${dir.path}/${id ?? 'local'}')..createSync();
  File file(String name, {String? id}) => File('${account(id).path}/$name');

  Widget app({
    String tag = 'en',
    double scale = 1,
    ValueNotifier<String?>? user,
    Future<void> Function(BuildContext)? settings,
    Future<bool> Function()? paidCheck,
    V1CourseCatalog? lessons,
  }) {
    final stage = StageHomeScreen(
      catalog: lessons ?? catalog,
      progressFactory: (id) => V1PracticeProgressStore(
        directoryProvider: () async => account(id),
        now: () => DateTime.utc(2026, 12, 22),
      ),
      checksFactory: (id) => V1LessonCheckStore(
        directoryProvider: () async => account(id),
        now: () => DateTime.utc(2026, 12, 22),
      ),
      controllerFactory: rig.factory,
      seed: 1,
      paidFeaturesAvailable: paidCheck != null,
      paidAccessCheck: paidCheck,
      setupStore: MemorySetupProfileStore(),
      listeningOffStore: MemoryListeningOffStore(),
      micStatus: () async => PermissionStatus.granted,
      weeklyGoalLoader: () async => null,
      settingsOpener: settings,
    );
    return MaterialApp(
      theme: ostinatoTheme(),
      locale: localeForLanguageTag(tag),
      supportedLocales: appSupportedLocales,
      localizationsDelegates: appLocalizationsDelegates,
      builder: (c, child) => MediaQuery(
        data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: user == null
          ? stage
          : ValueListenableBuilder(
              valueListenable: user,
              builder: (_, id, _) => AccountScope(
                currentUserId: id,
                connection: null,
                child: stage,
              ),
            ),
    );
  }

  Future<void> open(
    WidgetTester t,
    Widget w, {
    String tag = 'en',
    Size size = const Size(390, 844),
  }) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(w);
    await waitForLocalizedFixture(
      t,
      languageTag: tag,
      anchor: find.byType(StageHomeScreen),
      reason: tag,
    );
    await pumpUntilTrue(
      t,
      () => find
          .byKey(const Key('practice-start'), skipOffstage: false)
          .evaluate()
          .isNotEmpty,
      'the practice screen is on the stage',
    );
  }

  void expectLines(List<UiCopy> lines) {
    expect(
      [
        for (final e
            in find
                .descendant(of: _notice, matching: find.byType(Text))
                .evaluate())
          (e.widget as Text).data,
      ],
      [for (final l in lines) l.$1],
    );
  }

  for (final name in [_progressFile, V1LessonCheckStore.fileName]) {
    testWidgets('$name newer: says so and to update, bytes stay', (t) async {
      file(name).writeAsStringSync(_newer);
      await open(t, app());
      expectLines(SettingsCopy.newerVersionLines);
      expect(file(name).readAsStringSync(), _newer);
      expect(t.takeException(), isNull);
      await dispose05f(t, rig);
    });

    testWidgets('$name damaged: says so, bytes set aside', (t) async {
      file(name).writeAsStringSync('{ half');
      await open(t, app());
      expectLines([SettingsCopy.progressQuarantined]);
      expect(
        file(
          'device_only/damaged/local/$name.corrupt-2026-12-22',
        ).readAsStringSync(),
        '{ half',
      );
      await dispose05f(t, rig);
    });
  }

  testWidgets('one of each: both, the newer version first', (t) async {
    file(_progressFile).writeAsStringSync('{');
    file(V1LessonCheckStore.fileName).writeAsStringSync(_newer);
    await open(t, app());
    expectLines([
      ...SettingsCopy.newerVersionLines,
      SettingsCopy.progressQuarantined,
    ]);
    await dispose05f(t, rig);
  });

  testWidgets('missing file: no notice', (t) async {
    await open(t, app());
    expect(_notice, findsNothing);
    await dispose05f(t, rig);
  });

  testWidgets('good file: no notice', (t) async {
    file(_progressFile).writeAsStringSync('{"schemaVersion":1,"records":[]}');
    await open(t, app());
    expect(_notice, findsNothing);
    await dispose05f(t, rig);
  });

  Future<void> reread(WidgetTester t, String what, bool shown) =>
      pumpUntilTrue(t, () => _notice.evaluate().isNotEmpty == shown, what);

  testWidgets('damaged: goes when a run starts and stays away', (t) async {
    file(_progressFile).writeAsStringSync('{');
    await open(t, app());
    expect(_notice, findsOneWidget);
    await play05f(t);
    expect(rig.controller!.running, isTrue);
    expect(_notice, findsNothing);
    await t.binding.handlePopRoute();
    await t.pump();
    await t.pump();
    expect(_notice, findsNothing);
    await dispose05f(t, rig);
  });

  testWidgets('newer: hidden in a run, back after it (still not saving)', (
    t,
  ) async {
    file(_progressFile).writeAsStringSync(_newer);
    await open(t, app());
    await play05f(t);
    expect(_notice, findsNothing);
    await t.binding.handlePopRoute();
    await t.pump();
    await t.pump();
    expectLines(SettingsCopy.newerVersionLines);
    await dispose05f(t, rig);
  });

  testWidgets('progress reset in Settings: the newer notice goes', (t) async {
    file(_progressFile).writeAsStringSync(_newer);
    await open(t, app(settings: (_) async => file(_progressFile).deleteSync()));
    expect(_notice, findsOneWidget);
    await t.tap(find.byKey(const Key('stage-handle-setup')));
    await t.pump();
    final layer = t.widget<DeviceLayer>(find.byType(DeviceLayer));
    layer.openSettings();
    await reread(t, 'the notice goes', false);
    await dispose05f(t, rig);
  });

  testWidgets('damaged while the app is open: My path finds it, stage tells', (
    t,
  ) async {
    await open(t, app());
    expect(_notice, findsNothing);
    file(_progressFile).writeAsStringSync('{');
    await t.tap(find.byKey(const Key('stage-handle-path')));
    await reread(t, 'the notice comes', true);
    expectLines([SettingsCopy.progressQuarantined]);
    await dispose05f(t, rig);
  });

  for (final (name, bytes) in [('damaged', '{'), ('newer', _newer)]) {
    testWidgets('$name file of one account is not told to another', (t) async {
      final user = ValueNotifier<String?>(null);
      addTearDown(user.dispose);
      file(_progressFile).writeAsStringSync(bytes);
      account('u1');
      await open(t, app(user: user));
      expect(_notice, findsOneWidget);
      // The first account's file is read once more and nobody takes the event.
      file(_progressFile).writeAsStringSync(bytes);
      await pumpUntilEvent(
        t,
        V1PracticeProgressStore(
          directoryProvider: () async => account(null),
        ).load(),
        'the read',
      );
      user.value = 'u1';
      await t.pump();
      expect(_notice, findsNothing);
      await pumpUntilTrue(
        t,
        () => _play.evaluate().isNotEmpty,
        'the stage of the second account',
      );
      expect(_notice, findsNothing);
      // Back to the first account: its own notice is still told.
      user.value = null;
      await t.pump();
      await pumpUntilTrue(t, () => _play.evaluate().isNotEmpty, 'the first');
      expect(_notice, findsOneWidget);
      await dispose05f(t, rig);
    });
  }

  testWidgets('account left while the membership is asked: told on return', (
    t,
  ) async {
    final user = ValueNotifier<String?>(null);
    addTearDown(user.dispose);
    account('u1');
    file(_progressFile).writeAsStringSync('{');
    var asked = 0;
    final answer = Completer<bool>();
    final paid = V1CourseCatalog([
      for (final l in catalog.lessons)
        if (l.availability == V1LessonAvailability.measured &&
            !isFreeV1Lesson(l.id, paidFeaturesAvailable: true))
          l.lesson,
    ]);
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      app(
        user: user,
        lessons: paid,
        paidCheck: () => asked++ == 0 ? answer.future : Future.value(true),
      ),
    );
    await pumpUntilTrue(t, () => asked == 1, 'the membership is asked');
    expect(
      file(
        'device_only/damaged/local/$_progressFile.corrupt-2026-12-22',
      ).existsSync(),
      isTrue,
    );
    user.value = 'u1';
    await t.pump();
    answer.complete(true);
    await pumpUntilTrue(t, () => _play.evaluate().isNotEmpty, 'the second');
    expect(_notice, findsNothing);
    user.value = null;
    await t.pump();
    await pumpUntilTrue(t, () => _play.evaluate().isNotEmpty, 'the first');
    expectLines([SettingsCopy.progressQuarantined]);
    await dispose05f(t, rig);
  });

  testWidgets('told on the stage: the course list does not say it again', (
    t,
  ) async {
    file(_progressFile).writeAsStringSync('{');
    await open(t, app());
    expect(_notice, findsOneWidget);
    expect(V1ProgressQuarantineNotice.takePending(), isFalse);
    await dispose05f(t, rig);
  });

  testWidgets('screen reader: all lines in one live region', (t) async {
    final semantics = t.ensureSemantics();
    file(_progressFile).writeAsStringSync(_newer);
    await open(t, app());
    final node = t.getSemantics(_notice);
    expect(node.flagsCollection.isLiveRegion, isTrue);
    expect(
      node.label,
      SettingsCopy.newerVersionLines.map((l) => l.$1).join('\n'),
    );
    semantics.dispose();
    await dispose05f(t, rig);
  });

  testWidgets('390x844, normal text: Play stays on screen under it', (t) async {
    file(_progressFile).writeAsStringSync(_newer);
    await open(t, app());
    expect(_play.hitTestable(), findsOneWidget);
    expect(t.getBottomLeft(_notice).dy, lessThan(t.getTopLeft(_play).dy));
    await dispose05f(t, rig);
  });

  // Newer and damaged together: the longest text the stage can show.
  for (final tag in supportedLanguageTags) {
    for (final scale in [1.0, 2.0, 3.0]) {
      testWidgets('360x640 [$tag] ${scale}x: whole text, Play works', (
        t,
      ) async {
        file(_progressFile).writeAsStringSync('{');
        file(V1LessonCheckStore.fileName).writeAsStringSync(_newer);
        await open(
          t,
          app(tag: tag, scale: scale),
          tag: tag,
          size: const Size(360, 640),
        );
        final context = t.element(_notice);
        for (final line in [
          ...SettingsCopy.newerVersionLines,
          SettingsCopy.progressQuarantined,
        ]) {
          final text = uiText(context, line);
          if (tag != 'en') expect(text, isNot(line.$1));
          final shown = find.descendant(of: _notice, matching: find.text(text));
          expect(shown, findsOneWidget);
          final box = t.getRect(shown);
          expect(box.left, greaterThanOrEqualTo(0));
          expect(box.right, lessThanOrEqualTo(360));
        }
        await t.ensureVisible(_play);
        await t.pump();
        await play05f(t);
        expect(rig.controller!.running, isTrue);
        expect(t.takeException(), isNull);
        await dispose05f(t, rig);
      });
    }
  }
}
