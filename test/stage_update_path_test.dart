// OST-072 (B2: "the 1.0.2 updater's transition ... is verified"): a learner
// who already played in the store build 1.0.2 opens the stage-root build.
// The fixture is the on-disk shape 1.0.2 wrote (`v1_practice_progress.v1.json`,
// written by hand below, NOT through today's `toJson`; the store file has not
// changed since 4f399e7, `git diff --stat 4f399e7 origin/main` on it is empty).
// The root is entered the way `lib/main.dart` does it (`OstinatoHome`,
// `alreadyOnboarded: true`); only the stage builder is
// swapped to inject the temp directory and the platform seams.
//
// Finding (reported, NOT tested as a wish): the stage has no guitar lesson
// list. "My path" rows are not buttons (`stage_home_test.dart` olcut1) and the
// "Guitar" row of "Another practice" only closes the layer, so "back to the
// lesson list" is not reachable on the stage today.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/design/app_scope.dart';
import 'package:ostinato/app/first_minutes/first_three_minutes_screen.dart';
import 'package:ostinato/app/onboarding_store.dart';
import 'package:ostinato/app/practice/loop/practice_loop_screen.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';
import 'package:ostinato/app/screens/library_screen.dart';
import 'package:ostinato/app/stage/stage_copy.dart';
import 'package:ostinato/app/stage/stage_home_screen.dart';
import 'package:ostinato/main.dart';
import 'package:permission_handler/permission_handler.dart';

import 'support/localized_widget_ready.dart';
import 'support/ux_05f_rig.dart';

const _recordsFile = 'v1_practice_progress.v1.json';

/// Real (root-zone) time the stores' directory lookup takes. The widget tree
/// runs inside FakeAsync, so this must be a real delay to model a slow disk.
Duration _diskDelay = Duration.zero;

Future<void> _slowDisk() => _diskDelay == Duration.zero
    ? Future<void>.value()
    : Zone.root.run(() => Future<void>.delayed(_diskDelay));

/// The 1.0.2 shape, field by field (see `V1PracticeRecord.toJson` at 4f399e7).
Map<String, Object?> _record102(
  String id, {
  required double heard,
  required double accuracy,
  required int bpm,
}) => {
  'lessonId': id,
  'runs': 3,
  'bestAccuracy': accuracy,
  'bestHeard': heard,
  'bestBpm': bpm,
  'lastRunAt': '2026-10-20T18:30:00.000Z',
  'passedAt': '2026-10-20T18:30:00.000Z',
  'passedBpm': bpm,
  'completedAt': '2026-10-20T18:30:00.000Z',
  'completedBpm': bpm,
  'evidence': 'measured_practice',
};

void main() {
  late final catalog = catalog05f();
  late ContentRepository repo;
  late CueTextResolver cueText;
  late Directory dir;
  late String before;
  late List<String> played;

  setUpAll(() async {
    await prepareRootTranslations();
    repo = await ContentRepository.load();
    cueText = await CueTextResolver.load();
  });

  setUp(() {
    resetAudioCaptureCoordinatorForTest();
    dir = Directory.systemTemp.createTempSync('ost072_update_');
    played = [for (final l in catalog.lessons.take(3)) l.id];
    File('${dir.path}/$_recordsFile').writeAsStringSync(
      '${jsonEncode({
        'schemaVersion': 1,
        'records': [
          for (var i = 0; i < played.length; i++) _record102(played[i], heard: .95 - i * .05, accuracy: .9 - i * .05, bpm: 60 + i * 5),
          // a started, never passed lesson: the null-field shape 1.0.2 wrote
          {'lessonId': catalog.lessons[3].id, 'runs': 1, 'bestAccuracy': .4, 'bestHeard': .5, 'bestBpm': null, 'lastRunAt': '2026-10-21T18:30:00.000Z', 'passedAt': null, 'passedBpm': null, 'completedAt': null, 'completedBpm': null, 'evidence': 'measured_practice'},
        ],
      })}\n',
    );
    before = File('${dir.path}/$_recordsFile').readAsStringSync();
  });

  tearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  int tunerCalls = 0;
  int settingsCalls = 0;

  Widget app(Rig05f rig) {
    tunerCalls = 0;
    settingsCalls = 0;
    return ContentRepositoryScope(
      repo: repo,
      cueText: cueText,
      child: MaterialApp(
        locale: const Locale('tr'),
        supportedLocales: appSupportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        home: OstinatoHome(
          repo: repo,
          cueText: cueText,
          store: InMemoryOnboardingStore(),
          alreadyOnboarded: true,
          stageHomeBuilder: (_) => StageHomeScreen(
            catalog: catalog,
            progressFactory: (_) => V1PracticeProgressStore(
              directoryProvider: () async {
                await _slowDisk();
                return dir;
              },
            ),
            checksFactory: (_) => V1LessonCheckStore(
              directoryProvider: () async {
                await _slowDisk();
                return dir;
              },
            ),
            controllerFactory: rig.factory,
            seed: 1,
            setupStore: MemorySetupProfileStore(),
            micStatus: () async => PermissionStatus.granted,
            tunerOpener: (_) async => tunerCalls++,
            settingsOpener: (_) async => settingsCalls++,
            weeklyGoalLoader: () async => null,
          ),
        ),
      ),
    );
  }

  /// The stores read real files: give them real time (up to ~12 s, longer
  /// than the stage's own 10 s load bound), pumping between, until [until]
  /// shows (or a fixed number of rounds when null).
  Future<void> settle(WidgetTester t, {Finder? until}) async {
    for (var i = 0; i < 120; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await t.pump(const Duration(milliseconds: 100));
      if (until != null && until.evaluate().isNotEmpty) return;
      if (until == null && i >= 5) return;
    }
  }

  Future<void> boot(WidgetTester t, Rig05f rig) async {
    t.view.physicalSize = const Size(420, 1800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(app(rig));
    await waitForLocalizedFixture(
      t,
      languageTag: 'tr',
      anchor: find.byKey(const Key('stage-home')),
      reason: 'stage root',
    );
    for (var i = 0; i < 6; i++) {
      await t.runAsync(() => Future<void>.delayed(Duration.zero));
      await t.pump(const Duration(milliseconds: 100));
    }
    // `stage-home` is the Scaffold and also shows while the stage is still its
    // skeleton (the stores read real files). Wait, in real time, for the
    // loaded stage itself, not for a fixed number of rounds: a slow disk (CI
    // under load) must not decide what the case sees.
    await settle(t, until: find.byKey(const Key('stage-headline')));
    expect(
      find.byKey(const Key('stage-headline')),
      findsOneWidget,
      reason:
          'expected the loaded stage (stage-headline) within ~12 s of real '
          'time; it is still the skeleton or the load-error view',
    );
  }

  /// What `V1CourseState` (the library's pick) says for the fixture, parsed
  /// with the production record parser but read synchronously from disk.
  V1CourseLesson expectedNext() {
    final decoded =
        jsonDecode(File('${dir.path}/$_recordsFile').readAsStringSync())
            as Map<String, dynamic>;
    final records = <String, V1PracticeRecord>{
      for (final item in decoded['records'] as List<dynamic>)
        (item as Map<String, dynamic>)['lessonId'] as String:
            V1PracticeRecord.fromFormat1(item),
    };
    final next = V1CourseState(catalog, records, const {}).next;
    expect(next, isNotNull);
    return next!;
  }

  // The stage shows a skeleton until the stores have read their files. A slow
  // disk must not change what the tests see: every case runs with a fast and
  // with a slow (real-time) directory lookup.
  for (final delay in const [Duration.zero, Duration(milliseconds: 400)]) {
    group('disk read ${delay.inMilliseconds} ms', () {
      setUp(() => _diskDelay = delay);
      tearDown(() => _diskDelay = Duration.zero);

      testWidgets('the updater lands on the stage: no welcome, no library, no '
          'first-three-minutes', (t) async {
        final rig = Rig05f();
        await boot(t, rig);
        expect(find.byKey(const Key('stage-home')), findsOneWidget);
        expect(find.byType(StageHomeScreen), findsOneWidget);
        expect(find.byType(LibraryScreen), findsNothing);
        expect(find.byType(FirstThreeMinutesScreen), findsNothing);
        expect(t.takeException(), isNull);
        await t.pump(const Duration(seconds: 11)); // the bounded load's timer
        await dispose05f(t, rig);
      });

      testWidgets('"Continue" names the lesson the 1.0.2 progress points at: '
          'V1CourseState.next when it is a measured lesson, else the first open '
          'measured one not done (the stage rule)', (t) async {
        final rig = Rig05f();
        await boot(t, rig);
        final next = expectedNext();
        expect(
          next.id,
          isNot(catalog.lessons.first.id),
          reason: 'the fixture must move the learner past the first lesson',
        );
        final shown = t
            .widget<PracticeLoopScreen>(find.byType(PracticeLoopScreen))
            .lesson
            .id;
        final shownLesson = catalog.lesson(shown)!;
        expect(
          shown == next.id ||
              next.availability != V1LessonAvailability.measured,
          isTrue,
          reason:
              'shown $shown, next ${next.id}: the stage may only skip a next '
              'lesson that is not measured',
        );
        expect(shownLesson.availability, V1LessonAvailability.measured);
        expect(played, isNot(contains(shown)), reason: 'not a done lesson');
        expect(shown, isNot(catalog.lessons.first.id));
        final unit = catalog.unitOf(shown);
        expect(
          t.widget<Text>(find.byKey(const Key('stage-headline'))).data,
          StageCopy.continueLine.$2
              .replaceAll('{v0}', '${unit.level}')
              .replaceAll('{v1}', '${unit.module}'),
        );
        await dispose05f(t, rig);
      });

      testWidgets('the 1.0.2 progress is read, kept byte for byte and shown in '
          '"My path"', (t) async {
        final rig = Rig05f();
        await boot(t, rig);
        await t.tap(find.byKey(const Key('stage-handle-path')));
        await settle(
          t,
          until: find.byKey(
            Key('stage-history-heard-${played.first}'),
            skipOffstage: false,
          ),
        );
        for (var i = 0; i < played.length; i++) {
          final id = played[i];
          expect(
            t
                .widget<Text>(
                  find.byKey(
                    Key('stage-history-heard-$id'),
                    skipOffstage: false,
                  ),
                )
                .data,
            '${((.95 - i * .05) * 100).round()}%',
            reason: id,
          );
          expect(
            find.byKey(Key('stage-history-row-$id'), skipOffstage: false),
            findsOneWidget,
            reason: id,
          );
        }
        expect(
          File('${dir.path}/$_recordsFile').readAsStringSync(),
          before,
          reason: 'opening the stage must not rewrite or delete progress',
        );
        await dispose05f(t, rig);
      });

      testWidgets('the tool shelf (metronome) and the tuner entry work for the '
          'updater', (t) async {
        final rig = Rig05f();
        await boot(t, rig);
        await t.tap(find.byKey(const Key('stage-shelf-toggle')));
        await settle(t);
        expect(find.byKey(const Key('stage-pin-metronome')), findsOneWidget);
        await t.tap(find.byKey(const Key('stage-shelf-toggle')));
        await settle(t);
        await t.tap(find.byKey(const Key('stage-handle-other')));
        await settle(t);
        await t.tap(find.byKey(const Key('stage-tuner-entry')));
        await settle(t);
        expect(tunerCalls, 1);
        await dispose05f(t, rig);
      });

      testWidgets('"Setup" opens the device layer and its Settings exit', (
        t,
      ) async {
        final rig = Rig05f();
        await boot(t, rig);
        await t.tap(find.byKey(const Key('stage-handle-setup')));
        await settle(t);
        expect(find.byKey(const Key('stage-device-layer')), findsOneWidget);
        await t.tap(find.text(StageCopy.settings.$2));
        await settle(t);
        expect(settingsCalls, 1);
        // The stage reads its files again on the way back (O2-072).
        await t.pump(stageLoadTimeout);
        await dispose05f(t, rig);
      });
    });
  }
}
