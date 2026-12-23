// OST-098 D6 — keyboard reach and order on the stage root, the practice screen
// and the result screen. Tab, round and round from the first stop, must reach
// EVERY enabled interactive widget on the surface (a widget is reached when the
// focused node at some stop is ITS OWN, not a descendant button's; a Switch
// inside a focusable list tile counts through the tile, which toggles it), and
// the order of the stops
// is locked: today's order is the expected order. Scope: default state of each
// surface, English copy, forward Tab only. A copy change that renames a
// text label is a conscious edit of the list below. Test only; lib is
// untouched. The two sabotage tests show the walker turns RED on a surface
// with an unreachable target and on a reversed order.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_theme.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/audio/audio_capture_channel.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/practice/loop/practice_loop_screen.dart';
import 'package:ostinato/app/practice/loop/practice_marks.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_result_screen.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';
import 'package:ostinato/app/practice/loop/practice_session_controller.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';
import 'package:ostinato/app/stage/listening_off_store.dart';
import 'package:ostinato/app/stage/stage_home_screen.dart';
import 'package:permission_handler/permission_handler.dart';

import 'support/localized_widget_ready.dart';
import 'support/ux_05f_rig.dart';

/// One Tab stop: a readable label (nearest string key, else the text inside the
/// focus rectangle, else a tooltip or an icon) and the interactive widgets that
/// own the focused node.
typedef _Stop = ({String label, Set<Element> owners});
typedef _Walk = ({List<_Stop> stops, List<String> unreached, bool wrapped});

bool _interactive(Widget w) =>
    (w is InkWell && w.onTap != null) ||
    (w is ButtonStyleButton && w.onPressed != null) ||
    (w is Switch && w.onChanged != null) ||
    (w is Slider && w.onChanged != null) ||
    (w is RangeSlider && w.onChanged != null);

Rect _rectOf(Element e) {
  final box = e.renderObject! as RenderBox;
  return box.localToGlobal(Offset.zero) & box.size;
}

List<Element> _interactives() => <Element>[
  for (final e in find.byWidgetPredicate(_interactive).evaluate())
    if (e.renderObject is RenderBox && (e.renderObject! as RenderBox).hasSize)
      e,
];

String _labelAt(FocusNode node) {
  final ctx = node.context;
  String? tip;
  if (ctx != null) {
    String? key;
    var depth = 0;
    (ctx as Element).visitAncestorElements((a) {
      final k = a.widget.key;
      if (k is ValueKey<String>) {
        key = k.value;
        return false;
      }
      final w = a.widget;
      if (tip == null && w is Tooltip) {
        tip = w.message ?? w.richMessage?.toPlainText();
      }
      return ++depth < 14;
    });
    if (key != null) return key!;
  }
  final r = node.rect;
  for (final e in find.byType(Text).evaluate()) {
    if (e.renderObject is! RenderBox) continue;
    if (r.contains(_rectOf(e).center)) {
      final w = e.widget as Text;
      final d = w.data ?? w.textSpan?.toPlainText();
      if (d != null && d.trim().isNotEmpty) return 'text:${d.trim()}';
    }
  }
  if (tip != null) return 'tooltip:$tip';
  for (final e in find.byType(Icon).evaluate()) {
    if (e.renderObject is! RenderBox) continue;
    if (r.contains(_rectOf(e).center)) {
      return 'icon:${(e.widget as Icon).icon?.codePoint}';
    }
  }
  return 'widget:${ctx?.widget.runtimeType}';
}

String _describe(Element e) {
  final k = e.widget.key;
  final r = _rectOf(e);
  return '${e.widget.runtimeType}'
      '${k is ValueKey<String> ? ' key=${k.value}' : ''} '
      '${r.left.round()},${r.top.round()} ${r.width.round()}x${r.height.round()}';
}

/// Tab round and round from the start; stops when the first stop repeats.
Future<_Walk> _walk(WidgetTester t, {int max = 90}) async {
  final stops = <_Stop>[];
  String? firstLabel;
  var wrapped = false;
  for (var i = 0; i < max; i++) {
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.pump();
    final node = FocusManager.instance.primaryFocus;
    if (node == null || node.context == null) break;
    final label = _labelAt(node);
    if (stops.isNotEmpty && label == firstLabel) {
      wrapped = true;
      break;
    }
    firstLabel ??= label;
    stops.add((label: label, owners: _owners(node)));
  }
  final reached = <Element>{for (final s in stops) ...s.owners};
  return (
    stops: stops,
    unreached: <String>[
      for (final e in _interactives())
        if (!_isReached(e, reached)) _describe(e),
    ],
    wrapped: wrapped,
  );
}

/// The interactive widgets that OWN the focused node: walking up from the node,
/// the first InkWell and what wraps it up to (not including) the next InkWell
/// (a Material button is an InkWell inside a ButtonStyleButton). An outer card
/// whose own focus is off (canRequestFocus: false) is therefore never counted
/// just because a focusable button sits inside it.
Set<Element> _owners(FocusNode node) {
  final owners = <Element>{};
  final ctx = node.context;
  if (ctx == null) return owners;
  var inks = 0;
  var depth = 0;
  (ctx as Element).visitAncestorElements((a) {
    if (_interactive(a.widget)) {
      if (a.widget is InkWell) {
        if (inks == 1) return false;
        inks++;
      }
      owners.add(a);
    }
    return ++depth < 60;
  });
  return owners;
}

/// Reached = some stop's focus node was owned by it. The one exception is a
/// Switch inside a focusable tile (a list tile): Tab stops on the tile, which
/// toggles it, so the tile counts for the Switch.
bool _isReached(Element e, Set<Element> reached) {
  if (reached.contains(e)) return true;
  if (e.widget is Switch) {
    Element? tile;
    e.visitAncestorElements((a) {
      if (a.widget is InkWell) {
        tile = a;
        return false;
      }
      return true;
    });
    return tile != null && reached.contains(tile);
  }
  return false;
}

void _expectSurface(String name, _Walk w, List<String> expected) {
  expect(
    w.wrapped,
    isTrue,
    reason: '$name: Tab did not come back to the start',
  );
  expect(
    w.unreached,
    isEmpty,
    reason: '$name: enabled interactive widgets Tab never reaches',
  );
  expect(
    <String>[for (final s in w.stops) s.label],
    expected,
    reason: '$name: the order of the Tab stops is locked',
  );
  // ignore: avoid_print
  print('OST-098 D6 [$name] ${w.stops.length} stops, 0 unreached');
}

/// Today's orders (read from the first run; see the PR body).
const List<String> _stageOrder = <String>[
  'text:Tune',
  'text:Continue anyway',
  'text:Play',
  'text:Another practice',
  'text:My path',
  'text:Setup',
  'stage-shelf-toggle',
];

const List<String> _practiceOrder = <String>[
  'text:‹',
  'text:Tune',
  'text:Continue anyway',
  'icon:58646', // tempo down
  'practice-tempo-slider',
  'icon:57415', // tempo up
  'practice-tempo-ladder',
  'practice-wait-mode',
  'practice-metronome-sound',
  'practice-loop',
  'text:Calibrate for timing',
  'text:Listen at ♩=50',
  'text:Start',
  'ghost-toggle', // O2-073
];

const List<String> _resultOrder = <String>[
  'text:‹',
  'result-bar-0',
  'result-bar-1',
  'text:Go to the next lesson',
  'text:Try again',
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(prepareRootTranslations);
  setUp(resetAudioCaptureCoordinatorForTest);

  void phone(WidgetTester t, Size size) {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
  }

  Widget host(Widget home) => MaterialApp(
    theme: OstinatoThemes.forBrightness(Brightness.light),
    locale: const Locale('en'),
    supportedLocales: appSupportedLocales,
    localizationsDelegates: appLocalizationsDelegates,
    home: home,
  );

  final lesson = V1Lesson.fromJson(
    jsonDecode(File('content/v1/gtr/gtr-s1-m02-02.json').readAsStringSync()),
  );

  testWidgets('stage root: every target is reached, order locked', (t) async {
    phone(t, const Size(390, 844));
    final rig = Rig05f();
    await t.pumpWidget(
      MaterialApp(
        theme: OstinatoThemes.forBrightness(Brightness.light),
        locale: localeForLanguageTag('en'),
        supportedLocales: appSupportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        home: StageHomeScreen(
          catalog: catalog05f(),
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
    _expectSurface('stage', await _walk(t), _stageOrder);
    await t.pumpWidget(const SizedBox());
    await t.runAsync(rig.audio.dispose);
  });

  testWidgets('practice screen: every target is reached, order locked', (
    t,
  ) async {
    phone(t, const Size(390, 844));
    final audio = AudioInputController(
      channel: FakeAudioCaptureChannel(),
      requestMicrophonePermission: () async => PermissionStatus.granted,
    );
    await t.pumpWidget(
      host(
        PracticeLoopScreen(
          lesson: lesson,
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
    _expectSurface('practice', await _walk(t), _practiceOrder);
    await t.pumpWidget(const SizedBox());
    await t.runAsync(audio.dispose);
  });

  testWidgets('result screen: every target is reached, order locked', (
    t,
  ) async {
    phone(t, const Size(420, 2400));
    final score = PracticeScore.parse('E2 F2 G2 F2 | E2 F2 G2 F2');
    final summary = PracticeRunSummary.of(
      score: score,
      outcomes: <NoteOutcome>[
        for (var i = 0; i < 8; i++)
          NoteOutcome(
            eventIndex: i,
            bar: score.events[i].bar,
            pass: 0,
            mark: i == 5 ? PracticeMark.differentNote : PracticeMark.correct,
            expectedMidi: score.events[i].midi,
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
    await t.pumpWidget(
      host(
        PracticeResultScreen(
          lesson: lesson,
          score: score,
          summary: summary,
          hasNextLesson: true,
          nextLessonOpened: true,
        ),
      ),
    );
    await t.pumpAndSettle();
    _expectSurface('result', await _walk(t), _resultOrder);
  });

  // SABOTAGE PROOF (in-test surfaces): the walker must report an unreachable
  // target and must see a reversed order. Both go through the same _walk.
  testWidgets('sabotage: a target that cannot take focus is reported', (
    t,
  ) async {
    await t.pumpWidget(
      MaterialApp(
        home: Material(
          child: Column(
            children: <Widget>[
              InkWell(
                key: const ValueKey<String>('a'),
                onTap: () {},
                child: const SizedBox(height: 48, width: 200),
              ),
              InkWell(
                key: const ValueKey<String>('b'),
                canRequestFocus: false,
                onTap: () {},
                child: const SizedBox(height: 48, width: 200),
              ),
            ],
          ),
        ),
      ),
    );
    final w = await _walk(t, max: 6);
    expect(w.unreached, hasLength(1));
    expect(w.unreached.single, contains('key=b'));
  });

  testWidgets('sabotage: a card that cannot take focus is reported even with '
      'a focusable button inside it', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: Material(
          child: InkWell(
            key: const ValueKey<String>('card'),
            canRequestFocus: false,
            onTap: () {},
            child: Center(
              child: ElevatedButton(
                key: const ValueKey<String>('inner'),
                onPressed: () {},
                child: const Text('inner'),
              ),
            ),
          ),
        ),
      ),
    );
    final w = await _walk(t, max: 6);
    expect(w.unreached, hasLength(1));
    expect(w.unreached.single, contains('key=card'));
  });

  testWidgets('sabotage: a reversed numeric focus order is seen', (t) async {
    Widget item(String k, double order) => FocusTraversalOrder(
      order: NumericFocusOrder(order),
      child: InkWell(
        key: ValueKey<String>(k),
        onTap: () {},
        child: const SizedBox(height: 48, width: 200),
      ),
    );
    await t.pumpWidget(
      MaterialApp(
        home: Material(
          child: FocusTraversalGroup(
            policy: OrderedTraversalPolicy(),
            child: Column(
              children: <Widget>[item('first', 2), item('second', 1)],
            ),
          ),
        ),
      ),
    );
    final w = await _walk(t, max: 6);
    expect(
      <String>[for (final s in w.stops) s.label],
      <String>['second', 'first'],
    );
  });
}
