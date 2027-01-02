// OST-274 — the keyboard focus ring (3 px, drawn INSIDE the item, OST-098 D5)
// must not cover the neighbouring text. Five surfaces had 0 px between the
// item's edge and its content, so the ring painted over the first/last glyphs:
// the ghost level rows (tool shelf), the "other practice" rows, the device and
// settings exit rows, the path lesson rows and the calibration link.
//
// The fix is horizontal only: the item grows outward by [bleed] px on the left
// and right while its content stays on the very same pixels (nothing moves,
// nothing re-wraps). Vertically the rows touch, so nothing grows vertically.
//
// What is measured here (light theme, 390x844, `en`; the gap also in `ar`):
//  - GAP: content edge to the ring's inner edge is >= 2 px on both sides;
//  - NOTHING MOVED: the content rectangle and the item's top/bottom are the
//    bare values measured before the fix (OST-274 measurement log);
//  - TOUCH: every point of the item's old rectangle still reaches the InkWell;
//  - SEMANTICS: same node count and labels; the node grows at most 2*bleed
//    horizontally, never vertically, so neighbours never overlap vertically.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_theme.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/audio/audio_capture_channel.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/practice/loop/practice_loop_screen.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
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
import 'support/localized_widget_ready.dart';
import 'support/ux_05f_rig.dart';

/// The ring's width (design/widgets.dart FocusRing) and the gap the ticket asks
/// for between the ring's inner edge and the content.
const double _ring = 3;
const double _minGap = 2;
const double _eps = 0.01;

typedef _Booted = ({Finder ink, Future<void> Function() down});

/// A rectangle as the OST-274 measurement log printed it (left, top, right,
/// bottom).
Rect _r(double l, double t, double r, double b) => Rect.fromLTRB(l, t, r, b);

/// Bare values BEFORE the fix (olcum-1.log, light, 390x844, `en`): the item
/// (`ink`) and the union of its Text/Icon descendants (`content`).
class _Bare {
  const _Bare(this.ink, this.content);
  final Rect ink;
  final Rect content;
}

final Map<String, _Bare> _bare = <String, _Bare>{
  'ghost': _Bare(_r(16, 503, 374, 551), _r(16, 517, 374, 537)),
  // Two rows (48 each) lower since the voice course and the piano course have
  // their rows above it; size and claims are the same.
  'other': _Bare(_r(16, 628.6, 374, 676.6), _r(16, 640.6, 374, 664.6)),
  'device': _Bare(_r(16, 591.6, 374, 639.6), _r(16, 603.6, 374, 627.6)),
  // YENİ-31 (yazı 9.5/11.5 → 12 sp): yalnız taban sayıları yeniden ölçüldü;
  // tolerans ve iddialar aynı. path: satır 3 px aşağı, içerik 3 px uzun.
  // calibration: rozet artık etiketin altında, satır sonunda (12 sp'de yan
  // yana sığmıyor).
  'path': _Bare(_r(16, 594.6, 374, 642.6), _r(16, 598.6, 367.8, 635.6)),
  'calibration': _Bare(_r(95, 838, 363, 886), _r(95, 853.5, 363, 870.5)),
};

Widget _host(Widget home, {String locale = 'en'}) => MaterialApp(
  theme: OstinatoThemes.forBrightness(Brightness.light),
  locale: Locale(locale),
  supportedLocales: appSupportedLocales,
  localizationsDelegates: appLocalizationsDelegates,
  home: home,
);

void _phone(WidgetTester t) {
  t.view.physicalSize = const Size(390, 844);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
}

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 3; i++) {
    await t.runAsync(() => Future<void>.delayed(Duration.zero));
    await t.pump(const Duration(milliseconds: 500));
  }
  await settleLayerLoads(t);
}

Finder _inkIn(String key) =>
    find.descendant(of: find.byKey(Key(key)), matching: find.byType(InkWell));

/// Union of the Text and Icon rectangles under [ink].
Rect _content(WidgetTester t, Finder ink) {
  Rect? u;
  void take(Finder f) {
    for (final e in f.evaluate()) {
      final r = t.getRect(find.byElementPredicate((x) => identical(x, e)));
      u = u == null ? r : u!.expandToInclude(r);
    }
  }

  take(find.descendant(of: ink, matching: find.byType(Text)));
  take(find.descendant(of: ink, matching: find.byType(Icon)));
  return u!;
}

Future<_Booted> _bootGhost(WidgetTester t, String locale) async {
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
      locale: locale,
    ),
  );
  await t.pump();
  return (
    ink: _inkIn('ghost-level-recall'),
    down: () async {
      await t.pumpWidget(const SizedBox());
      await t.runAsync(rig.audio.dispose);
    },
  );
}

Future<Rig05f> _bootStage(
  WidgetTester t,
  String locale,
  String handle,
  String inside,
) async {
  _phone(t);
  final rig = Rig05f();
  await t.pumpWidget(
    MaterialApp(
      theme: OstinatoThemes.forBrightness(Brightness.light),
      locale: localeForLanguageTag(locale),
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
    languageTag: locale,
    anchor: find.byType(StageHomeScreen),
    reason: locale,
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

Future<void> Function() _downStage(WidgetTester t, Rig05f rig) => () async {
  await t.pumpWidget(const SizedBox());
  await t.runAsync(rig.audio.dispose);
};

Future<_Booted> _bootOther(WidgetTester t, String locale) async {
  final rig = await _bootStage(
    t,
    locale,
    'stage-handle-other',
    'stage-other-scroll',
  );
  return (
    ink: find.byKey(const Key('stage-tuner-entry')),
    down: _downStage(t, rig),
  );
}

Future<_Booted> _bootDevice(WidgetTester t, String locale) async {
  final rig = await _bootStage(
    t,
    locale,
    'stage-handle-setup',
    'stage-device-layer',
  );
  return (
    ink: find.byKey(const Key('stage-device-settings')),
    down: _downStage(t, rig),
  );
}

Future<_Booted> _bootPath(WidgetTester t, String locale) async {
  final rig = await _bootStage(
    t,
    locale,
    'stage-handle-path',
    'stage-path-scroll',
  );
  final row = find.byWidgetPredicate((w) {
    final k = w.key;
    return k is ValueKey<String> && k.value.startsWith('stage-path-lesson-');
  });
  return (
    ink: find.ancestor(of: row, matching: find.byType(InkWell)).first,
    down: _downStage(t, rig),
  );
}

Future<_Booted> _bootCalibration(WidgetTester t, String locale) async {
  _phone(t);
  final audio = AudioInputController(
    channel: FakeAudioCaptureChannel(),
    requestMicrophonePermission: () async => PermissionStatus.granted,
  );
  await t.pumpWidget(
    _host(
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
      locale: locale,
    ),
  );
  await t.pumpAndSettle();
  return (
    ink: find.ancestor(
      of: find.byKey(const Key('practice-calibration-badge')),
      matching: find.byType(InkWell),
    ),
    down: () async {
      await t.pumpWidget(const SizedBox());
      await t.runAsync(audio.dispose);
    },
  );
}

final Map<String, Future<_Booted> Function(WidgetTester, String)> _surfaces =
    <String, Future<_Booted> Function(WidgetTester, String)>{
      'ghost': _bootGhost,
      'other': _bootOther,
      'device': _bootDevice,
      'path': _bootPath,
      'calibration': _bootCalibration,
    };

/// Surfaces whose content fills the item edge to edge (both gaps are equal by
/// construction); the path row has a trailing slack of its own.
const Set<String> _symmetric = <String>{
  'ghost',
  'other',
  'device',
  'calibration',
};

/// True when a pointer at [p] reaches [ink]'s render object.
bool _reaches(WidgetTester t, Finder ink, Offset p) {
  final result = HitTestResult();
  t.binding.hitTestInView(result, p, t.view.viewId);
  final ro = t.element(ink).renderObject;
  return result.path.any((e) => e.target == ro);
}

int _semanticsCount(WidgetTester t) {
  var n = 0;
  void walk(SemanticsNode node) {
    n++;
    node.visitChildren((c) {
      walk(c);
      return true;
    });
  }

  // ignore: deprecated_member_use
  walk(t.binding.pipelineOwner.semanticsOwner!.rootSemanticsNode!);
  return n;
}

Rect _globalRect(SemanticsNode node) {
  var m = Matrix4.identity();
  for (SemanticsNode? n = node; n != null; n = n.parent) {
    if (n.transform != null) m = n.transform! * m;
  }
  return MatrixUtils.transformRect(m, node.rect);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(prepareRootTranslations);
  setUp(resetAudioCaptureCoordinatorForTest);

  for (final locale in <String>['en', 'ar']) {
    for (final name in _surfaces.keys) {
      testWidgets('$name ($locale): ring leaves >= $_minGap px to the content '
          'on both sides', (t) async {
        final b = await _surfaces[name]!(t, locale);
        final ink = t.getRect(b.ink);
        final content = _content(t, b.ink);
        final gapL = content.left - (ink.left + _ring);
        final gapR = (ink.right - _ring) - content.right;
        expect(
          gapL,
          greaterThanOrEqualTo(_minGap - _eps),
          reason: '$name/$locale ring inner edge to content, left',
        );
        expect(
          gapR,
          greaterThanOrEqualTo(_minGap - _eps),
          reason: '$name/$locale ring inner edge to content, right',
        );
        if (_symmetric.contains(name)) {
          expect(
            gapL,
            closeTo(gapR, _eps),
            reason: '$name/$locale: same gap on both sides (RTL included)',
          );
        }
        await b.down();
      });
    }
  }

  for (final name in _surfaces.keys) {
    final bare = _bare[name]!;
    testWidgets('$name: nothing moved (content, top and bottom as before)', (
      t,
    ) async {
      final b = await _surfaces[name]!(t, 'en');
      final ink = t.getRect(b.ink);
      final c = _content(t, b.ink);
      void near(double got, double want, String what) =>
          expect(got, closeTo(want, 0.15), reason: '$name $what');
      near(c.left, bare.content.left, 'content.left');
      near(c.top, bare.content.top, 'content.top');
      near(c.right, bare.content.right, 'content.right');
      near(c.bottom, bare.content.bottom, 'content.bottom');
      // Vertical lock: the item never grows up or down (rows are adjacent).
      near(ink.top, bare.ink.top, 'ink.top');
      near(ink.bottom, bare.ink.bottom, 'ink.bottom');
      await b.down();
    });

    testWidgets('$name: touch area is not smaller than before', (t) async {
      final b = await _surfaces[name]!(t, 'en');
      // Only the part of the old rectangle that is on the 390x844 screen can be
      // hit (the calibration link's bottom edge sits at 866).
      final o = bare.ink.intersect(const Rect.fromLTWH(0, 0, 390, 844));
      const inset = 0.5;
      final points = <Offset>[
        o.topLeft + const Offset(inset, inset),
        o.topRight + const Offset(-inset, inset),
        o.bottomLeft + const Offset(inset, -inset),
        o.bottomRight + const Offset(-inset, -inset),
        o.center,
        Offset(o.left + inset, o.center.dy),
        Offset(o.right - inset, o.center.dy),
        Offset(o.center.dx, o.top + inset),
        Offset(o.center.dx, o.bottom - inset),
      ];
      for (final p in points) {
        expect(_reaches(t, b.ink, p), isTrue, reason: '$name tap at $p');
      }
      await b.down();
    });
  }

  testWidgets('ghost rows: semantics tree keeps its nodes and labels; rows '
      'grow at most horizontally and never overlap vertically', (t) async {
    final handle = t.ensureSemantics();
    final b = await _bootGhost(t, 'en');
    // Whole-tree node count measured before the fix (this screen, `en`).
    expect(_semanticsCount(t), _ghostSemanticsNodes);
    final rects = <Rect>[];
    final labels = <String>[];
    for (final l in GhostLevel.values) {
      final node = t.getSemantics(find.byKey(Key('ghost-level-${l.name}')));
      labels.add(node.label);
      rects.add(_globalRect(node));
    }
    expect(labels.every((s) => s.isNotEmpty), isTrue);
    expect(labels.toSet().length, GhostLevel.values.length);
    expect(labels, _ghostLabels);
    for (var i = 0; i < rects.length; i++) {
      final r = rects[i];
      // Horizontal: at most `bleed` (5) px beyond the old rectangle each side.
      expect(r.left, lessThanOrEqualTo(16 + _eps));
      expect(r.left, greaterThanOrEqualTo(16 - 5 - _eps));
      expect(r.right, greaterThanOrEqualTo(374 - _eps));
      expect(r.right, lessThanOrEqualTo(374 + 5 + _eps));
      if (i > 0) {
        // Vertical: neighbours do not overlap.
        expect(r.top, greaterThanOrEqualTo(rects[i - 1].bottom - _eps));
      }
    }
    await b.down();
    handle.dispose();
  });
}

/// Measured on the code before the fix.
const int _ghostSemanticsNodes = 26;
const List<String> _ghostLabels = <String>[
  'Learning',
  'Reinforcing',
  'Recalling',
  'Independent',
];

final V1CourseCatalog _catalog = catalog05f();

/// The task text the bare values were measured with. The link stands below the
/// task, so a longer lesson text would move it; this test measures the ring.
const Map<String, String> _measuredTask = <String, String>{
  'en':
      'Play the five-note line twice along with the click. Start at ♩=50 and '
      'move up in steps of 5 to ♩=60.',
  'tr':
      "Beş notalık diziyi klikle birlikte iki kez çal. ♩=50'den başla, 5'er "
      "adımla ♩=60'a çık.",
};

final V1Lesson _lesson = () {
  final json =
      jsonDecode(File('content/v1/gtr/gtr-s1-m02-02.json').readAsStringSync())
          as Map<String, dynamic>;
  (json['practice'] as Map<String, dynamic>)['task'] = _measuredTask;
  return V1Lesson.fromJson(json);
}();
