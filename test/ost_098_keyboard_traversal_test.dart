// OST-098 · external keyboard: the root shell, the lesson list, the setup
// wizard (before practice) and the stage home each own a FocusTraversalGroup
// with a reading-order policy, so Tab walks them top to bottom and Enter
// presses the focused button. Not verified on a device (a real keyboard: H1).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/design/ostinato_theme.dart';
import 'package:ostinato/app/practice/loop/v1_practice_list_screen.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';
import 'package:ostinato/app/practice/setup/setup_wizard_screen.dart';
import 'package:ostinato/app/stage/listening_off_store.dart';
import 'package:ostinato/app/stage/stage_home_screen.dart';
import 'package:permission_handler/permission_handler.dart';

import 'support/practice_host.dart';
import 'support/ux_05f_rig.dart';

void _phone(WidgetTester t) {
  t.view.physicalSize = const Size(390, 1200);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
}

/// The screen's own group (the app's default group sits above the screen).
Finder _groupIn(Type screen) => find.descendant(
  of: find.byType(screen),
  matching: find.byWidgetPredicate(
    (w) => w is FocusTraversalGroup && w.policy is ReadingOrderTraversalPolicy,
  ),
);

/// Whether the focused node belongs to the widget [target] (or inside it).
bool _focusIn(Finder target) {
  final ctx = FocusManager.instance.primaryFocus?.context;
  if (ctx == null) return false;
  var found = false;
  ctx.visitAncestorElements((e) {
    if (target.evaluate().contains(e)) found = true;
    return !found;
  });
  return found || target.evaluate().any((e) => e == ctx);
}

void main() {
  testWidgets('root shell wraps every route in a reading-order group', (
    t,
  ) async {
    await t.pumpWidget(
      MaterialApp(
        builder: ostinatoAppBuilder,
        home: const Scaffold(body: Text('home')),
      ),
    );
    final groups = find.ancestor(
      of: find.byType(Navigator),
      matching: find.byType(FocusTraversalGroup),
    );
    // The framework's two groups (baseline 2) plus the shell's own.
    expect(groups.evaluate().length, 3);
  });

  testWidgets('setup wizard: own group, Tab order, Enter skips', (t) async {
    _phone(t);
    final store = MemorySetupProfileStore();
    await t.pumpWidget(practiceHost(SetupWizardScreen(store: store)));
    await t.pumpAndSettle();
    expect(_groupIn(SetupWizardScreen), findsOneWidget);
    final skip = find.byKey(const Key('setup-skip'));
    var stops = 0;
    for (; stops < 8 && !_focusIn(skip); stops++) {
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pump();
    }
    // Back button, then the buttons in reading order: skip is within a few.
    expect(_focusIn(skip), isTrue);
    expect(stops, lessThanOrEqualTo(4));
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pumpAndSettle();
    expect(store.profile.placement?.state, SetupStepState.skipped);
  });

  testWidgets('lesson list: own group and a first Tab stop', (t) async {
    _phone(t);
    await t.pumpWidget(
      practiceHost(
        V1PracticeListScreen(
          catalog: Future.value(catalog05f()),
          progressFactory: (_) => Mem05f(),
          checksFactory: (_) => Checks05f(),
          setupStore: MemorySetupProfileStore(),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(_groupIn(V1PracticeListScreen), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.pump();
    expect(_focusIn(find.byType(V1PracticeListScreen)), isTrue);
  });

  testWidgets('stage home: own group and a first Tab stop', (t) async {
    _phone(t);
    final rig = Rig05f();
    await t.pumpWidget(
      practiceHost(
        StageHomeScreen(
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
    for (var i = 0; i < 8; i++) {
      await t.pump();
    }
    expect(_groupIn(StageHomeScreen), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.pump();
    expect(_focusIn(find.byType(StageHomeScreen)), isTrue);
    await t.pumpWidget(const SizedBox());
    await t.runAsync(rig.audio.dispose);
  });
}
