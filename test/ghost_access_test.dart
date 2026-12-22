// O2-073: the fading guides are always there, with no switch in the build.
// The learner hides them and brings them back; Start and Stop are present,
// named, large enough and keep the focus at every level; also at large text
// and right to left. Plain practice has the "Fade the guides" panel, the stage
// has its own Help, rhythm-only lines have neither.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/audio/practice_audio_lease.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/practice/loop/ghost_screen.dart' as plain;
import 'package:ostinato/app/practice/loop/ghost_screen_copy.dart';
import 'package:ostinato/app/practice/loop/practice_loop_ghost_panel.dart';
import 'package:ostinato/app/practice/loop/practice_loop_screen.dart';
import 'package:ostinato/app/practice/loop/practice_result_screen.dart';
import 'package:ostinato/app/practice/loop/practice_session_controller.dart';
import 'package:ostinato/app/practice/loop/reference_listen.dart';
import 'package:ostinato/app/practice/loop/reference_listen_bar.dart';
import 'package:ostinato/app/practice/loop/v1_practice_catalog.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';
import 'package:ostinato/app/stage/ghost_policy.dart';
import 'package:ostinato/app/stage/ghost_store.dart';
import 'package:ostinato/app/stage/stage_home_screen.dart';
import 'package:ostinato/app/ui_copy.dart';
import 'package:permission_handler/permission_handler.dart';

import 'support/fake_practice_audio_port.dart';
import 'support/localized_widget_ready.dart';
import 'support/ux_05f_rig.dart';

const _start = Key('practice-start');
const _stop = Key('practice-stop');

final class _ReferencePort implements ReferencePlaybackPort {
  final PracticeAudioLease _lease = PracticeAudioLease(
    port: FakePracticeAudioPort(),
  );
  int openOutputs = 0;

  @override
  Future<String?> stage(Float32List samples, int sampleRate) async => 'clip';

  @override
  Future<PracticeAudioTicket?> open(String assetId) async {
    final opened = await _lease.acquire(
      PracticeAudioSide.output,
      context: _lease.captureContext(),
      assetId: assetId,
    );
    openOutputs++;
    return opened.ticket;
  }

  @override
  Future<void> release(PracticeAudioTicket ticket) async {
    openOutputs--;
    await _lease.release(ticket);
  }
}

V1Lesson _lesson(String id) => V1Lesson.fromJson(
  jsonDecode(File('content/v1/gtr/$id.json').readAsStringSync()),
);

void main() {
  final catalog = catalog05f();

  setUpAll(prepareRootTranslations);
  setUp(resetAudioCaptureCoordinatorForTest);

  Widget app(Widget home, String locale, double scale) => MaterialApp(
    locale: Locale(locale),
    supportedLocales: appSupportedLocales,
    localizationsDelegates: appLocalizationsDelegates,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(scale)),
      child: child!,
    ),
    home: home,
  );

  Widget practice(Rig05f rig, {String lesson = 'gtr-s1-m02-02'}) =>
      PracticeLoopScreen(
        lesson: _lesson(lesson),
        progress: Mem05f(),
        seed: 1,
        setupStore: MemorySetupProfileStore(),
        tuningCardSeen: true,
        controllerFactory: rig.factory,
      );

  Widget stage(Rig05f rig, GhostStore store) => StageHomeScreen(
    catalog: catalog,
    progressFactory: (_) => Mem05f(),
    checksFactory: (_) => Checks05f(),
    controllerFactory: rig.factory,
    seed: 1,
    setupStore: MemorySetupProfileStore(),
    micStatus: () async => PermissionStatus.granted,
    weeklyGoalLoader: () async => null,
    ghostStore: store,
  );

  Future<void> show(
    WidgetTester t,
    Widget home, {
    String locale = 'en',
    double scale = 1,
    Finder? anchor,
  }) async {
    await boot05f(t, app(home, locale, scale), size: const Size(390, 844));
    await waitForLocalizedFixture(
      t,
      languageTag: locale,
      anchor: anchor ?? find.byKey(_start),
      reason: 'screen',
    );
    for (var i = 0; i < 6; i++) {
      await t.pump();
    }
  }

  Future<void> tap(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pump();
    await t.tap(f);
    await t.pump();
    await t.pump();
  }

  /// Present, on screen after scrolling, >= 48 dp and a named button.
  Future<void> expectButton(
    WidgetTester t,
    Key key,
    UiCopy? name, {
    String? label,
  }) async {
    final f = find.byKey(key);
    await t.ensureVisible(f);
    await t.pump();
    expect(f.hitTestable(), findsOneWidget, reason: '$key');
    expect(t.getSize(f).height, greaterThanOrEqualTo(48), reason: '$key');
    expect(t.getSize(f).width, greaterThanOrEqualTo(48), reason: '$key');
    expect(
      t.getSemantics(f),
      isSemantics(
        label: label ?? uiText(t.element(f), name!),
        isButton: true,
        isEnabled: true,
        hasEnabledState: true,
        isFocusable: true,
        hasTapAction: true,
      ),
      reason: '$key',
    );
  }

  /// The run goes on until some notes were judged: a stop now has a result.
  Future<void> playSomeNotes(WidgetTester t, Rig05f rig) async {
    final c = rig.controller!;
    var at = rig.local;
    for (var i = 0; i < 120 && c.outcomes.length < 3; i++) {
      final x = Float64List(4800);
      for (var k = 0; k < x.length; k++) {
        x[k] = k.isEven ? .001 : -.001;
      }
      rig.channel.pushChunk(x, sampleRate: 48000, tNativeUs: at);
      at += 100000;
      rig.local = at;
      await t.pump();
      c.tick();
      await t.pump();
    }
    expect(c.outcomes, isNotEmpty);
  }

  bool focused(WidgetTester t, Key key) {
    final node = FocusManager.instance.primaryFocus;
    final context = node?.context;
    if (context == null) return false;
    var found = false;
    context.visitAncestorElements((e) {
      if (e.widget.key == key) found = true;
      return !found;
    });
    return found;
  }

  /// Moves the focus with Tab, as a keyboard or switch user does.
  Future<void> tabTo(WidgetTester t, Key key) async {
    for (var i = 0; i < 60 && !focused(t, key); i++) {
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pump();
    }
    expect(focused(t, key), isTrue, reason: 'Tab reaches $key');
  }

  for (final (tag, scale) in const [
    ('en', 1.0),
    ('en', 3.0),
    ('ar', 1.0),
    ('ar', 2.0),
  ]) {
    testWidgets('plain practice: hide and bring back, Start always there '
        '($tag, text x$scale)', (t) async {
      final semantics = t.ensureSemantics();
      final rig = Rig05f();
      await show(t, practice(rig), locale: tag, scale: scale);
      final start = localized(t.element(find.byKey(_start)), 'Start', 'Başlat');
      await expectButton(t, _start, null, label: start);

      // Off by default: nothing fades until the learner asks for it.
      final toggle = find.byKey(const Key('ghost-toggle'));
      await t.ensureVisible(toggle);
      await t.pump();
      expect(t.getSize(toggle).height, greaterThanOrEqualTo(48));
      expect(
        t.getSemantics(toggle),
        isSemantics(
          label: uiText(t.element(toggle), GhostScreenCopy.toggle),
          hasToggledState: true,
          isToggled: false,
          hasTapAction: true,
        ),
      );
      await tap(t, toggle);

      // Every level, through the panel's own state.
      PracticeGhostPanel panel() =>
          t.widget<PracticeGhostPanel>(find.byType(PracticeGhostPanel));
      for (final level in plain.GhostStage.values) {
        panel().onGhost(plain.GhostState(stage: level));
        await t.pump();
        final shown = plain.GhostScreenPolicy.guidesFor(level);
        final hidden = find.byKey(const Key('ghost-line-hidden'));
        expect(
          hidden,
          shown.contains(plain.Guide.notation) ? findsNothing : findsOneWidget,
          reason: level.name,
        );
        await expectButton(t, _start, null, label: start);
        await expectButton(
          t,
          const Key('ghost-show'),
          GhostScreenCopy.showGuides,
        );
        await tap(t, find.byKey(const Key('ghost-show')));
        expect(hidden, findsNothing, reason: '${level.name}: brought back');
        await expectButton(
          t,
          const Key('ghost-show'),
          GhostScreenCopy.hideAgain,
        );
        await tap(t, find.byKey(const Key('ghost-show')));
        if (level != plain.GhostStage.learn) {
          await expectButton(
            t,
            const Key('ghost-back'),
            GhostScreenCopy.moreGuides,
          );
        }
      }
      // Off again: everything is back.
      await tap(t, toggle);
      expect(find.byKey(const Key('ghost-line-hidden')), findsNothing);
      expect(find.byKey(const Key('ghost-show')), findsNothing);
      expect(t.takeException(), isNull, reason: 'no overflow');
      semantics.dispose();
      await dispose05f(t, rig);
    });
  }

  for (final level in GhostLevel.values) {
    for (final (tag, scale) in const [('en', 1.0), ('ar', 2.0)]) {
      testWidgets('stage, ${level.name}: Stop is there, named and stops '
          '($tag, text x$scale)', (t) async {
        final semantics = t.ensureSemantics();
        final rig = Rig05f();
        await show(
          t,
          stage(rig, MemoryGhostStore(GhostState(level: level))),
          locale: tag,
          scale: scale,
        );
        final context = t.element(find.byKey(_start));
        await expectButton(
          t,
          _start,
          null,
          label: localized(context, 'Play', 'Çal'),
        );
        await play05f(t);
        await t.pump(const Duration(seconds: 3)); // the preview, if any
        await listen05f(t, rig);
        expect(rig.controller!.phase, PracticePhase.running);
        await expectButton(
          t,
          _stop,
          null,
          label: localized(t.element(find.byKey(_stop)), 'Stop', 'Durdur'),
        );
        await t.tap(find.byKey(_stop));
        await t.pump();
        expect(rig.controller!.phase, isNot(PracticePhase.running));
        expect(t.takeException(), isNull, reason: 'no overflow');
        semantics.dispose();
        await dispose05f(t, rig);
      });
    }
  }

  testWidgets('stage Help: hiding and bringing back is the learner\'s, kept '
      'for the next opening', (t) async {
    final rig = Rig05f();
    final store = MemoryGhostStore();
    await show(t, stage(rig, store));
    await tap(t, find.byKey(const Key('stage-shelf-toggle')));
    await tap(t, find.byKey(const Key('stage-help-row')));
    final hidden = find.byKey(const Key('ghost-step-line-hidden'));
    expect(hidden, findsNothing);
    await tap(t, find.byKey(const Key('ghost-level-independent')));
    expect(hidden, findsOneWidget);
    expect(store.state.level, GhostLevel.independent);
    expect(find.byKey(_start), findsOneWidget);
    await tap(t, find.byKey(const Key('ghost-level-learn')));
    expect(hidden, findsNothing);
    expect(store.state.level, GhostLevel.learn);
    // The older panel never shows beside the stage's own Help.
    expect(find.byType(PracticeGhostPanel), findsNothing);
    await dispose05f(t, rig);
  });

  for (final (key, name) in const [
    ('ghost-show', 'hide the guides again'),
    ('ghost-toggle', 'the panel on, its level already without the sound'),
  ]) {
    testWidgets('a reference sound never plays on without its Stop: $name', (
      t,
    ) async {
      final rig = Rig05f();
      final listen = ReferenceListenController();
      final port = _ReferencePort();
      await show(
        t,
        PracticeLoopScreen(
          lesson: _lesson('gtr-s1-m02-02'),
          progress: Mem05f(),
          seed: 1,
          setupStore: MemorySetupProfileStore(),
          tuningCardSeen: true,
          controllerFactory: rig.factory,
          listenController: listen,
        ),
      );
      PracticeGhostPanel panel() =>
          t.widget<PracticeGhostPanel>(find.byType(PracticeGhostPanel));
      final silent = plain.GhostStage.values.lastWhere(
        (l) => !plain.GhostScreenPolicy.guidesFor(
          l,
        ).contains(plain.Guide.referenceAudio),
      );
      await tap(t, find.byKey(const Key('ghost-toggle')));
      panel().onGhost(plain.GhostState(stage: silent));
      await t.pump();
      expect(find.byType(ReferenceListenBar), findsNothing);
      switch (key) {
        case 'ghost-show':
          await tap(t, find.byKey(const Key('ghost-show')));
        case 'ghost-toggle':
          await tap(t, find.byKey(const Key('ghost-toggle')));
      }
      await listen.playClip(
        port,
        () async => (samples: Float32List(44100 * 30), sampleRate: 44100),
      );
      await t.pump();
      expect(listen.busy, isTrue);
      await tap(t, find.byKey(Key(key)));
      final stop = find.byType(ReferenceListenBar);
      expect(
        !listen.busy || stop.evaluate().isNotEmpty,
        isTrue,
        reason: 'a Stop in reach, or silence',
      );
      expect(
        port.openOutputs,
        listen.busy ? 1 : 0,
        reason: 'the output is released',
      );
      await listen.stop();
      await dispose05f(t, rig);
      listen.dispose();
    });
  }

  for (final onStage in [false, true]) {
    testWidgets('focus stays on Start / Stop when they replace each other '
        '(${onStage ? 'stage' : 'plain practice'}, no guides)', (t) async {
      final rig = Rig05f();
      await show(
        t,
        onStage
            ? stage(
                rig,
                MemoryGhostStore(
                  const GhostState(level: GhostLevel.independent),
                ),
              )
            : practice(rig),
      );
      if (!onStage) {
        await tap(t, find.byKey(const Key('ghost-toggle')));
        t
            .widget<PracticeGhostPanel>(find.byType(PracticeGhostPanel))
            .onGhost(
              const plain.GhostState(stage: plain.GhostStage.independent),
            );
        await t.pump();
      }
      await tabTo(t, _start);
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pump();
      await t.pump(const Duration(milliseconds: 50));
      await listen05f(t, rig);
      expect(rig.controller!.phase, PracticePhase.running);
      await t.pump();
      expect(focused(t, _stop), isTrue, reason: 'Start became Stop');
      await playSomeNotes(t, rig);
      expect(focused(t, _stop), isTrue, reason: 'and stays there');

      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      for (var i = 0; i < 8; i++) {
        await t.runAsync(() => Future<void>.delayed(Duration.zero));
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(rig.controller!.phase, PracticePhase.finished);
      expect(find.byType(PracticeResultScreen), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      expect(find.byType(PracticeResultScreen), findsNothing);
      expect(focused(t, _start), isTrue, reason: 'Stop became Start');
      await dispose05f(t, rig);
    });
  }

  testWidgets('a finger that started the run does not pull the focus', (
    t,
  ) async {
    final rig = Rig05f();
    await show(t, practice(rig));
    await tap(t, find.byKey(_start));
    await t.pump(const Duration(milliseconds: 50));
    await listen05f(t, rig);
    await t.pump();
    expect(find.byKey(_stop), findsOneWidget);
    expect(focused(t, _stop), isFalse);
    await dispose05f(t, rig);
  });

  testWidgets('"Back to more guides" goes away at the first level; the focus '
      'goes to "Show guides"', (t) async {
    final rig = Rig05f();
    await show(t, practice(rig));
    await tap(t, find.byKey(const Key('ghost-toggle')));
    t
        .widget<PracticeGhostPanel>(find.byType(PracticeGhostPanel))
        .onGhost(const plain.GhostState(stage: plain.GhostStage.reinforce));
    await t.pump();
    await tabTo(t, const Key('ghost-back'));
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pump();
    await t.pump();
    expect(find.byKey(const Key('ghost-back')), findsNothing);
    expect(focused(t, const Key('ghost-show')), isTrue);
    await dispose05f(t, rig);
  });

  testWidgets('rhythm-only lines never fade: no panel', (t) async {
    expect(
      V1PracticeCatalog.scoreOf(
        _lesson('gtr-s1-m03-01'),
        seed: 1,
      )!.isRhythmOnly,
      isTrue,
    );
    final rig = Rig05f();
    await show(t, practice(rig, lesson: 'gtr-s1-m03-01'));
    expect(find.byKey(_start), findsOneWidget);
    expect(find.byType(PracticeGhostPanel), findsNothing);
    await dispose05f(t, rig);
  });

  test('no switch is left in the build', () {
    final code = [
      for (final f in Directory(
        'lib',
      ).listSync(recursive: true).whereType<File>())
        if (f.path.endsWith('.dart')) f.readAsStringSync(),
    ].join('\n');
    for (final name in [
      'ostinatoGhostScreenOpen',
      'OSTINATO_DEVDAY_GHOST_SCREEN',
      'ghostOpen',
      'ghostScreen:',
    ]) {
      expect(code, isNot(contains(name)));
    }
  });
}
