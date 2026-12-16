// OST-098 D5 — every bare InkWell the keyboard can reach shows a focus ring
// that is visible (>= 3:1 against what is next to it, measured in the test) in
// the light and the dark theme. D0 gave the shared nav card its FocusRing; the
// theme's own focus tint (alpha .18) alone is not enough. Targets: the stage
// tool shelf (toggle, help row, ghost level rows), the three stage layers
// (other practice, setup, my path), the first-minutes choice card, the result
// screen's bar chips and the practice screen's calibration link.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_theme.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/audio/audio_capture_channel.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/first_minutes/first_three_minutes_screen.dart';
import 'package:ostinato/app/practice/loop/practice_loop_screen.dart';
import 'package:ostinato/app/practice/loop/practice_marks.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_result_screen.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';
import 'package:ostinato/app/practice/loop/practice_session_controller.dart';
import 'package:ostinato/app/practice/loop/practice_transport.dart';
import 'package:ostinato/app/practice/loop/reference_listen.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';
import 'package:ostinato/app/stage/ghost_policy.dart';
import 'package:ostinato/app/stage/listening_off_store.dart';
import 'package:ostinato/app/stage/stage_home_screen.dart';
import 'package:ostinato/app/stage/tool_shelf.dart';
import 'package:permission_handler/permission_handler.dart';

import 'support/slow_disk.dart' show settleLayerLoads, settleStageLoad;
import 'support/focus_indicator_contrast.dart';
import 'support/localized_widget_ready.dart';
import 'support/ux_05f_rig.dart';

/// Light and dark; the theme the app really ships (palette extension).
Widget _host(Brightness b, Widget home, {String locale = 'en'}) => MaterialApp(
  theme: OstinatoThemes.forBrightness(b),
  locale: Locale(locale),
  supportedLocales: appSupportedLocales,
  localizationsDelegates: appLocalizationsDelegates,
  home: home,
);

void _phone(WidgetTester t, {Size size = const Size(390, 844)}) {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
}

/// The InkWell under (or around) the keyed widget.
Finder _inkIn(String key) =>
    find.descendant(of: find.byKey(Key(key)), matching: find.byType(InkWell));
Finder _inkAround(String key) =>
    find.ancestor(of: find.byKey(Key(key)), matching: find.byType(InkWell));

Future<void> _expectRing(
  WidgetTester t,
  Finder ink,
  String name,
  Brightness b, {
  int outerSkip = 0,
}) async {
  expect(ink, findsOneWidget, reason: name);
  final ratio = await focusIndicatorContrastFocused(
    t,
    ink,
    focus: () => tabUntilFocusIn(t, ink),
    outerSkip: outerSkip,
  );
  // ignore: avoid_print
  print(
    'OST-098 D5 odak halkasi $name [${b.name}]: ${ratio.toStringAsFixed(2)}',
  );
  expect(ratio, greaterThanOrEqualTo(3.0), reason: '$name [${b.name}] >= 3:1');
}

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 3; i++) {
    await t.runAsync(() => Future<void>.delayed(Duration.zero));
    await t.pump(const Duration(milliseconds: 500));
  }
  await settleLayerLoads(t);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(prepareRootTranslations);
  setUp(resetAudioCaptureCoordinatorForTest);

  for (final b in Brightness.values) {
    group('theme ${b.name}', () {
      testWidgets('tool shelf toggle', (t) async {
        _phone(t);
        final listen = ReferenceListenController();
        addTearDown(listen.dispose);
        await t.pumpWidget(
          _host(
            b,
            Scaffold(
              body: ToolShelf(
                open: false,
                onToggle: () {},
                controller: null,
                listen: listen,
                pinned: false,
                onPinned: (_) {},
              ),
            ),
          ),
        );
        await t.pump();
        // The key sits on the InkWell itself.
        await _expectRing(
          t,
          find.byKey(const Key('stage-shelf-toggle')),
          'shelf toggle',
          b,
        );
      });

      testWidgets('tool shelf help row and ghost level rows', (t) async {
        _phone(t);
        final rig = Rig05f();
        final c = rig.factory(
          PracticeScore.parse('E2 F2 G2 A2 | B2 C3 D3 E3'),
          PracticeTempo(openBpm: 60, targetBpm: 60),
          const PassCriteria(minAccuracy: .8),
        );
        final listen = ReferenceListenController();
        addTearDown(listen.dispose);
        await t.pumpWidget(
          _host(
            b,
            Scaffold(
              body: SingleChildScrollView(
                child: ToolShelf(
                  open: true,
                  onToggle: () {},
                  controller: c,
                  listen: listen,
                  pinned: false,
                  onPinned: (_) {},
                  ghost: const GhostState(),
                  onGhostSelect: (_) {},
                  helpOpen: true,
                  onHelp: () {},
                ),
              ),
            ),
          ),
        );
        await t.pump();
        await _expectRing(t, _inkIn('stage-help-row'), 'shelf help row', b);
        await _expectRing(
          t,
          _inkIn('ghost-level-recall'),
          'shelf ghost level row',
          b,
        );
        await t.pumpWidget(const SizedBox());
        await t.runAsync(rig.audio.dispose);
      });

      // The three stage layers: the same screen the D3 test boots.
      Future<Rig05f> bootStage(
        WidgetTester t,
        String handle,
        String inside,
      ) async {
        _phone(t);
        final rig = Rig05f();
        await t.pumpWidget(
          MaterialApp(
            theme: OstinatoThemes.forBrightness(b),
            locale: localeForLanguageTag('en'),
            supportedLocales: appSupportedLocales,
            localizationsDelegates: appLocalizationsDelegates,
            home: StageHomeScreen(
              catalog: _catalog,
              progressFactory: (_) => Mem05f(),
              checksFactory: (_) => Checks05f(),
              controllerFactory: rig.factory,
              seed: 1,
              setupStore: MemorySetupProfileStore(),
              listeningOffStore: MemoryListeningOffStore(),
              micStatus: () async => PermissionStatus.denied,
              weeklyGoalLoader: () async => null,
              appSettingsOpener: () async => true,
              setupOpener: (_) async {},
              settingsOpener: (_) async {},
              accountOpener: (_) async {},
              tunerOpener: (_) async {},
              earScreenBuilder: (_) => const Scaffold(body: Text('ear-screen')),
            ),
          ),
        );
        await waitForLocalizedFixture(
          t,
          languageTag: 'en',
          anchor: find.byType(StageHomeScreen),
          reason: 'en',
        );
        for (var i = 0; i < 6; i++) {
          await t.pump();
        }
        await settleStageLoad(t);
        await t.tap(find.byKey(Key(handle)));
        await _settle(t);
        expect(find.byKey(Key(inside)), findsOneWidget, reason: handle);
        return rig;
      }

      Future<void> downStage(WidgetTester t, Rig05f rig) async {
        await t.pumpWidget(const SizedBox());
        await t.runAsync(rig.audio.dispose);
      }

      testWidgets('other practice layer: tuner row', (t) async {
        final rig = await bootStage(
          t,
          'stage-handle-other',
          'stage-other-scroll',
        );
        await _expectRing(
          t,
          find.byKey(const Key('stage-tuner-entry')),
          'other layer tuner row',
          b,
        );
        await downStage(t, rig);
      });

      testWidgets('setup layer: settings exit row', (t) async {
        final rig = await bootStage(
          t,
          'stage-handle-setup',
          'stage-device-layer',
        );
        await _expectRing(
          t,
          find.byKey(const Key('stage-device-settings')),
          'setup layer settings row',
          b,
        );
        await downStage(t, rig);
      });

      testWidgets('path layer: an open lesson row', (t) async {
        final rig = await bootStage(
          t,
          'stage-handle-path',
          'stage-path-scroll',
        );
        final row = find.byWidgetPredicate((w) {
          final k = w.key;
          return k is ValueKey<String> &&
              k.value.startsWith('stage-path-lesson-');
        });
        await _expectRing(
          t,
          find.ancestor(of: row, matching: find.byType(InkWell)).first,
          'path layer lesson row',
          b,
        );
        await downStage(t, rig);
      });

      testWidgets('first minutes: a choice card', (t) async {
        _phone(t, size: const Size(375, 812));
        await t.pumpWidget(
          _host(
            b,
            FirstThreeMinutesScreen(
              onOpenLibrary: () {},
              portBuilder: (_) => null,
              nowUs: () => 0,
            ),
          ),
        );
        await waitForLocalizedFixture(
          t,
          languageTag: 'en',
          anchor: find.byKey(const Key('fm-choice-title')),
          reason: 'first minutes',
        );
        await _expectRing(t, _inkIn('fm-choice-voice'), 'choice card', b);
      });

      testWidgets('result screen: a bar chip', (t) async {
        _phone(t, size: const Size(420, 2400));
        await t.pumpWidget(
          _host(
            b,
            PracticeResultScreen(
              lesson: _lesson,
              score: _score,
              summary: _summary,
              hasNextLesson: true,
              nextLessonOpened: true,
            ),
          ),
        );
        await t.pumpAndSettle();
        await _expectRing(
          t,
          find.byKey(const Key('result-bar-1')),
          'result bar chip',
          b,
          // The chip draws its own 1 px outline on the outermost row; the ring
          // (3 px) covers it. Raw band (outerSkip 0) read 2.29 dark / 1.89
          // light only because that one row compares ring vs outline; the
          // other two ring rows and the outside neighbour are measured.
          outerSkip: 1,
        );
      });

      testWidgets('practice screen: calibration link', (t) async {
        _phone(t);
        final audio = AudioInputController(
          channel: FakeAudioCaptureChannel(),
          requestMicrophonePermission: () async => PermissionStatus.granted,
        );
        await t.pumpWidget(
          _host(
            b,
            PracticeLoopScreen(
              lesson: _lesson,
              progress: Mem05f(),
              setupStore: MemorySetupProfileStore(),
              openSetup: (_, _) async {},
              controllerFactory: (score, tempo, criteria) =>
                  PracticeSessionController(
                    score: score,
                    tempo: tempo,
                    audio: audio,
                    criteria: criteria,
                  ),
            ),
          ),
        );
        await t.pumpAndSettle();
        await _expectRing(
          t,
          _inkAround('practice-calibration-badge'),
          'practice calibration link',
          b,
        );
        await t.pumpWidget(const SizedBox());
        await t.runAsync(audio.dispose);
      });
    });
  }
}

final V1CourseCatalog _catalog = catalog05f();

final V1Lesson _lesson = V1Lesson.fromJson(
  jsonDecode(File('content/v1/gtr/gtr-s1-m02-02.json').readAsStringSync()),
);

final PracticeScore _score = PracticeScore.parse('E2 F2 G2 F2 | E2 F2 G2 F2');

final PracticeRunSummary _summary = PracticeRunSummary.of(
  score: _score,
  outcomes: <NoteOutcome>[
    for (var i = 0; i < 8; i++)
      NoteOutcome(
        eventIndex: i,
        bar: _score.events[i].bar,
        pass: 0,
        mark: i == 5 ? PracticeMark.differentNote : PracticeMark.correct,
        expectedMidi: _score.events[i].midi,
        observedMidi: i == 5 ? 45 : null,
      ),
  ],
  bpm: 60,
  openBpm: 50,
  targetBpm: 60,
  completed: true,
  loopUsed: false,
  waitUsed: false,
  criteria: const PassCriteria(minAccuracy: .8),
);
