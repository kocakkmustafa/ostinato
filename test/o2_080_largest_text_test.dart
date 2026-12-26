// O2-080, O2-072 and O2-059 (return from the device desk): the largest text size of
// the iPhone, 53/17 of the normal one. Seen on the phone and by no test: the
// back button without its arrow, "System" cut in half, words broken inside in
// the Setup sheet, a button word outside its button, and a lesson text with a
// sixth of the screen. The matrices (`a11y_overflow_scale_*`) measure the same
// faults on the screens they build; here are the shared button, the stage with
// its sheets and the practice screens no matrix builds, there also at Android's
// largest size. Shipped fonts, all 14 languages, 320 and 360 wide. Arabic and Hindi letters are stand-ins: their
// heights are measured, their words are not.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_theme.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/audio/audio_capture_channel.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/design/ostinato_theme.dart';
import 'package:ostinato/app/design/text_row.dart';
import 'package:ostinato/app/design/widgets.dart';
import 'package:ostinato/app/practice/camera/mirror_camera.dart';
import 'package:ostinato/app/practice/camera/mirror_hold_screen.dart';
import 'package:ostinato/app/practice/loop/practice_loop_chrome.dart';
import 'package:ostinato/app/practice/loop/practice_loop_frame.dart';
import 'package:ostinato/app/practice/loop/practice_loop_screen.dart';
import 'package:ostinato/app/practice/loop/practice_marks.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_result_screen.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_lesson_reader_screen.dart';
import 'package:ostinato/app/practice/loop/v1_practice_list_screen.dart';
import 'package:ostinato/app/practice/setup/audio_environment.dart';
import 'package:ostinato/app/practice/setup/mic_health_screen.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';
import 'package:ostinato/app/practice/setup/setup_wizard_screen.dart';
import 'package:ostinato/app/stage/listening_off_store.dart';
import 'package:ostinato/app/stage/stage_home_screen.dart';
import 'package:ostinato/app/tuner/tuner_controller.dart';
import 'package:ostinato/app/tuner/tuner_screen.dart';
import 'package:ostinato/app/voice/voice_parts_screen.dart';
import 'package:ostinato_posture/ostinato_posture.dart';
import 'package:permission_handler/permission_handler.dart';

import 'support/largest_text.dart';
import 'support/localized_widget_ready.dart';
import 'support/overflow_rig.dart';
import 'support/pump_until.dart';
import 'support/ux_05f_rig.dart';
import 'support/voice_screen_rig.dart';

const _iosLargest = TextScaler.linear(iosLargestText);

const _cases = <(TextScaler, double)>[
  (_iosLargest, 320),
  (_iosLargest, 360),
  (AndroidLargestText(), 360),
];

/// The narrowest iPhone (display zoom), the narrowest Android and the phone the
/// desk looked at.
const _phones = <Size>[Size(320, 693), Size(360, 780), Size(440, 956)];

final class _Mirror implements MirrorCamera {
  @override
  Future<SurfaceState?> open() async => null;
  @override
  Widget preview() => const SizedBox(height: 40);
  @override
  Future<void> close() async {}
}

final class _Probe extends AudioEnvironmentProbe {
  const _Probe();
  @override
  Future<AudioEnvironment> read() async => AudioEnvironment.unknown;
}

const _smallAndroid = Size(360, 640);

/// The stage as the app shows it, with the safe areas of an iPhone.
Future<Rig05f> _stage(
  WidgetTester t, {
  required String tag,
  required Size size,
  required V1CourseCatalog catalog,
  PermissionStatus mic = PermissionStatus.granted,
  TextScaler scale = _iosLargest,
}) async {
  final rig = Rig05f(permission: mic);
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = size;
  t.view.padding = const FakeViewPadding(top: 62, bottom: 34);
  addTearDown(t.view.reset);
  await t.pumpWidget(
    MaterialApp(
      theme: OstinatoThemes.light,
      locale: localeForLanguageTag(tag),
      supportedLocales: appSupportedLocales,
      localizationsDelegates: appLocalizationsDelegates,
      builder: (c, child) => MediaQuery(
        data: MediaQuery.of(c).copyWith(textScaler: scale),
        child: Builder(builder: (c) => ostinatoAppBuilder(c, child)),
      ),
      home: StageHomeScreen(
        catalog: catalog,
        progressFactory: (_) => Mem05f(),
        checksFactory: (_) => Checks05f(),
        controllerFactory: rig.factory,
        seed: 1,
        setupStore: MemorySetupProfileStore(),
        listeningOffStore: MemoryListeningOffStore(),
        micStatus: () async => mic,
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
    languageTag: tag,
    anchor: find.byKey(const Key('stage-home')),
    reason: tag,
  );
  for (var i = 0; i < 6; i++) {
    await t.pump();
  }
  return rig;
}

Future<void> _drop(WidgetTester t, Rig05f rig) async {
  await t.pumpWidget(const SizedBox());
  await t.runAsync(rig.audio.dispose);
}

/// The part of the screen in which the exercise is read.
Rect _exercise(WidgetTester t) {
  final slot = find.byKey(const Key('stage-practice-slot'));
  final lesson = t
      .widget<PracticeLoopScreen>(find.byType(PracticeLoopScreen))
      .lesson;
  final task = find.descendant(
    of: slot,
    matching: find.text(
      lesson.practice.task.of(t.element(slot)),
      skipOffstage: false,
    ),
    skipOffstage: false,
  );
  final body = find.ancestor(of: task, matching: find.byType(Scrollable)).first;
  return t
      .getRect(body)
      .intersect(
        const EdgeInsets.only(
          top: 62,
          bottom: 34,
        ).deflateRect(Offset.zero & t.view.physicalSize),
      );
}

void main() {
  late V1CourseCatalog catalog;
  late ContentRepository repo;
  late CueTextResolver cue;

  setUpAll(() async {
    await loadRealFonts();
    await prepareRootTranslations();
    catalog = catalog05f();
    repo = await ContentRepository.load();
    cue = await CueTextResolver.load();
  });
  setUp(resetAudioCaptureCoordinatorForTest);

  test('all 14 languages are looked at', () {
    expect(supportedLanguageTags, hasLength(14));
    expect(overflowLanguages.toSet(), supportedLanguageTags.toSet());
  });

  group('the shared button with a sign', () {
    for (final sign in ['‹', '›', '⚙', '✕']) {
      testWidgets('"$sign" is whole and never smaller than at normal size', (
        t,
      ) async {
        final heights = <double>[];
        for (final scale in [1.0, 2.0, iosLargestText]) {
          await t.pumpWidget(
            MaterialApp(
              theme: OstinatoThemes.light,
              home: MediaQuery(
                data: MediaQueryData(textScaler: TextScaler.linear(scale)),
                child: Scaffold(
                  body: Center(
                    child: GlassIconButton(
                      icon: sign,
                      semanticLabel: 'Back',
                      onTap: () {},
                    ),
                  ),
                ),
              ),
            ),
          );
          final button = find.byType(GlassIconButton);
          expect(cutParagraphs(t, button), isEmpty, reason: '$scale');
          final box = shownParagraphs(t, button).single;
          final drawn = MatrixUtils.transformRect(
            box.getTransformTo(null),
            Offset.zero & box.size,
          );
          final edge = t.getRect(button);
          expect(drawn.top, greaterThanOrEqualTo(edge.top - 0.01));
          expect(drawn.bottom, lessThanOrEqualTo(edge.bottom + 0.01));
          expect(drawn.left, greaterThanOrEqualTo(edge.left - 0.01));
          expect(drawn.right, lessThanOrEqualTo(edge.right + 0.01));
          heights.add(drawn.height);
        }
        expect(heights[1], greaterThan(heights[0]));
        expect(heights[2], greaterThanOrEqualTo(heights[1] - 0.01));
      });
    }
  });

  group('a text with something beside it', () {
    Future<void> show(WidgetTester t, double scale, Widget child) =>
        t.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(scale)),
              child: Scaffold(body: child),
            ),
          ),
        );
    const sign = Key('sign'), text = Key('text'), end = Key('end');

    testWidgets('TextRow is a row, and a column from twice the size on', (
      t,
    ) async {
      const row = TextRow(
        children: [
          SizedBox(key: sign, width: 48, height: 48),
          SizedBox(width: 12),
          Expanded(child: Text('word', key: text)),
          SizedBox(key: end, width: 48, height: 48, child: Placeholder()),
        ],
      );
      await show(t, 1.9, row);
      expect(t.getTopLeft(find.byKey(text)).dx, 60);
      expect(t.getTopLeft(find.byKey(end)).dx, greaterThan(60));
      await show(t, 2, row);
      expect(t.getTopLeft(find.byKey(text)).dx, 0);
      // The sign's box became a gap above the words.
      expect(t.getTopLeft(find.byKey(text)).dy, greaterThanOrEqualTo(48));
      expect(
        t.getTopLeft(find.byKey(end)).dy,
        greaterThanOrEqualTo(t.getBottomLeft(find.byKey(text)).dy),
      );
    });

    testWidgets('textTile: words at the end go below from 1.3x on, a sign '
        'from twice the size on', (t) async {
      Widget tile({required bool words}) => Builder(
        builder: (context) => textTile(
          context,
          leading: const Icon(Icons.lock, key: sign),
          title: const Text('title', key: text),
          subtitle: const Text('subtitle'),
          trailing: const Text('end', key: end),
          wordsAtEnd: words,
        ),
      );
      for (final (scale, words, signAbove, endBelow) in [
        (1.0, true, false, false),
        (1.6, false, false, false),
        (1.6, true, false, true),
        (iosLargestText, false, true, true),
      ]) {
        await show(t, scale, tile(words: words));
        final title = t.getRect(find.byKey(text));
        expect(
          t.getRect(find.byKey(sign)).bottom <= title.top,
          signAbove,
          reason: '$scale',
        );
        expect(
          t.getRect(find.byKey(end)).top >=
              t.getRect(find.text('subtitle')).bottom,
          endBelow,
          reason: '$scale',
        );
      }
    });
  });

  // O2-072: the three biggest sizes; the smaller two on the narrowest phone.
  for (final (size, scale) in [
    for (final size in _phones) (size, _iosLargest),
    (_phones.first, const TextScaler.linear(40 / 17)),
    (_phones.first, const TextScaler.linear(47 / 17)),
    (_phones[1], const AndroidLargestText()),
    (_smallAndroid, const AndroidLargestText()),
  ]) {
    final at = '${size.width.round()}x${size.height.round()}, $scale';
    testWidgets('the stage and its sheets, every language, $at', (t) async {
      final faults = <String>[];
      final shares = <String, double>{};
      final pinned = <String>{};
      for (final tag in supportedLanguageTags) {
        final rig = await _stage(
          t,
          tag: tag,
          size: size,
          catalog: catalog,
          mic: PermissionStatus.permanentlyDenied,
          scale: scale,
        );
        shares[tag] = _exercise(t).height / size.height;
        if (find.byType(PracticeSafetyLine).evaluate().isNotEmpty &&
            find
                .ancestor(
                  of: find.byKey(const Key('practice-safety-line')),
                  matching: find.byType(SafetyLineScrolls),
                )
                .evaluate()
                .isEmpty) {
          pinned.add(tag);
        }
        void look(String what) => faults.addAll([
          for (final f in largestTextFaults(t)) '$tag $what: $f',
        ]);
        look('stage');
        for (final (handle, layer) in [
          ('stage-handle-setup', 'stage-device-layer'),
          ('stage-handle-path', 'stage-path-scroll'),
          ('stage-handle-other', 'stage-other-scroll'),
        ]) {
          final button = find.byKey(Key(handle));
          await t.ensureVisible(button);
          await t.pump();
          await t.tap(button);
          await t.pumpAndSettle();
          expect(find.byKey(Key(layer)), findsOneWidget, reason: '$tag $layer');
          look(layer);
          await t.tap(find.byKey(const Key('stage-layer-close')));
          await t.pumpAndSettle();
        }
        final tools = find.byKey(const Key('stage-shelf-toggle'));
        await t.ensureVisible(tools);
        await t.pump();
        await t.tap(tools);
        await t.pumpAndSettle();
        look('tools');
        expect(t.takeException(), isNull, reason: tag);
        await _drop(t, rig);
      }
      debugPrint('SHARE $at $shares, pinned $pinned');
      expect(faults, isEmpty, reason: faults.join('\n'));
      // Android's largest text is smaller than these sizes of the iPhone: in
      // some languages the safety line stays pinned (up to a third of the
      // window, see below) and takes its room. How much of the exercise is
      // left to read there: `stage_largest_text_languages_test.dart`.
      if (scale is AndroidLargestText) {
        shares.removeWhere((tag, _) => pinned.contains(tag));
      } else {
        expect(pinned, isEmpty);
      }
      expect(shares.values.reduce(math.min), greaterThanOrEqualTo(0.45));
    });
  }

  // The open Tools had a window of their own that was lower than one row.
  for (final (size, scale) in [
    for (final size in [..._phones, const Size(693, 320)]) (size, _iosLargest),
    (_smallAndroid, const AndroidLargestText()),
  ]) {
    testWidgets('the switches and the help row of Tools can be seen whole, '
        '${size.width.round()} wide, $scale', (t) async {
      for (final tag in ['en', 'tr', 'ar', 'de']) {
        final rig = await _stage(
          t,
          tag: tag,
          size: size,
          catalog: catalog,
          scale: scale,
        );
        final tools = find.byKey(const Key('stage-shelf-toggle'));
        await t.ensureVisible(tools);
        await t.pump();
        await t.tap(tools);
        await t.pumpAndSettle();
        for (final key in [
          'stage-pin-metronome',
          'stage-loop',
          'stage-help-row',
        ]) {
          final control = find.byKey(Key(key));
          expect(control, findsOneWidget, reason: '$tag $key');
          await t.ensureVisible(control);
          await t.pump();
          final shown = t.getRect(control);
          expect(shown.top, greaterThanOrEqualTo(61.5), reason: '$tag $key');
          expect(
            shown.bottom,
            lessThanOrEqualTo(size.height - 33.5),
            reason: '$tag $key',
          );
        }
        expect(t.takeException(), isNull, reason: tag);
        await _drop(t, rig);
      }
    });
  }

  for (final (size, scale) in [
    for (final size in [..._phones, const Size(693, 320)]) (size, _iosLargest),
    (_smallAndroid, const AndroidLargestText()),
  ]) {
    testWidgets('Play can be seen whole with the "listening is off" band, '
        'Tools closed and open, ${size.width.round()} wide, $scale', (t) async {
      for (final tag in ['en', 'tr', 'ar', 'de']) {
        final rig = await _stage(
          t,
          tag: tag,
          size: size,
          catalog: catalog,
          mic: PermissionStatus.permanentlyDenied,
          scale: scale,
        );
        final play = find.byKey(const Key('practice-start'));
        Future<void> whole(String when) async {
          await t.ensureVisible(play);
          await t.pump();
          final button = t.getRect(play);
          final window = t
              .getRect(
                find
                    .ancestor(of: play, matching: find.byType(Scrollable))
                    .first,
              )
              .intersect(Rect.fromLTRB(0, 62, size.width, size.height - 34))
              .inflate(0.5);
          expect(
            button.top >= window.top && button.bottom <= window.bottom,
            isTrue,
            reason: '$tag $when: $button in $window',
          );
        }

        await whole('before');
        await t.tap(play);
        final band = find.byKey(const Key('stage-listening-off'));
        await pumpUntilTrue(t, () => band.evaluate().isNotEmpty, 'band $tag');
        await t.pumpAndSettle();
        await whole('band');
        final tools = find.byKey(const Key('stage-shelf-toggle'));
        await t.ensureVisible(tools);
        await t.pump();
        await t.tap(tools);
        await t.pumpAndSettle();
        expect(find.byKey(const Key('stage-pin-metronome')), findsOneWidget);
        await whole('band and Tools');
        expect(t.takeException(), isNull, reason: tag);
        await _drop(t, rig);
      }
    });
  }

  for (final tag in ['en', 'tr', 'ar']) {
    testWidgets('the safety line of the stage scrolls with the exercise at '
        'large text, before and during a run, $tag', (t) async {
      final rig = await _stage(
        t,
        tag: tag,
        size: _phones.first,
        catalog: catalog,
      );
      final line = find.byKey(const Key('practice-safety-line'));
      Future<void> reach() async {
        expect(line, findsOneWidget);
        await t.ensureVisible(line);
        await t.pump();
        expect(line.hitTestable(), findsOneWidget);
      }

      await reach();
      final play = find.byKey(const Key('practice-start'));
      await t.ensureVisible(play);
      await t.pump();
      expect(play.hitTestable(), findsOneWidget);
      await play05f(t);
      await listen05f(t, rig);
      await reach();
      expect(t.takeException(), isNull);
      await _drop(t, rig);
    });
  }

  // Decision of 2026-12-24: pinned above Play as long as it takes no more than a
  // third of the practice window, scrolling with the exercise beyond that. Text
  // up to 1.3x keeps the pinned line at every size (`ux_05h1_a11y_test.dart`).
  for (final tag in ['en', 'tr', 'ar']) {
    testWidgets('the safety line is pinned up to a third of the window and '
        'scrolls beyond, $tag', (t) async {
      final line = find.byKey(const Key('practice-safety-line'));
      final sides = <bool>[];
      for (var step = 0; step <= 40; step++) {
        final scale = 1 + (iosLargestText - 1) * step / 40;
        final rig = await _stage(
          t,
          tag: tag,
          size: _phones.first,
          catalog: catalog,
          scale: TextScaler.linear(scale),
        );
        expect(line, findsOneWidget, reason: '$scale');
        final window = t.getSize(find.byType(PracticeLoopBody)).height;
        final height = t.getSize(line).height;
        // What decides is the height the line really has.
        expect(
          t
              .widget<PracticeLoopBody>(find.byType(PracticeLoopBody))
              .safetyLine
              .heightAt(t.element(line), t.getSize(line).width),
          height,
          reason: '$scale',
        );
        final scrolls = find
            .ancestor(of: line, matching: find.byType(SafetyLineScrolls))
            .evaluate()
            .isNotEmpty;
        expect(
          scrolls,
          scale > 1.3 && height > window / 3,
          reason: '$scale: $height of $window',
        );
        sides.add(scrolls);
        expect(t.takeException(), isNull, reason: '$scale');
        await _drop(t, rig);
      }
      // Both sides of the border are here, also among the large texts.
      expect(sides.first, isFalse);
      expect(sides.last, isTrue);
      debugPrint('PINNED $tag up to step ${sides.lastIndexOf(false)} of 40');
      expect(sides.lastIndexOf(false), greaterThan(6));
    });
  }

  final screens = <String, Widget Function()>{
    'lesson list': () => V1PracticeListScreen(
      catalog: Future.value(catalog),
      progressFactory: (_) => Mem05f(),
      checksFactory: (_) => Checks05f(),
      setupStore: MemorySetupProfileStore(),
      paidFeaturesAvailable: true,
    ),
    'lesson reader': () => V1LessonReaderScreen(
      lesson: catalog.lesson('gtr-s1-m01-02')!,
      checks: Checks05f(),
    ),
    'two voices on a staff': () => V1LessonReaderScreen(
      lesson: catalog.lesson('gtr-s4-m18-07')!,
      checks: Checks05f(),
    ),
    'result': () => PracticeResultScreen(
      lesson: catalog.lesson('gtr-s1-m03-01')!.lesson,
      score: PracticeScore.parse('4/4: q q q q | q q q q'),
      summary: _summary(),
    ),
    'setup': () => SetupWizardScreen(
      store: MemorySetupProfileStore(),
      audioFactory: () => AudioInputController(
        channel: FakeAudioCaptureChannel(),
        requestMicrophonePermission: () async => PermissionStatus.granted,
      ),
      environment: const _Probe(),
    ),
    'microphone': () => MicrophoneHealthScreen(
      probe: const _Probe(),
      readPermission: () async => PermissionStatus.permanentlyDenied,
      openSettings: () async => true,
    ),
    'mirror': () => MirrorHoldScreen(
      title: 'Pick and fretting hand',
      holdSeconds: 30,
      camera: _Mirror.new,
    ),
    'tuner': () => TunerScreen(
      controller: TunerController(
        source: AudioInputController(
          channel: FakeAudioCaptureChannel(),
          requestMicrophonePermission: () async => PermissionStatus.granted,
        ),
      ),
    ),
    'voice parts': () => VoicePartsScreen(
      lesson: V1Lesson.fromJson(
        jsonDecode(
          File('content/v1/voc/voc-s4-m19-21.json').readAsStringSync(),
        ),
      ),
      stopSignalsPassed: true,
      update: (change) async => change(voiceReady),
      loadPiece: (id) async => V1Lesson.fromJson(
        jsonDecode(File('content/v1/voc/$id.json').readAsStringSync()),
      ),
      openPart: (_, _) async => null,
    ),
  };
  for (final MapEntry(key: name, value: build) in screens.entries) {
    for (final (scale, width) in _cases) {
      testWidgets('$name, every language, ${width.round()} wide, $scale', (
        t,
      ) async {
        addTearDown(resetViewport);
        t.view.devicePixelRatio = 1;
        final faults = <String>[];
        for (final tag in overflowLanguages) {
          await pumpOverflowScreen(
            t,
            screen: build(),
            repo: repo,
            cue: cue,
            language: tag,
            scale: scale,
            width: width,
          );
          await t.pump(const Duration(milliseconds: 300));
          for (final f in await faultsToTheEnd(t)) {
            faults.add('$tag: $f');
          }
          expect(t.takeException(), isNull, reason: tag);
          await t.pumpWidget(const SizedBox());
          await t.pump();
        }
        expect(faults, isEmpty, reason: faults.join('\n'));
      });
    }
  }
}

/// Eight notes: heard, a different one, one played late and one not heard.
PracticeRunSummary _summary() {
  final lesson = V1Lesson.fromJson(
    jsonDecode(File('content/v1/gtr/gtr-s1-m03-01.json').readAsStringSync()),
  );
  final score = PracticeScore.parse('4/4: q q q q | q q q q');
  return PracticeRunSummary.of(
    score: score,
    outcomes: [
      for (var i = 0; i < 8; i++)
        NoteOutcome(
          eventIndex: i,
          bar: score.events[i].bar,
          pass: 0,
          mark: i == 3
              ? PracticeMark.couldNotHear
              : i == 5
              ? PracticeMark.differentNote
              : PracticeMark.correct,
          timingMs: i == 6 ? 140.0 : 0.0,
        ),
    ],
    bpm: 80,
    openBpm: 60,
    targetBpm: 80,
    completed: true,
    loopUsed: false,
    waitUsed: false,
    timingCalibrated: true,
    criteria: PassCriteria.forLesson(lesson, score: score),
  );
}
