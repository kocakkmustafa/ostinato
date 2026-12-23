// OST-098 D3 — the stage layers answer the keyboard: Esc (DismissIntent) closes
// the open layer, focus goes back to its handle, Tab / Shift+Tab never leave
// it, and the touch paths (visible Close, scrim) are unchanged. Esc with no
// layer open does nothing and never closes another open route.
import 'package:flutter/material.dart';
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
import 'package:ostinato/app/stage/stage_home_screen.dart';
import 'package:permission_handler/permission_handler.dart';

import 'support/slow_disk.dart' show settleLayerLoads, settleStageLoad;
import 'support/localized_widget_ready.dart';
import 'support/ux_05f_rig.dart';

/// (layer, handle key, a key inside the layer)
const _layers = <(String, String, String)>[
  ('other', 'stage-handle-other', 'stage-other-scroll'),
  ('path', 'stage-handle-path', 'stage-path-scroll'),
  ('setup', 'stage-handle-setup', 'stage-device-layer'),
];

Future<void> _boot(WidgetTester t, Rig05f rig, V1CourseCatalog catalog) async {
  t.view.physicalSize = const Size(390, 844);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(
    MaterialApp(
      theme: ostinatoTheme(),
      locale: localeForLanguageTag('en'),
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
    languageTag: 'en',
    anchor: find.byType(StageHomeScreen),
    reason: 'en',
  );
  for (var i = 0; i < 6; i++) {
    await t.pump();
  }
  await settleStageLoad(t);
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

bool _focusIsInLayer(WidgetTester t) {
  final ctx = FocusManager.instance.primaryFocus?.context;
  if (ctx == null) return false;
  return find
      .byType(GlassLayer)
      .evaluate()
      .any((l) => _inside(ctx as Element, l));
}

Future<void> _esc(WidgetTester t) async {
  await t.sendKeyEvent(LogicalKeyboardKey.escape);
  await _settle(t);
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

  for (final (layer, handle, inside) in _layers) {
    group('$layer layer', () {
      testWidgets('Esc with focus inside the open layer closes it', (t) async {
        final rig = Rig05f();
        await _boot(t, rig, catalog);
        await _open(t, handle, inside);
        expect(_focusIsInLayer(t), isTrue, reason: 'focus opened in layer');
        await _esc(t);
        expect(
          find.byKey(Key(inside)),
          findsNothing,
          reason: 'Esc did nothing',
        );
        expect(find.byType(GlassLayer), findsNothing);
        // Only the layer closed: the stage itself is still there.
        expect(find.byType(StageHomeScreen), findsOneWidget);
        await down(t, rig);
      });

      testWidgets('after Esc the focus is back on the layer handle', (t) async {
        final rig = Rig05f();
        await _boot(t, rig, catalog);
        await _open(t, handle, inside);
        await _esc(t);
        expect(find.byType(GlassLayer), findsNothing);
        final node = t.widget<OutlinedButton>(find.byKey(Key(handle)));
        expect(node.focusNode!.hasPrimaryFocus, isTrue);
        await down(t, rig);
      });

      testWidgets('Tab and Shift+Tab never leave an open layer', (t) async {
        final rig = Rig05f();
        await _boot(t, rig, catalog);
        await _open(t, handle, inside);
        for (var i = 0; i < 10; i++) {
          await t.sendKeyEvent(LogicalKeyboardKey.tab);
          await t.pump();
          expect(_focusIsInLayer(t), isTrue, reason: 'Tab #$i left the layer');
        }
        for (var i = 0; i < 10; i++) {
          await t.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
          await t.sendKeyEvent(LogicalKeyboardKey.tab);
          await t.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
          await t.pump();
          expect(
            _focusIsInLayer(t),
            isTrue,
            reason: 'Shift+Tab #$i left the layer',
          );
        }
        await down(t, rig);
      });

      testWidgets('the visible Close and the scrim still close it by touch', (
        t,
      ) async {
        final rig = Rig05f();
        await _boot(t, rig, catalog);
        await _open(t, handle, inside);
        await t.tap(find.byKey(const Key('stage-layer-close')));
        await _settle(t);
        expect(find.byType(GlassLayer), findsNothing);
        await _open(t, handle, inside);
        await t.tapAt(const Offset(195, 20));
        await _settle(t);
        expect(find.byType(GlassLayer), findsNothing, reason: 'scrim tap');
        await down(t, rig);
      });
    });
  }

  testWidgets('Esc with no layer open does nothing and closes no other route', (
    t,
  ) async {
    final rig = Rig05f();
    await _boot(t, rig, catalog);
    // Focus on a handle with no layer open: Esc changes nothing on the stage.
    final handleNode = t
        .widget<OutlinedButton>(find.byKey(const Key('stage-handle-path')))
        .focusNode!;
    handleNode.requestFocus();
    await t.pump();
    expect(handleNode.hasPrimaryFocus, isTrue);
    await _esc(t);
    expect(find.byType(StageHomeScreen), findsOneWidget);
    expect(find.byType(GlassLayer), findsNothing);
    expect(handleNode.hasPrimaryFocus, isTrue, reason: 'Esc moved focus');
    // Positive control: a dismissible dialog IS closed by Esc (Esc reaches
    // dialogs normally, with no layer open).
    final context = t.element(find.byType(StageHomeScreen));
    showDialog<void>(
      context: context,
      builder: (_) => const AlertDialog(content: Text('dismissible')),
    );
    await _settle(t);
    expect(find.text('dismissible'), findsOneWidget);
    await _esc(t);
    expect(find.text('dismissible'), findsNothing, reason: 'Esc must reach it');
    // A dialog that Esc must not dismiss (barrierDismissible false), open on
    // top of the stage while no layer is open.
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const AlertDialog(content: Text('other-route')),
    );
    await _settle(t);
    expect(find.text('other-route'), findsOneWidget);
    await _esc(t);
    expect(find.text('other-route'), findsOneWidget, reason: 'Esc closed it');
    expect(find.byType(StageHomeScreen), findsOneWidget);
    expect(find.byType(GlassLayer), findsNothing);
    expect(t.takeException(), isNull);
    await down(t, rig);
  });
}
