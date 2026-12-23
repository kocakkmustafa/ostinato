// O2-072 (return from the device desk): with the largest text the stage's
// buttons broke inside their words and one line of the exercise was left above
// Play. Here every language is laid out at 2.0 on a small and a normal phone,
// with the shipped fonts and with the system bars: no word is broken, no text
// is cut, several lines of the exercise can be read at once and all of it by
// scrolling, and every button can be reached. The same for "Home has changed"
// and for the guides; Arabic runs right to left.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/design/ostinato_theme.dart';
import 'package:ostinato/app/practice/loop/ghost_screen.dart';
import 'package:ostinato/app/practice/loop/practice_loop_ghost_panel.dart';
import 'package:ostinato/app/practice/loop/practice_loop_screen.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';
import 'package:ostinato/app/stage/listening_off_store.dart';
import 'package:ostinato/app/stage/stage_home_screen.dart';
import 'package:ostinato/app/stage/stage_intro_screen.dart';
import 'package:permission_handler/permission_handler.dart';

import 'support/localized_widget_ready.dart';
import 'support/overflow_rig.dart';
import 'support/ux_05f_rig.dart';

const _phones = <String, Size>{
  'small phone': Size(360, 640),
  'normal phone': Size(411, 731),
};

/// Whole lines of the exercise text that must be readable at once.
const _readableLines = <String, int>{'small phone': 2, 'normal phone': 4};

/// Languages whose lines may break between any two characters.
const _breaksAnywhere = <String>{'ja', 'ko', 'zh'};

const _handles = <String>[
  'stage-handle-other',
  'stage-handle-path',
  'stage-handle-setup',
];

Future<void> _pump(
  WidgetTester t, {
  required String tag,
  required Size size,
  required Widget home,
  double scale = 2.0,
}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = size;
  // The status bar and the three-button bar of Android.
  t.view.padding = const FakeViewPadding(top: 24, bottom: 48);
  addTearDown(t.view.reset);
  await t.pumpWidget(
    MaterialApp(
      theme: ostinatoTheme(),
      locale: localeForLanguageTag(tag),
      supportedLocales: appSupportedLocales,
      localizationsDelegates: appLocalizationsDelegates,
      builder: (c, child) => MediaQuery(
        data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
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
  for (var i = 0; i < 6; i++) {
    await t.pump();
  }
}

Widget _stage(Rig05f rig, V1CourseCatalog catalog) => StageHomeScreen(
  catalog: catalog,
  progressFactory: (_) => Mem05f(),
  checksFactory: (_) => Checks05f(),
  controllerFactory: rig.factory,
  seed: 1,
  setupStore: MemorySetupProfileStore(),
  listeningOffStore: MemoryListeningOffStore(),
  micStatus: () async => PermissionStatus.granted,
  weeklyGoalLoader: () async => null,
  appSettingsOpener: () async => true,
  setupOpener: (_) async {},
  settingsOpener: (_) async {},
  accountOpener: (_) async {},
  tunerOpener: (_) async {},
  earScreenBuilder: (_) => const Scaffold(body: Text('ear-screen')),
);

List<RenderParagraph> _paragraphs(WidgetTester t, Finder under) {
  final texts = find.descendant(
    of: under,
    matching: find.byType(RichText, skipOffstage: false),
    skipOffstage: false,
  );
  return [
    for (final e in texts.evaluate())
      if (e.renderObject case final RenderParagraph p when p.hasSize) p,
  ];
}

/// Words that are wider than the box their text was given.
/// [whole]: also between two characters of a language that allows it.
List<String> _brokenWords(
  WidgetTester t,
  Finder under,
  String tag, {
  bool whole = false,
}) {
  if (!whole && _breaksAnywhere.contains(tag.split('-').first)) return const [];
  final out = <String>[];
  for (final p in _paragraphs(t, under)) {
    for (final w in p.text.toPlainText().split(RegExp(r'\s+'))) {
      if (w.isEmpty) continue;
      final tp = TextPainter(
        text: TextSpan(text: w, style: p.text.style),
        textDirection: p.textDirection,
        textScaler: p.textScaler,
        locale: p.locale,
      )..layout();
      if (tp.width > p.size.width + 0.5) {
        out.add('$w (${tp.width.round()} in ${p.size.width.round()})');
      }
      tp.dispose();
    }
  }
  return out;
}

Rect _screen(WidgetTester t) => const EdgeInsets.only(
  top: 24,
  bottom: 48,
).deflateRect(Offset.zero & t.view.physicalSize);

/// Scrolls to [f] and expects the whole button on the screen, under the finger
/// and at least 48 high.
Future<void> _reach(WidgetTester t, Finder f, String what) async {
  await t.ensureVisible(f);
  await t.pump();
  final r = t.getRect(f), screen = _screen(t);
  expect(r.height, greaterThanOrEqualTo(47.99), reason: what);
  expect(r.left, greaterThanOrEqualTo(screen.left), reason: what);
  expect(r.right, lessThanOrEqualTo(screen.right), reason: what);
  expect(r.top, greaterThanOrEqualTo(screen.top - 0.5), reason: what);
  expect(r.bottom, lessThanOrEqualTo(screen.bottom + 0.5), reason: what);
  expect(f.hitTestable(), findsOneWidget, reason: what);
}

/// Whole lines of the exercise text that are on the screen now, and how many
/// lines it has.
(int, int) _exerciseLines(WidgetTester t) {
  final slot = find.byKey(const Key('stage-practice-slot'));
  final loop = find.byType(PracticeLoopScreen);
  final lesson = t.widget<PracticeLoopScreen>(loop).lesson;
  final text = lesson.practice.task.of(t.element(slot));
  final f = find.descendant(
    of: slot,
    matching: find.text(text, skipOffstage: false),
    skipOffstage: false,
  );
  expect(f, findsOneWidget);
  final p = _paragraphs(t, f).single;
  final clip = t
      .getRect(find.ancestor(of: f, matching: find.byType(Scrollable)).first)
      .intersect(_screen(t));
  final top = p.localToGlobal(Offset.zero).dy;
  final painter = TextPainter(
    text: p.text,
    textDirection: p.textDirection,
    textScaler: p.textScaler,
    locale: p.locale,
  )..layout(maxWidth: p.size.width);
  final lines = painter.computeLineMetrics();
  painter.dispose();
  var y = top, seen = 0;
  for (final l in lines) {
    if (y >= clip.top - 0.5 && y + l.height <= clip.bottom + 0.5) seen++;
    y += l.height;
  }
  return (seen, lines.length);
}

void main() {
  late V1CourseCatalog catalog;
  setUpAll(() async {
    await loadRealFonts();
    catalog = catalog05f();
    await prepareRootTranslations();
  });
  setUp(resetAudioCaptureCoordinatorForTest);

  Future<void> down(WidgetTester t, Rig05f rig) async {
    await t.pumpWidget(const SizedBox());
    await t.runAsync(rig.audio.dispose);
  }

  for (final phone in _phones.entries) {
    for (final tag in supportedLanguageTags) {
      testWidgets('the stage at the largest text, ${phone.key}, $tag', (
        t,
      ) async {
        final rig = Rig05f();
        await _pump(t, tag: tag, size: phone.value, home: _stage(rig, catalog));
        final stage = find.byKey(const Key('stage-home'));
        expect(_brokenWords(t, stage, tag), isEmpty);
        expect(clippedParagraphs(t), isEmpty);

        // On the first screen: the exercise, and Play under it.
        final play = find.byKey(const Key('practice-start'));
        final (seen, lines) = _exerciseLines(t);
        expect(
          seen,
          greaterThanOrEqualTo(math.min(lines, _readableLines[phone.key]!)),
          reason: '$seen of $lines lines above Play',
        );
        expect(t.getRect(play).bottom, lessThanOrEqualTo(_screen(t).bottom));
        expect(play.hitTestable(), findsOneWidget);

        // The learner's own finger brings the buttons up, also when it starts
        // on the exercise.
        final other = find.byKey(const Key('stage-handle-other'));
        for (var i = 0; i < 12 && other.hitTestable().evaluate().isEmpty; i++) {
          await t.drag(
            find.byKey(const Key('stage-practice-slot')),
            const Offset(0, -200),
          );
          await t.pump(const Duration(milliseconds: 400));
        }
        expect(other.hitTestable(), findsOneWidget, reason: 'by dragging');

        for (final key in _handles) {
          await _reach(t, find.byKey(Key(key)), key);
        }
        await _reach(t, find.byKey(const Key('stage-shelf-toggle')), 'Tools');
        await _reach(t, play, 'Play');
        expect(t.takeException(), isNull);
        await down(t, rig);
      });
    }
  }

  for (final phone in _phones.entries) {
    for (final tag in supportedLanguageTags) {
      testWidgets('"Home has changed" and the guides at the largest text, '
          '${phone.key}, $tag', (t) async {
        await _pump(
          t,
          tag: tag,
          size: phone.value,
          home: StageIntroScreen(onDone: () {}, onOpenLibrary: () {}),
        );
        final intro = find.byKey(const Key('stage-intro'));
        expect(_brokenWords(t, intro, tag), isEmpty);
        expect(clippedParagraphs(t), isEmpty);
        await _reach(t, find.byKey(const Key('stage-intro-done')), 'done');
        await _reach(t, find.byKey(const Key('stage-intro-library')), 'lib');

        for (final stage in GhostStage.values) {
          for (final done in [null, ...GhostCompletion.values]) {
            await _pump(
              t,
              tag: tag,
              size: phone.value,
              home: Scaffold(
                body: SafeArea(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: PracticeGhostPanel(
                      ghostOn: true,
                      ghost: GhostState(stage: stage, completion: done),
                      onToggle: (_) {},
                      onGhost: (_) {},
                    ),
                  ),
                ),
              ),
            );
            final panel = find.byType(PracticeGhostPanel);
            expect(_brokenWords(t, panel, tag), isEmpty, reason: stage.name);
            expect(clippedParagraphs(t), isEmpty);
            await _reach(t, find.byKey(const Key('ghost-toggle')), 'toggle');
            await _reach(t, find.byKey(const Key('ghost-show')), 'show');
            if (stage != GhostStage.learn) {
              await _reach(t, find.byKey(const Key('ghost-back')), 'back');
            }
          }
        }
        expect(t.takeException(), isNull);
      });
    }
  }

  for (final phone in _phones.entries) {
    for (final tag in supportedLanguageTags) {
      testWidgets('Tools and the guides of the stage at the largest text, '
          '${phone.key}, $tag', (t) async {
        final rig = Rig05f();
        await _pump(t, tag: tag, size: phone.value, home: _stage(rig, catalog));
        Future<void> tap(String key) async {
          await _reach(t, find.byKey(Key(key)), key);
          await t.tap(find.byKey(Key(key)));
          await t.pump(const Duration(milliseconds: 300));
        }

        await tap('stage-shelf-toggle');
        await tap('stage-help-row');
        for (final level in ['learn', 'reinforce', 'recall', 'independent']) {
          await tap('ghost-level-$level');
          expect(
            _brokenWords(t, find.byKey(const Key('stage-shelf')), tag),
            isEmpty,
            reason: level,
          );
          expect(clippedParagraphs(t), isEmpty);
        }
        await _reach(t, find.byKey(const Key('practice-start')), 'Play');
        expect(t.takeException(), isNull);
        await down(t, rig);
      });
    }
  }

  for (final (scale, bold) in [
    (1.0, false),
    (1.3, false),
    (1.3, true),
    (2.0, true),
  ]) {
    testWidgets('the three buttons keep their words at x$scale'
        '${bold ? ', bold' : ''}, small phone, every language', (t) async {
      if (bold) {
        t.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(boldText: true);
        addTearDown(t.platformDispatcher.clearAllTestValues);
      }
      for (final tag in supportedLanguageTags) {
        final rig = Rig05f();
        await _pump(
          t,
          tag: tag,
          size: _phones['small phone']!,
          scale: scale,
          home: _stage(rig, catalog),
        );
        final handles = find.byKey(const Key('stage-handles'));
        expect(_paragraphs(t, handles), hasLength(3));
        expect(
          _brokenWords(t, handles, tag, whole: true),
          isEmpty,
          reason: tag,
        );
        expect(t.takeException(), isNull);
        await down(t, rig);
      }
    });
  }

  for (final bold in [false, true]) {
    testWidgets('no width breaks a word of the three buttons'
        '${bold ? ' in bold' : ''}', (t) async {
      if (bold) {
        t.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(boldText: true);
        addTearDown(t.platformDispatcher.clearAllTestValues);
      }
      final rig = Rig05f();
      await _pump(
        t,
        tag: 'en',
        size: const Size(320, 640),
        scale: 1.3,
        home: _stage(rig, catalog),
      );
      final handles = find.byKey(const Key('stage-handles'));
      final rows = <bool>{};
      for (var width = 320.0; width <= 420; width += 1) {
        t.view.physicalSize = Size(width, 640);
        await t.pump();
        expect(_brokenWords(t, handles, 'en'), isEmpty, reason: '$width');
        rows.add(
          find
              .descendant(of: handles, matching: find.byType(Wrap))
              .evaluate()
              .isEmpty,
        );
      }
      expect(rows, {false, true}, reason: 'both arrangements were measured');
      await down(t, rig);
    });
  }

  testWidgets('a finger that starts on the exercise also reaches the buttons '
      'on an iPhone, and comes back', (t) async {
    final rig = Rig05f();
    await _pump(
      t,
      tag: 'tr',
      size: _phones['small phone']!,
      home: _stage(rig, catalog),
    );
    final setup = find.byKey(const Key('stage-handle-setup'));
    final headline = find.byKey(const Key('stage-headline'));
    Future<void> drag(Finder until, double dy) async {
      for (var i = 0; i < 12 && until.hitTestable().evaluate().isEmpty; i++) {
        await t.drag(
          find.byKey(const Key('stage-practice-slot')),
          Offset(0, dy),
        );
        await t.pump(const Duration(milliseconds: 400));
      }
      expect(until.hitTestable(), findsOneWidget);
    }

    expect(setup.hitTestable(), findsNothing);
    await drag(setup, -200);
    await drag(headline, 200);
    await down(t, rig);
  }, variant: TargetPlatformVariant.mobile());

  testWidgets('right to left: the first button stands at the right, and '
      '"Home has changed" starts there', (t) async {
    final rig = Rig05f();
    await _pump(
      t,
      tag: 'ar',
      size: _phones['small phone']!,
      home: _stage(rig, catalog),
    );
    Rect of(String key) => t.getRect(find.byKey(Key(key), skipOffstage: false));
    final row = of('stage-handles');
    expect(of('stage-handle-other').right, closeTo(row.right, 1));
    for (final (a, b) in [
      ('stage-handle-other', 'stage-handle-path'),
      ('stage-handle-path', 'stage-handle-setup'),
    ]) {
      final first = of(a), second = of(b);
      if (second.top > first.top) {
        expect(second.right, closeTo(row.right, 1), reason: '$b, a new row');
      } else {
        expect(second.right, lessThan(first.left), reason: '$b, left of $a');
      }
    }
    await down(t, rig);

    await _pump(
      t,
      tag: 'ar',
      size: _phones['small phone']!,
      home: StageIntroScreen(onDone: () {}, onOpenLibrary: () {}),
    );
    final title = find.byKey(const Key('stage-intro-title'));
    expect(_paragraphs(t, title).single.textDirection, TextDirection.rtl);
  });

  testWidgets('back closes Tools first and leaves the app only after that', (
    t,
  ) async {
    final rig = Rig05f();
    await _pump(
      t,
      tag: 'en',
      size: _phones['normal phone']!,
      scale: 1,
      home: _stage(rig, catalog),
    );
    bool leaves() => t
        .widgetList<PopScope<dynamic>>(
          find.descendant(
            of: find.byType(StageHomeScreen),
            matching: find.byWidgetPredicate((w) => w is PopScope),
          ),
        )
        .first
        .canPop;
    final open = find.byKey(const Key('stage-pin-metronome'));
    expect(leaves(), isTrue);
    await t.tap(find.byKey(const Key('stage-shelf-toggle')));
    await t.pump();
    expect(open, findsOneWidget);
    expect(leaves(), isFalse);
    expect(await t.binding.handlePopRoute(), isTrue);
    await t.pump();
    expect(open, findsNothing);
    expect(find.byKey(const Key('stage-home')), findsOneWidget);
    expect(leaves(), isTrue);
    await down(t, rig);
  });
}
