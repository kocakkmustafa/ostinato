// O2-072 (return from the device desk): with the largest text the stage's
// buttons broke inside their words and one line of the exercise was left above
// Play. Here every language is laid out at twice the size and at Android's own
// largest size, on a small and a normal phone with the system bars: no word is broken, no text is cut, several lines of
// the exercise can be read at once and all of it by scrolling, and every
// button can be reached. The same for "Home has changed" and for the guides;
// Arabic runs right to left. The shipped fonts are loaded; they have no
// Arabic, Hindi, Japanese, Korean and Chinese letters, so those languages are
// measured with stand-in letters, not with the phone's own.
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/design/ostinato_theme.dart';
import 'package:ostinato/app/design/ostinato_tokens.dart';
import 'package:ostinato/app/practice/loop/ghost_screen.dart';
import 'package:ostinato/app/practice/loop/practice_loop_ghost_panel.dart';
import 'package:ostinato/app/practice/loop/practice_loop_screen.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';
import 'package:ostinato/app/stage/listening_off_store.dart';
import 'package:ostinato/app/stage/stage_home_screen.dart';
import 'package:ostinato/app/stage/stage_intro_screen.dart';
import 'package:permission_handler/permission_handler.dart';

import 'support/largest_text.dart';
import 'support/localized_widget_ready.dart';
import 'support/overflow_rig.dart';
import 'support/pump_until.dart';
import 'support/ux_05f_rig.dart';

const _phones = <String, Size>{
  'small phone': Size(360, 640),
  'normal phone': Size(411, 731),
};

final _looks = [
  for (final phone in _phones.entries)
    for (final scale in const [TextScaler.linear(2), AndroidLargestText()])
      (phone, scale),
];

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
  TextScaler scale = const TextScaler.linear(2),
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
        data: MediaQuery.of(c).copyWith(textScaler: scale),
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
  for (var i = 0; i < 6; i++) {
    await t.pump();
  }
}

Widget _stage(
  Rig05f rig,
  V1CourseCatalog catalog, {
  PermissionStatus mic = PermissionStatus.granted,
}) => StageHomeScreen(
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

/// Texts whose box is lower than their lines, or that end in `maxLines`.
List<String> _cut(WidgetTester t, Finder under) {
  final out = clippedParagraphs(t);
  for (final p in _paragraphs(t, under)) {
    // One letter is an icon in its fixed box.
    if (p.text.toPlainText().trim().length < 2) continue;
    final tp = TextPainter(
      text: p.text,
      textDirection: p.textDirection,
      textScaler: p.textScaler,
      locale: p.locale,
      strutStyle: p.strutStyle,
      textHeightBehavior: p.textHeightBehavior,
      // The width it was offered: at its own rounded width a line that stands
      // whole on the screen can break.
    )..layout(maxWidth: p.softWrap ? p.constraints.maxWidth : double.infinity);
    if (tp.height > p.size.height + 0.5) out.add(p.text.toPlainText());
    tp.dispose();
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

/// The whole lines of the exercise text that are on the screen now, and how
/// many lines it has.
(Set<int>, int) _exerciseLines(WidgetTester t) {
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
  var y = top;
  final seen = <int>{};
  for (final (i, l) in lines.indexed) {
    if (y >= clip.top - 0.5 && y + l.height <= clip.bottom + 0.5) seen.add(i);
    y += l.height;
  }
  return (seen, lines.length);
}

/// One slow drag that starts on the exercise text itself (on the part of its
/// list that is on the screen), not on the fixed area with Play.
Future<void> _dragExercise(WidgetTester t, double dy) async {
  final slot = find.byKey(const Key('stage-practice-slot'));
  final list = find
      .descendant(of: slot, matching: find.byType(Scrollable))
      .first;
  final shown = t.getRect(list).intersect(_screen(t));
  expect(shown.height, greaterThan(0), reason: 'the exercise is on the screen');
  await t.dragFrom(shown.center, Offset(0, dy));
  await t.pump(const Duration(milliseconds: 400));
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

  for (final (phone, scale) in _looks) {
    for (final tag in supportedLanguageTags) {
      testWidgets('the stage at the largest text, ${phone.key}, $scale, $tag', (
        t,
      ) async {
        final rig = Rig05f();
        await _pump(
          t,
          tag: tag,
          size: phone.value,
          scale: scale,
          home: _stage(rig, catalog),
        );
        final stage = find.byKey(const Key('stage-home'));
        expect(_brokenWords(t, stage, tag), isEmpty);
        expect(_cut(t, stage), isEmpty);

        // On the first screen: the exercise, and Play under it.
        final play = find.byKey(const Key('practice-start'));
        final (seen, lines) = _exerciseLines(t);
        expect(
          seen.length,
          greaterThanOrEqualTo(math.min(lines, _readableLines[phone.key]!)),
          reason: '${seen.length} of $lines lines above Play',
        );
        expect(t.getRect(play).bottom, lessThanOrEqualTo(_screen(t).bottom));
        expect(play.hitTestable(), findsOneWidget);

        // The learner's own finger shows every line, then the buttons and
        // Tools, also when it starts on the exercise.
        final tools = find.byKey(const Key('stage-shelf-toggle'));
        final read = {...seen};
        for (var i = 0; i < 40 && tools.hitTestable().evaluate().isEmpty; i++) {
          await _dragExercise(t, -60);
          read.addAll(_exerciseLines(t).$1);
        }
        expect(tools.hitTestable(), findsOneWidget, reason: 'by dragging');
        expect(read, hasLength(lines), reason: 'every line was shown');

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

  for (final (phone, scale) in _looks) {
    for (final tag in supportedLanguageTags) {
      testWidgets('"Home has changed" and the guides at the largest text, '
          '${phone.key}, $scale, $tag', (t) async {
        await _pump(
          t,
          tag: tag,
          size: phone.value,
          scale: scale,
          home: StageIntroScreen(onDone: () {}, onOpenLibrary: () {}),
        );
        final intro = find.byKey(const Key('stage-intro'));
        expect(_brokenWords(t, intro, tag), isEmpty);
        expect(_cut(t, intro), isEmpty);
        await _reach(t, find.byKey(const Key('stage-intro-done')), 'done');
        await _reach(t, find.byKey(const Key('stage-intro-library')), 'lib');

        for (final stage in GhostStage.values) {
          for (final done in [null, ...GhostCompletion.values]) {
            await _pump(
              t,
              tag: tag,
              size: phone.value,
              scale: scale,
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
            expect(_cut(t, panel), isEmpty);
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

  for (final (phone, scale) in _looks) {
    for (final tag in supportedLanguageTags) {
      testWidgets('Tools and the guides of the stage at the largest text, '
          '${phone.key}, $scale, $tag', (t) async {
        final rig = Rig05f();
        await _pump(
          t,
          tag: tag,
          size: phone.value,
          scale: scale,
          home: _stage(rig, catalog),
        );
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
          expect(_cut(t, find.byKey(const Key('stage-shelf'))), isEmpty);
        }
        await _reach(t, find.byKey(const Key('practice-start')), 'Play');
        expect(t.takeException(), isNull);
        await down(t, rig);
      });
    }
  }

  for (final (scale, bold) in [
    (const TextScaler.linear(1), false),
    (const TextScaler.linear(1.3), false),
    (const TextScaler.linear(1.3), true),
    (const TextScaler.linear(2), true),
    (const AndroidLargestText(), true),
  ]) {
    testWidgets('the three buttons keep their words at $scale'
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

  for (final (tag, scale, from, bold) in [
    ('en', const TextScaler.linear(2), 320.0, false),
    ('en', const TextScaler.linear(2), 320.0, true),
    // English fits one row at every width here, Italian at none.
    for (final tag in ['tr', 'de'])
      (tag, const AndroidLargestText(), 320.0, true),
    // Up to 1.3x the buttons keep one row; the longest words fit from 360 on.
    ('it', const TextScaler.linear(1.3), 360.0, true),
    ('pl', const TextScaler.linear(1.3), 360.0, true),
  ]) {
    testWidgets('no width breaks a word of the three buttons, $tag at $scale'
        '${bold ? ' in bold' : ''}', (t) async {
      if (bold) {
        t.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(boldText: true);
        addTearDown(t.platformDispatcher.clearAllTestValues);
      }
      final rig = Rig05f();
      await _pump(
        t,
        tag: tag,
        size: Size(from, 640),
        scale: scale,
        home: _stage(rig, catalog),
      );
      final handles = find.byKey(const Key('stage-handles'));
      final rows = <bool>{};
      for (var width = from; width <= 420; width += 1) {
        t.view.physicalSize = Size(width, 640);
        await t.pump();
        expect(_brokenWords(t, handles, tag), isEmpty, reason: '$width');
        rows.add(
          t.getRect(find.byKey(const Key('stage-handle-other'))).right <
              t.getRect(find.byKey(const Key('stage-handle-setup'))).left,
        );
      }
      if (scale.scale(10) > 13) {
        expect(rows, {false, true}, reason: 'both were measured');
      }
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
      for (var i = 0; i < 24 && until.hitTestable().evaluate().isEmpty; i++) {
        await _dragExercise(t, dy);
      }
      expect(until.hitTestable(), findsOneWidget);
    }

    expect(setup.hitTestable(), findsNothing);
    await drag(setup, -100);
    await drag(headline, 100);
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
      if (second.top >= first.bottom) {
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
    final p = _paragraphs(t, title).single;
    expect(p.textDirection, TextDirection.rtl);
    final first = p.getBoxesForSelection(
      const TextSelection(baseOffset: 0, extentOffset: 1),
    );
    expect(first.single.right, closeTo(p.size.width, 1));
  });

  for (final (phone, scale) in _looks) {
    testWidgets('with the microphone off Play is on the first screen too, '
        '${phone.key}, $scale, every language', (t) async {
      for (final tag in supportedLanguageTags) {
        final rig = Rig05f(permission: PermissionStatus.denied);
        await _pump(
          t,
          tag: tag,
          size: phone.value,
          scale: scale,
          home: _stage(rig, catalog, mic: PermissionStatus.denied),
        );
        final play = find.byKey(const Key('practice-start'));
        await t.tap(play);
        await pumpUntilTrue(
          t,
          () => find
              .byKey(const Key('stage-listening-off'))
              .evaluate()
              .isNotEmpty,
          'the microphone off banner, $tag',
        );
        await t.pump(const Duration(milliseconds: 400));
        expect(play.hitTestable(), findsOneWidget, reason: tag);
        expect(
          t.getRect(play).bottom,
          lessThanOrEqualTo(_screen(t).bottom + 0.5),
          reason: tag,
        );
        await _reach(
          t,
          find.byKey(const Key('stage-open-settings')),
          'Go to phone settings, $tag',
        );
        await t.ensureVisible(play);
        await t.pump();
        // The banner leaves little room: the exercise is read by scrolling.
        final (seen, lines) = _exerciseLines(t);
        final read = {...seen};
        for (var i = 0; i < 40 && read.length < lines; i++) {
          await _dragExercise(t, -60);
          read.addAll(_exerciseLines(t).$1);
        }
        expect(read, hasLength(lines), reason: 'every line was shown, $tag');
        expect(t.takeException(), isNull);
        await down(t, rig);
      }
    });
  }

  testWidgets('the exercise keeps its place when Tools opens and closes; back '
      'shows the closed Tools', (t) async {
    final rig = Rig05f();
    await _pump(
      t,
      tag: 'en',
      size: _phones['small phone']!,
      home: _stage(rig, catalog),
    );
    final slot = find.byKey(const Key('stage-practice-slot'));
    final list = find
        .descendant(of: slot, matching: find.byType(Scrollable))
        .first;
    ScrollPosition at() => t.state<ScrollableState>(list).position;
    await _dragExercise(t, -120);
    final place = at().pixels;
    expect(place, greaterThan(50));
    final tools = find.byKey(const Key('stage-shelf-toggle'));
    await _reach(t, tools, 'Tools');
    await t.tap(tools);
    await t.pump();
    await t.pump();
    expect(at().pixels, closeTo(place, 1), reason: 'open');

    // Back while Tools is below the screen.
    Scrollable.of(t.element(slot)).position.jumpTo(0);
    await t.pump();
    expect(tools.hitTestable(), findsNothing);
    expect(await t.binding.handlePopRoute(), isTrue);
    await t.pump();
    await t.pump();
    expect(find.byKey(const Key('stage-pin-metronome')), findsNothing);
    expect(tools.hitTestable(), findsOneWidget);
    expect(at().pixels, closeTo(place, 1), reason: 'closed');
    await down(t, rig);
  });

  for (final (tag, size, scale) in [
    for (final scale in const [TextScaler.linear(2), AndroidLargestText()]) ...[
      ('en', _phones['small phone']!, scale),
      ('ar', _phones['small phone']!, scale),
      ('en', const Size(640, 360), scale),
    ],
  ]) {
    testWidgets('a pinned metronome stays on the screen during a run at '
        'the '
        'largest text, ${size.width.round()} wide, $tag, $scale', (t) async {
      final rig = Rig05f();
      await _pump(
        t,
        tag: tag,
        size: size,
        scale: scale,
        home: _stage(rig, catalog),
      );
      for (final key in [
        'stage-shelf-toggle',
        'stage-pin-metronome',
        'practice-start',
      ]) {
        final f = find.byKey(Key(key));
        await _reach(t, f, key);
        await t.tap(f);
        await t.pump();
        await t.pump(const Duration(milliseconds: 50));
      }
      final stop = find.byKey(const Key('practice-stop'));
      // The microphone delivers: the count-in starts.
      final c = rig.controller!;
      for (var i = 0; i < 30 && c.timeline == null; i++) {
        rig.channel.pushChunk(
          Float64List(4800)..fillRange(0, 4800, .001),
          sampleRate: 48000,
          tNativeUs: rig.local,
        );
        rig.local += 100000;
        await t.runAsync(() => Future<void>.delayed(Duration.zero));
        await t.pump();
        if (rig.channel.metronome == null) continue;
        rig.channel.pushMetronomeAnchor(rig.local + 200000);
        await t.pump();
      }
      c.tick();
      await t.pump();
      final pinned = find.byKey(const Key('stage-pinned-metronome'));
      expect(pinned, findsOneWidget);
      expect(
        t.getRect(pinned).bottom,
        lessThanOrEqualTo(_screen(t).bottom + 0.5),
      );
      expect(stop.hitTestable(), findsOneWidget);
      // O2-072: the beats begin where the other rows of the page begin.
      final screen = _screen(t);
      final shown = [
        for (final e
            in find
                .descendant(
                  of: pinned,
                  matching: find.byWidgetPredicate(
                    (w) => switch (w.key) {
                      ValueKey<String>(:final value) =>
                        value == 'metronome-count-in' ||
                            value.startsWith('metronome-dot-'),
                      _ => false,
                    },
                  ),
                )
                .evaluate())
          t.getRect(find.byWidget(e.widget)),
      ];
      expect(shown.length, greaterThan(1));
      for (final r in shown) {
        expect(
          tag == 'ar' ? screen.right - r.right : r.left - screen.left,
          greaterThanOrEqualTo(OstinatoSpace.lg),
        );
      }
      final slot = t.element(find.byKey(const Key('stage-practice-slot')));
      expect(
        Scrollable.of(slot).position.maxScrollExtent,
        0,
        reason: 'nothing of a run is below the screen',
      );
      await down(t, rig);
    });
  }

  testWidgets('back closes Tools first and leaves the app only after that', (
    t,
  ) async {
    final rig = Rig05f();
    await _pump(
      t,
      tag: 'en',
      size: _phones['normal phone']!,
      scale: TextScaler.noScaling,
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
    expect(await t.binding.handlePopRoute(), isFalse, reason: 'the app leaves');
    await down(t, rig);
  });
}
