// OST-097 (DEN-AE-14) — the three stage layers (Another practice, My path,
// Setup / Device): a screen-reader name and route scope, one visible Close
// button, and the stage below out of the focus order while a layer is open.
// Expected names are LITERAL for en and tr; Arabic only has to be non-empty
// and equal to what the layer shows.
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/design/glass_layer.dart';
import 'package:ostinato/app/design/ostinato_theme.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';
import 'package:ostinato/app/stage/listening_off_store.dart';
import 'package:ostinato/app/stage/stage_copy.dart';
import 'package:ostinato/app/stage/stage_home_screen.dart';
import 'package:ostinato/app/stage/stage_layer_chrome.dart';
import 'package:ostinato/app/ui_copy.dart';
import 'package:permission_handler/permission_handler.dart';

import 'support/localized_widget_ready.dart';
import 'support/slow_disk.dart';
import 'support/ux_05f_rig.dart';

/// (layer, handle key, a key inside the layer, the name the layer shows)
const _layers = <(String, String, String, UiCopy)>[
  ('other', 'stage-handle-other', 'stage-other-scroll', StageCopy.handleOther),
  ('path', 'stage-handle-path', 'stage-path-scroll', StageCopy.handlePath),
  ('setup', 'stage-handle-setup', 'stage-device-layer', StageCopy.deviceTitle),
];

const _en = <String, String>{
  'other': 'Another practice',
  'path': 'My path',
  'setup': 'Setup and device',
};
const _tr = <String, String>{
  'other': 'Başka çalış',
  'path': 'Yolum',
  'setup': 'Kurulum ve cihaz',
};

Future<void> _boot(
  WidgetTester t,
  Rig05f rig,
  V1CourseCatalog catalog, {
  required String tag,
}) async {
  t.view.physicalSize = const Size(390, 844);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(
    MaterialApp(
      theme: ostinatoTheme(),
      locale: localeForLanguageTag(tag),
      supportedLocales: appSupportedLocales,
      localizationsDelegates: appLocalizationsDelegates,
      home: StageHomeScreen(
        catalog: catalog,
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
    languageTag: tag,
    anchor: find.byType(StageHomeScreen),
    reason: tag,
  );
  for (var i = 0; i < 6; i++) {
    await t.pump();
  }
}

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 3; i++) {
    await t.runAsync(() => Future<void>.delayed(Duration.zero));
    await t.pump(const Duration(milliseconds: 500));
  }
  await settleLayerLoads(t);
}

Future<void> _open(WidgetTester t, String handle, String inside) async {
  await t.tap(find.byKey(Key(handle)));
  await _settle(t);
  expect(find.byKey(Key(inside)), findsOneWidget, reason: handle);
}

List<SemanticsNode> _allNodes(WidgetTester t) {
  final out = <SemanticsNode>[];
  void walk(SemanticsNode n) {
    out.add(n);
    n.visitChildren((c) {
      walk(c);
      return true;
    });
  }

  // ignore: deprecated_member_use
  walk(t.binding.pipelineOwner.semanticsOwner!.rootSemanticsNode!);
  return out;
}

List<SemanticsNode> _withLabel(WidgetTester t, String label) => [
  for (final n in _allNodes(t))
    if (!n.flagsCollection.isHidden && n.label == label) n,
];

bool _inside(Element e, Element ancestor) {
  var found = false;
  e.visitAncestorElements((a) {
    if (identical(a, ancestor)) {
      found = true;
      return false;
    }
    return true;
  });
  return found;
}

String _closeLabel(WidgetTester t) => MaterialLocalizations.of(
  t.element(find.byType(StageHomeScreen)),
).closeButtonLabel;

String _shownName(WidgetTester t, UiCopy copy) =>
    uiText(t.element(find.byType(StageHomeScreen)), copy);

/// Focusable nodes (not scopes) that are not part of the open layer.
List<FocusNode> _focusableBelow(WidgetTester t) {
  final layers = find.byType(GlassLayer).evaluate().toList();
  return [
    for (final n in FocusManager.instance.rootScope.traversalDescendants)
      if (n is! FocusScopeNode &&
          n.context != null &&
          !layers.any((l) => _inside(n.context! as Element, l)))
        n,
  ];
}

bool _focusIsInLayer(WidgetTester t) {
  final focus = FocusManager.instance.primaryFocus;
  final ctx = focus?.context;
  if (ctx == null) return false;
  return find
      .byType(GlassLayer)
      .evaluate()
      .any((l) => _inside(ctx as Element, l));
}

void main() {
  late V1CourseCatalog catalog;
  setUpAll(() async {
    catalog = catalog05f();
    await prepareRootTranslations();
  });
  setUp(resetAudioCaptureCoordinatorForTest);

  Future<void> down(WidgetTester t, Rig05f rig) async {
    await t.pumpWidget(const SizedBox());
    await t.runAsync(rig.audio.dispose);
  }

  for (final tag in const ['en', 'tr', 'ar']) {
    for (final (layer, handle, inside, copy) in _layers) {
      group('$layer layer · $tag', () {
        testWidgets('a name and a route scope: scopesRoute + namesRoute + the '
            'shown title', (t) async {
          final sem = t.ensureSemantics();
          final rig = Rig05f();
          await _boot(t, rig, catalog, tag: tag);
          await _open(t, handle, inside);
          final shown = _shownName(t, copy);
          expect(shown, isNotEmpty);
          if (tag == 'en') expect(shown, _en[layer]);
          if (tag == 'tr') expect(shown, _tr[layer]);
          final named = [
            for (final n in _allNodes(t))
              if (!n.flagsCollection.isHidden &&
                  n.flagsCollection.scopesRoute &&
                  n.flagsCollection.namesRoute)
                n,
          ];
          expect(named, hasLength(1), reason: 'one named route scope');
          expect(named.single.label, shown);
          sem.dispose();
          await down(t, rig);
        });

        testWidgets('one visible Close: >= 48x48, a button, labelled with the '
            'platform "Close", the only accessible Close', (t) async {
          final sem = t.ensureSemantics();
          final rig = Rig05f();
          await _boot(t, rig, catalog, tag: tag);
          await _open(t, handle, inside);
          final close = find.byKey(const Key('stage-layer-close'));
          expect(close, findsOneWidget);
          final size = t.getSize(close);
          expect(size.width, greaterThanOrEqualTo(48));
          expect(size.height, greaterThanOrEqualTo(48));
          final screen = Offset.zero & const Size(390, 844);
          expect(screen.contains(t.getCenter(close)), isTrue);
          final label = _closeLabel(t);
          expect(label, isNotEmpty);
          if (tag == 'en') expect(label, 'Close');
          if (tag == 'tr') expect(label, 'Kapat');
          final node = t.getSemantics(close);
          expect(node.flagsCollection.isButton, isTrue);
          expect(node.label, label);
          expect(
            node.getSemanticsData().hasAction(SemanticsAction.tap),
            isTrue,
          );
          expect(
            _withLabel(t, label),
            hasLength(1),
            reason: 'exactly one accessible Close, and it is the visible one',
          );
          expect(find.byIcon(Icons.close), findsOneWidget);
          sem.dispose();
          await down(t, rig);
        });

        testWidgets('Close closes the layer and the focus returns to its '
            'handle', (t) async {
          final rig = Rig05f();
          await _boot(t, rig, catalog, tag: tag);
          await _open(t, handle, inside);
          await t.tap(find.byKey(const Key('stage-layer-close')));
          await _settle(t);
          expect(find.byKey(Key(inside)), findsNothing);
          expect(find.byType(GlassLayer), findsNothing);
          final node = t.widget<OutlinedButton>(find.byKey(Key(handle)));
          expect(node.focusNode!.hasPrimaryFocus, isTrue);
          await down(t, rig);
        });

        testWidgets('the stage below takes no focus while the layer is open '
            '(and Tab stays in the layer)', (t) async {
          final rig = Rig05f();
          await _boot(t, rig, catalog, tag: tag);
          await _open(t, handle, inside);
          expect(find.byKey(const Key('stage-handle-path')), findsOneWidget);
          expect(
            _focusableBelow(t),
            isEmpty,
            reason: 'no focusable node outside the layer',
          );
          expect(_focusIsInLayer(t), isTrue, reason: 'focus opened in layer');
          final closeButton = t.widget<IconButton>(
            find.descendant(
              of: find.byKey(const Key('stage-layer-close')),
              matching: find.byType(IconButton),
            ),
          );
          expect(
            closeButton.focusNode!.hasPrimaryFocus,
            isFalse,
            reason: 'a layer opens on its first real item, not on Close',
          );
          for (var i = 0; i < 12; i++) {
            await t.sendKeyEvent(LogicalKeyboardKey.tab);
            await t.pump();
            expect(
              _focusIsInLayer(t),
              isTrue,
              reason: 'Tab #$i left the layer',
            );
          }
          await down(t, rig);
        });

        testWidgets(
          'tap-target and label guidelines hold with the layer open',
          (t) async {
            final sem = t.ensureSemantics();
            final rig = Rig05f();
            await _boot(t, rig, catalog, tag: tag);
            await _open(t, handle, inside);
            await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
            await expectLater(t, meetsGuideline(androidTapTargetGuideline));
            await expectLater(t, meetsGuideline(iOSTapTargetGuideline));
            sem.dispose();
            await down(t, rig);
          },
        );
      });
    }
  }

  testWidgets('the chrome: Close is on the end side (mirrors in Arabic)', (
    t,
  ) async {
    Future<double> closeCentreFraction(String tag) async {
      final rig = Rig05f();
      await _boot(t, rig, catalog, tag: tag);
      await _open(t, 'stage-handle-other', 'stage-other-scroll');
      final x = t.getCenter(find.byKey(const Key('stage-layer-close'))).dx;
      await down(t, rig);
      return x / 390;
    }

    expect(await closeCentreFraction('en'), greaterThan(0.5));
    expect(await closeCentreFraction('ar'), lessThan(0.5));
  });

  testWidgets('StageLayerChrome alone: name, scope and Close wiring', (
    t,
  ) async {
    final sem = t.ensureSemantics();
    final scope = FocusScopeNode();
    final closeFocus = FocusNode();
    addTearDown(scope.dispose);
    addTearDown(closeFocus.dispose);
    var closed = 0;
    await t.pumpWidget(
      MaterialApp(
        home: Material(
          child: SizedBox(
            height: 300,
            child: StageLayerChrome(
              name: 'Layer name',
              onClose: () => closed++,
              scope: scope,
              closeFocus: closeFocus,
              child: const Text('body'),
            ),
          ),
        ),
      ),
    );
    final root = t.getSemantics(find.byKey(const Key('stage-layer-root')));
    expect(root.label, 'Layer name');
    expect(root.flagsCollection.scopesRoute, isTrue);
    expect(root.flagsCollection.namesRoute, isTrue);
    expect(root.getSemanticsData().hasAction(SemanticsAction.dismiss), isTrue);
    await t.tap(find.byKey(const Key('stage-layer-close')));
    expect(closed, 1);
    final close = t.getSemantics(find.byKey(const Key('stage-layer-close')));
    // ignore: deprecated_member_use
    final owner = t.binding.pipelineOwner.semanticsOwner!;
    owner.performAction(close.id, SemanticsAction.tap);
    owner.performAction(close.id, SemanticsAction.dismiss);
    owner.performAction(root.id, SemanticsAction.dismiss);
    expect(closed, 4);
    sem.dispose();
  });
}
