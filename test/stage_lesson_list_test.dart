// OST-168 (karar H-17): on the stage, the "My path" lesson rows lead somewhere.
// An OPEN row is a named button (>= 48 dp) that opens the guitar lesson list
// (`V1PracticeListScreen`, the same list the library path uses); back returns
// to the stage. A LOCKED row is not a button (no dead button) and reads as
// locked to a screen reader. No new string: the row keeps its own label.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/design/app_scope.dart' as scope;
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_course_copy.dart';
import 'package:ostinato/app/practice/loop/v1_practice_list_screen.dart';
import 'package:ostinato/app/stage/stage_home_screen.dart';

import 'support/localized_widget_ready.dart';
import 'support/practice_host.dart';
import 'support/slow_disk.dart';
import 'support/ux_05f_rig.dart';

void main() {
  late final catalog = catalog05f();
  late ContentRepository repo;
  late CueTextResolver cueText;

  setUpAll(() async {
    await prepareRootTranslations();
    repo = await ContentRepository.load();
    cueText = await CueTextResolver.load();
  });
  setUp(resetAudioCaptureCoordinatorForTest);

  Widget stage(Rig05f rig) => practiceHost(
    scope.ContentRepositoryScope(
      repo: repo,
      cueText: cueText,
      child: StageHomeScreen(
        catalog: catalog,
        progressFactory: (_) => Mem05f(),
        checksFactory: (_) => Checks05f(),
        controllerFactory: rig.factory,
        seed: 1,
        tunerOpener: (_) async {},
        weeklyGoalLoader: () async => null,
      ),
    ),
  );

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 6; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Finder row(String id) =>
      find.byKey(Key('stage-path-lesson-$id'), skipOffstage: false);

  /// Units are expansion tiles; only the learner's next unit starts open.
  Future<void> expand(WidgetTester t, V1CourseUnit u) async {
    final title = find.byKey(Key('stage-path-unit-title-${u.id}'));
    await t.ensureVisible(title);
    await t.pump();
    await t.tap(title);
    await t.pump(const Duration(milliseconds: 400));
  }

  V1CourseLesson firstOpen() => catalog.units.first.lessons.first;

  Future<void> openPath(WidgetTester t, Rig05f rig) async {
    t.view.physicalSize = const Size(420, 1800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(stage(rig));
    await settle(t);
    await settleStageLoad(t);
    await t.tap(find.byKey(const Key('stage-handle-path')));
    await settle(t);
    await waitFor(
      t,
      find.byKey(const Key('stage-path-layer')),
      what: 'the path layer to open',
    );
    expect(find.byKey(const Key('stage-path-layer')), findsOneWidget);
    // The rows appear when the layer's own load is done; wait for that (real
    // time, bounded), not for a fixed number of rounds.
    for (var i = 0; i < 120 && row(firstOpen().id).evaluate().isEmpty; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(
      row(firstOpen().id),
      findsOneWidget,
      reason: 'expected the path rows within ~12 s of real time',
    );
  }

  V1CourseUnit lockedUnit() =>
      catalog.units.firstWhere((u) => u.requiredGateIds.isNotEmpty);

  V1CourseLesson firstLocked() => lockedUnit().lessons.first;

  testWidgets('open row: stage -> path -> row -> lesson list -> back to the '
      'stage', (t) async {
    final rig = Rig05f();
    await openPath(t, rig);
    await t.ensureVisible(row(firstOpen().id));
    await t.pump();
    await t.tap(row(firstOpen().id));
    await settle(t);
    expect(find.byType(V1PracticeListScreen), findsOneWidget);
    expect(
      find.byKey(const Key('stage-path-layer')),
      findsNothing,
      reason: 'the layer closes behind the list',
    );
    await t.binding.handlePopRoute();
    await settle(t);
    expect(find.byType(V1PracticeListScreen), findsNothing);
    expect(find.byKey(const Key('stage-home')), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.runAsync(rig.audio.dispose);
  });

  testWidgets('open row is a named button of at least 48 dp', (t) async {
    final sem = t.ensureSemantics();
    final rig = Rig05f();
    await openPath(t, rig);
    await t.ensureVisible(row(firstOpen().id));
    await t.pump();
    final node = t.getSemantics(row(firstOpen().id));
    expect(node.flagsCollection.isButton, isTrue);
    expect(
      node.label,
      contains(firstOpen().lesson.title.of(t.element(row(firstOpen().id)))),
    );
    expect(t.getSize(row(firstOpen().id)).height, greaterThanOrEqualTo(48));
    sem.dispose();
    await t.pumpWidget(const SizedBox());
    await t.runAsync(rig.audio.dispose);
  });

  testWidgets('locked row: not a button, read as locked', (t) async {
    final sem = t.ensureSemantics();
    final rig = Rig05f();
    await openPath(t, rig);
    await expand(t, lockedUnit());
    await t.ensureVisible(row(firstLocked().id));
    await t.pump();
    final node = t.getSemantics(row(firstLocked().id));
    expect(node.flagsCollection.isButton, isFalse);
    expect(node.label, contains(V1CourseCopy.statusLocked.$1));
    sem.dispose();
    await t.pumpWidget(const SizedBox());
    await t.runAsync(rig.audio.dispose);
  });

  testWidgets('no dead button: every path row is a button exactly when it is '
      'not locked', (t) async {
    final sem = t.ensureSemantics();
    final rig = Rig05f();
    await openPath(t, rig);
    await expand(t, lockedUnit());
    var buttons = 0;
    var plain = 0;
    for (final l in catalog.lessons) {
      final f = row(l.id);
      if (f.evaluate().isEmpty) continue;
      await t.ensureVisible(f);
      await t.pump();
      final node = t.getSemantics(f);
      final locked = node.label.contains(V1CourseCopy.statusLocked.$1);
      expect(node.flagsCollection.isButton, !locked, reason: l.id);
      locked ? plain++ : buttons++;
    }
    expect(buttons, greaterThan(0));
    expect(plain, greaterThan(0));
    sem.dispose();
    await t.pumpWidget(const SizedBox());
    await t.runAsync(rig.audio.dispose);
  });

  testWidgets('a quick second tap does not push a second lesson list', (
    t,
  ) async {
    final rig = Rig05f();
    await openPath(t, rig);
    await t.ensureVisible(row(firstOpen().id));
    await t.pump();
    // Two taps inside one frame: no rebuild between them.
    await t.tap(row(firstOpen().id));
    await t.tap(row(firstOpen().id));
    await settle(t);
    await t.binding.handlePopRoute();
    await settle(t);
    expect(
      find.byType(V1PracticeListScreen, skipOffstage: false),
      findsNothing,
    );
    expect(find.byKey(const Key('stage-home')), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await t.runAsync(rig.audio.dispose);
  });
}
