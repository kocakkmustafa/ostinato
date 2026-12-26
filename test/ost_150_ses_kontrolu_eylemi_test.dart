// OST-150: the live hint card can STOP the run and open the setup wizard at
// its room step. The button stops AND resets the run (no summary, no result
// page, no weekly credit); back from the wizard, Play starts a fresh run.
//
// Three levels: the pure action mapping, the controller (`stopForSetup`) and
// the real practice screen over a fake capture channel
// (test/support/ux_05f_rig.dart).
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_message_ids.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/audio/audio_capture_channel.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/design/ostinato_theme.dart';
import 'package:ostinato/app/practice/loop/hearing_hint.dart';
import 'package:ostinato/app/practice/loop/hearing_hint_copy.dart';
import 'package:ostinato/app/practice/loop/practice_judge.dart';
import 'package:ostinato/app/practice/loop/practice_loop_screen.dart';
import 'package:ostinato/app/practice/loop/practice_marks.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/practice_result_screen.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';
import 'package:ostinato/app/practice/loop/practice_session_controller.dart';
import 'package:ostinato/app/practice/loop/practice_transport.dart';
import 'package:ostinato/app/practice/own_recording/own_recording.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';
import 'package:ostinato/app/practice/setup/setup_wizard_screen.dart';
import 'package:ostinato/app/retention/weekly_goal.dart';
import 'package:ostinato/app/retention/weekly_goal_store.dart';
import 'package:ostinato/app/stage/stage_copy.dart';
import 'package:ostinato/app/ui_copy.dart';
import 'package:permission_handler/permission_handler.dart';

import 'support/ux_05f_rig.dart';

V1Lesson _lesson() => V1Lesson.fromJson(
  jsonDecode(File('content/v1/gtr/gtr-s1-m02-02.json').readAsStringSync()),
);

final class _Catalog extends LocalizationsDelegate<AppTranslations> {
  const _Catalog(this.tag);
  final String tag;
  @override
  bool isSupported(Locale locale) => true;
  @override
  Future<AppTranslations> load(Locale locale) => SynchronousFuture(
    AppTranslations.fromJson(
      locale,
      jsonDecode(File('assets/l10n/$tag.json').readAsStringSync()),
    ),
  );
  @override
  bool shouldReload(_Catalog old) => old.tag != tag;
}

/// What the stand-in for the setup wizard saw when it was opened.
final class _Wizard {
  final List<SetupStep> opened = [];
  PracticePhase? phaseAtOpen;
  bool? micOpenAtOpen;
  bool? runningAtOpen;
  Future<void> Function()? whileOpen;
}

Widget _host(
  Rig05f rig,
  _Wizard wizard, {
  String tag = 'en',
  double scale = 1,
  bool stage = false,
  V1PracticeProgress? progress,
}) {
  final locale = localeForLanguageTag(tag);
  return MaterialApp(
    theme: ostinatoTheme(),
    locale: locale,
    supportedLocales: [locale],
    localizationsDelegates: [
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
      _Catalog(tag),
    ],
    builder: (c, child) => MediaQuery(
      data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)),
      child: child!,
    ),
    home: PracticeLoopScreen(
      lesson: _lesson(),
      progress: progress ?? Mem05f(),
      seed: 1,
      stageMode: stage,
      setupStore: MemorySetupProfileStore(),
      controllerFactory: rig.factory,
      openSetup: (context, start) async {
        wizard.opened.add(start);
        final c = rig.controller!;
        wizard.phaseAtOpen = c.phase;
        wizard.runningAtOpen = c.running;
        wizard.micOpenAtOpen = rig.channel.isRunning;
        await wizard.whileOpen?.call();
      },
    ),
  );
}

String _in(String tag, UiCopy copy) {
  final messages =
      (jsonDecode(File('assets/l10n/$tag.json').readAsStringSync())
              as Map<String, dynamic>)['messages']
          as Map<String, dynamic>;
  return messages[appMessageIds[copy]] as String;
}

const _tall = Size(420, 2400);

Future<void> _play(WidgetTester t) async {
  final start = find.byKey(const Key('practice-start'));
  await t.ensureVisible(start);
  await t.pump();
  await t.tap(start);
  await t.pump();
  await t.pump();
  await t.pump(const Duration(milliseconds: 50));
}

Future<PracticeSessionController> _live(WidgetTester t, Rig05f rig) async {
  await _play(t);
  await listen05f(t, rig);
  final c = rig.controller!;
  expect(c.phase, PracticePhase.running);
  return c;
}

void _feed(PracticeSessionController c, HearingReason r, {int n = 3}) {
  for (var i = 0; i < n; i++) {
    c.hearing.observe(
      NoteJudgement(PracticeMark.couldNotHear, reason: r),
      1000 + i,
    );
  }
}

Future<void> _refresh(WidgetTester t, PracticeSessionController c) async {
  c.tick();
  await t.pump(const Duration(milliseconds: 50));
}

/// The two scenarios that carry the new action.
void _micSilent(PracticeSessionController c) {
  c.hearing.roomFloorDb = c.hearing.peakLevelDb = -160;
  c.hearing.loudestInLineDb = -160;
  _feed(c, HearingReason.noAttack);
}

void _noisyRoom(PracticeSessionController c) {
  c.hearing.roomFloorDb = -40;
  c.hearing.peakLevelDb = -20;
  _feed(c, HearingReason.unclear);
}

void _tooClose(PracticeSessionController c) {
  c.hearing.roomFloorDb = -80;
  c.hearing.peakLevelDb = -20;
  _feed(c, HearingReason.tooLoud);
}

final _card = find.byKey(const Key('practice-setup-card'));
final _text = find.byKey(const Key('practice-hint-text'));
final _setupButton = find.byKey(const Key('practice-hint-setup'));
final _ownButton = find.byKey(const Key('practice-hint-own'));
final _ownCard = find.byKey(const Key('practice-own-card'));
final _ownText = find.byKey(const Key('practice-own-text'));
final _ownDone = find.byKey(const Key('practice-own-done'));

Future<void> _tapOwn(WidgetTester t) async {
  await t.ensureVisible(_ownButton);
  await t.pump();
  await t.tap(_ownButton);
  await t.pump();
  await t.pump(const Duration(milliseconds: 50));
}

final _close = find.byKey(const Key('practice-setup-card-close'));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(resetAudioCaptureCoordinatorForTest);

  group('action mapping', () {
    test('only the microphone-silent and noisy-room hints open the setup', () {
      for (final h in HearingHint.values) {
        expect(hearingHintAction(h), switch (h) {
          HearingHint.permission => HearingHintAction.openSettings,
          HearingHint.micSilent ||
          HearingHint.noisyRoom => HearingHintAction.openSetup,
          _ => HearingHintAction.none,
        }, reason: '$h');
      }
    });

    test(
      'the silent-microphone and noisy-room hints have the setup action',
      () {
        for (final h in [HearingHint.micSilent, HearingHint.noisyRoom]) {
          expect(hearingHintAction(h), HearingHintAction.openSetup);
        }
      },
    );

    test(
      'the button label is a reviewed pair, neutral and without figures',
      () {
        final (en, tr) = HearingHintCopy.stopAndCheckSetup;
        expect(en, isNotEmpty);
        expect(tr, isNotEmpty);
        expect(RegExp(r'\d|%').hasMatch(en + tr), isFalse);
        expect(
          HearingHintCopy.all,
          contains(HearingHintCopy.stopAndCheckSetup),
        );
      },
    );
  });

  group('controller: stopForSetup', () {
    late Directory tmp;
    setUp(() => tmp = Directory.systemTemp.createTempSync('ost150'));
    tearDown(() {
      if (tmp.existsSync()) tmp.deleteSync(recursive: true);
    });

    const rate = 48000;
    test(
      'stops, resets, leaves no summary or failure, then starts fresh',
      () async {
        final channel = FakeAudioCaptureChannel();
        final audio = AudioInputController(
          channel: channel,
          requestMicrophonePermission: () async => PermissionStatus.granted,
          pcmDeliveryTimeout: const Duration(minutes: 5),
        );
        final recorder = OwnRecorder(temporaryRoot: () async => tmp)
          ..enabled = true;
        var local = 0;
        final c = PracticeSessionController(
          score: PracticeScore.parse('E2 F2 G2 F2 | E2 F2 G2 F2'),
          tempo: PracticeTempo(openBpm: 60, targetBpm: 60),
          audio: audio,
          analyzer: (r) async => const NoteJudgement(PracticeMark.correct),
          localClockUs: () => local,
          ownRecorder: recorder,
        )..metronomeSound = false;
        var captureUs = 0;
        Future<void> step() async {
          channel.pushChunk(
            Float64List(4800),
            sampleRate: rate,
            tNativeUs: captureUs,
          );
          captureUs += 100000;
          local += 100000;
          await pumpEventQueue();
          c.tick();
          await pumpEventQueue();
        }

        await c.start();
        for (var i = 0; i < 800 && c.outcomes.length < 2; i++) {
          await step();
        }
        expect(c.outcomes.length, greaterThanOrEqualTo(2));
        expect(recorder.hasPendingAudio, isTrue);
        // Some stale hearing state, as in a run that raised the card.
        c.hearing.roomFloorDb = -60;
        c.hearing.peakLevelDb = -58;
        _feed(c, HearingReason.noAttack, n: 6);
        expect(c.hearing.recentUnheard, isNotEmpty);

        await c.stopForSetup();

        expect(c.phase, PracticePhase.idle);
        expect(c.running, isFalse);
        expect(c.summary, isNull, reason: 'no result: it does not count');
        expect(c.failure, isNull, reason: 'a stop for setup is not an error');
        expect(c.outcomes, isEmpty);
        expect(c.marks, isEmpty);
        expect(
          c.hearing.recentUnheard,
          isEmpty,
          reason: 'old counters are gone',
        );
        expect(c.hearing.setupCardDue, isFalse);
        expect(c.hearing.roomFloorDb, isNull);
        expect(channel.isRunning, isFalse, reason: 'the microphone is closed');
        expect(channel.metronome, isNull);
        expect(
          recorder.hasPendingAudio,
          isFalse,
          reason: 'the take is dropped',
        );

        // Later ticks and late analyses write nothing.
        for (var i = 0; i < 5; i++) {
          await step();
        }
        expect(c.phase, PracticePhase.idle);
        expect(c.outcomes, isEmpty);
        expect(c.summary, isNull);

        // A new Play is a clean run.
        await c.start();
        expect(c.running, isTrue);
        for (var i = 0; i < 800 && c.outcomes.isEmpty; i++) {
          await step();
        }
        expect(c.hearing.recentUnheard, isEmpty);
        expect(c.outcomes, isNotEmpty);

        c.dispose();
        recorder.dispose();
        await audio.dispose();
      },
    );

    test('Play during the close waits for it, no pause', () async {
      final channel = FakeAudioCaptureChannel();
      final audio = AudioInputController(
        channel: channel,
        requestMicrophonePermission: () async => PermissionStatus.granted,
        pcmDeliveryTimeout: const Duration(minutes: 5),
      );
      var local = 0;
      final c = PracticeSessionController(
        score: PracticeScore.parse('E2 F2 G2 F2 | E2 F2 G2 F2'),
        tempo: PracticeTempo(openBpm: 60, targetBpm: 60),
        audio: audio,
        analyzer: (r) async => const NoteJudgement(PracticeMark.correct),
        localClockUs: () => local,
      )..metronomeSound = false;
      var captureUs = 0;
      Future<void> step() async {
        channel.pushChunk(
          Float64List(4800),
          sampleRate: rate,
          tNativeUs: captureUs,
        );
        captureUs += 100000;
        local += 100000;
        await pumpEventQueue();
        c.tick();
        await pumpEventQueue();
      }

      await c.start();
      for (var i = 0; i < 800 && c.outcomes.length < 2; i++) {
        await step();
      }
      // The stop is under way (not awaited) when Play is pressed.
      final stopping = c.stopForSetup();
      expect(c.phase, PracticePhase.idle);
      final starting = c.start();
      expect(
        c.phase,
        PracticePhase.starting,
        reason: 'a second Play is locked',
      );
      await stopping;
      await starting;
      // The close's late "stopped" must not read as the app leaving.
      await pumpEventQueue();
      expect(c.phase, isNot(PracticePhase.paused));
      expect(c.failure, isNull);
      expect(channel.isRunning, isTrue, reason: 'the new run listens');
      for (var i = 0; i < 800 && c.outcomes.isEmpty; i++) {
        await step();
      }
      expect(c.outcomes, isNotEmpty, reason: 'the new run judges notes');
      expect(c.phase, isNot(PracticePhase.paused));
      expect(c.summary, isNull);

      c.dispose();
      await audio.dispose();
    });

    test('a second stop abandons the Play that waits for the close', () async {
      final channel = FakeAudioCaptureChannel();
      final audio = AudioInputController(
        channel: channel,
        requestMicrophonePermission: () async => PermissionStatus.granted,
        pcmDeliveryTimeout: const Duration(minutes: 5),
      );
      var local = 0;
      final c = PracticeSessionController(
        score: PracticeScore.parse('E2 F2 G2 F2 | E2 F2 G2 F2'),
        tempo: PracticeTempo(openBpm: 60, targetBpm: 60),
        audio: audio,
        localClockUs: () => local,
      )..metronomeSound = false;
      await c.start();
      local += 100000;
      final stopping = c.stopForSetup();
      final starting = c.start();
      expect(c.phase, PracticePhase.starting);
      // The learner stops again before the first close is over.
      final again = c.stopForSetup();
      await Future.wait([stopping, starting, again]);
      await pumpEventQueue();
      expect(c.phase, PracticePhase.idle, reason: 'the waiting Play is gone');
      expect(c.summary, isNull);
      expect(channel.isRunning, isFalse);
      c.dispose();
      await audio.dispose();
    });

    test('not running: nothing happens', () async {
      final channel = FakeAudioCaptureChannel();
      final audio = AudioInputController(
        channel: channel,
        requestMicrophonePermission: () async => PermissionStatus.granted,
      );
      final c = PracticeSessionController(
        score: PracticeScore.parse('E2 F2'),
        tempo: PracticeTempo(openBpm: 60, targetBpm: 60),
        audio: audio,
      );
      await c.stopForSetup();
      expect(c.phase, PracticePhase.idle);
      expect(c.summary, isNull);
      c.dispose();
      await audio.dispose();
    });
  });

  group('screen: the card button', () {
    testWidgets('micSilent: tap stops the run and opens the room step', (
      t,
    ) async {
      final rig = Rig05f();
      final wizard = _Wizard();
      await boot05f(t, _host(rig, wizard), size: _tall);
      final c = await _live(t, rig);
      _micSilent(c);
      await _refresh(t, c);
      expect(_card, findsOneWidget);
      expect(_setupButton, findsOneWidget);
      expect(
        find.descendant(
          of: _setupButton,
          matching: find.text(HearingHintCopy.stopAndCheckSetup.$1),
        ),
        findsOneWidget,
      );

      await t.tap(_setupButton);
      await t.pump();
      await t.pump(const Duration(milliseconds: 50));

      expect(wizard.opened, [SetupStep.room]);
      expect(wizard.phaseAtOpen, PracticePhase.idle);
      expect(wizard.runningAtOpen, isFalse);
      expect(wizard.micOpenAtOpen, isFalse, reason: 'the wizard needs the mic');
      expect(c.summary, isNull);
      expect(find.byType(PracticeResultScreen), findsNothing);
      expect(_card, findsNothing, reason: 'the old card is gone');
      // Back from the wizard: the run is idle, Play is there and works.
      await t.pump();
      expect(find.byKey(const Key('practice-start')), findsOneWidget);
      expect(t.takeException(), isNull);
      await _play(t);
      await listen05f(t, rig);
      expect(c.phase, PracticePhase.running);
      expect(c.hearing.recentUnheard, isEmpty);
      await t.pump();
      expect(_card, findsNothing, reason: 'no card from the old counters');
      await dispose05f(t, rig);
    });

    testWidgets('Play is off while the wizard is open, on again after', (
      t,
    ) async {
      final rig = Rig05f();
      final wizard = _Wizard();
      final gate = Completer<void>();
      wizard.whileOpen = () => gate.future;
      await boot05f(t, _host(rig, wizard), size: _tall);
      final c = await _live(t, rig);
      _micSilent(c);
      await _refresh(t, c);
      final play = find.byKey(const Key('practice-start'));
      await t.tap(_setupButton);
      await t.pump();
      await t.pump(const Duration(milliseconds: 50));
      expect(wizard.opened, [SetupStep.room], reason: 'one wizard only');
      expect(play, findsOneWidget);
      expect(
        t.widget<FilledButton>(play).onPressed,
        isNull,
        reason: 'no Play while the microphone closes and the wizard is open',
      );
      gate.complete();
      await t.pump();
      await t.pump(const Duration(milliseconds: 50));
      expect(t.widget<FilledButton>(play).onPressed, isNotNull);
      await dispose05f(t, rig);
    });

    testWidgets('noisyRoom: same action, same step', (t) async {
      final rig = Rig05f();
      final wizard = _Wizard();
      await boot05f(t, _host(rig, wizard), size: _tall);
      final c = await _live(t, rig);
      _noisyRoom(c);
      await _refresh(t, c);
      expect(t.widget<Text>(_text).data, HearingHintCopy.noisyRoom.$1);
      await t.tap(_setupButton);
      await t.pump();
      await t.pump(const Duration(milliseconds: 50));
      expect(wizard.opened, [SetupStep.room]);
      expect(c.phase, PracticePhase.idle);
      await dispose05f(t, rig);
    });

    testWidgets('the stopped run does not count: no summary page, no goal', (
      t,
    ) async {
      final rig = Rig05f();
      final wizard = _Wizard();
      final progress = _CountingProgress();
      final locale = localeForLanguageTag('en');
      await boot05f(
        t,
        MaterialApp(
          theme: ostinatoTheme(),
          locale: locale,
          supportedLocales: [locale],
          localizationsDelegates: [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
            const _Catalog('en'),
          ],
          home: PracticeLoopScreen(
            lesson: _lesson(),
            progress: progress,
            setupStore: MemorySetupProfileStore(),
            seed: 1,
            controllerFactory: rig.factory,
            openSetup: (context, start) async => wizard.opened.add(start),
          ),
        ),
        size: _tall,
      );
      final c = await _live(t, rig);
      // A judged note is already in the run (it would give a summary on a
      // plain stop).
      c.outcomes.add(
        NoteOutcome(eventIndex: 0, bar: 0, pass: 0, mark: PracticeMark.correct),
      );
      _micSilent(c);
      await _refresh(t, c);
      await t.tap(_setupButton);
      await t.pump();
      await t.pump(const Duration(milliseconds: 50));
      expect(progress.recorded, 0, reason: 'a stopped run is not recorded');
      expect(c.summary, isNull);
      expect(c.outcomes, isEmpty);
      expect(find.byType(PracticeResultScreen), findsNothing);
      await dispose05f(t, rig);
    });

    testWidgets('no dead button: every control on every card does something', (
      t,
    ) async {
      final cases =
          <(HearingHint, void Function(PracticeSessionController), bool)>[
            (HearingHint.micSilent, _micSilent, true),
            (HearingHint.noisyRoom, _noisyRoom, true),
            (HearingHint.tooClose, _tooClose, false),
          ];
      for (final (hint, arrange, withButton) in cases) {
        final rig = Rig05f();
        final wizard = _Wizard();
        await boot05f(t, _host(rig, wizard), size: _tall);
        final c = await _live(t, rig);
        arrange(c);
        await _refresh(t, c);
        expect(_card, findsOneWidget, reason: '$hint');
        final buttons = find.descendant(
          of: _card,
          matching: find.byWidgetPredicate(
            (w) =>
                w is IconButton ||
                w is TextButton ||
                w is OutlinedButton ||
                w is ElevatedButton ||
                w is FilledButton,
          ),
        );
        // "close" and own practice always (O2-116 S14); the setup button only
        // on the two hints that offer it.
        expect(buttons, findsNWidgets(withButton ? 3 : 2), reason: '$hint');
        expect(t.widget<TextButton>(_ownButton).onPressed, isNotNull);
        expect(_setupButton, withButton ? findsOneWidget : findsNothing);
        expect(_close, findsOneWidget);
        // Each one of them is enabled (an onPressed that is null is dead).
        expect(t.widget<IconButton>(_close).onPressed, isNotNull);
        if (withButton) {
          expect(t.widget<TextButton>(_setupButton).onPressed, isNotNull);
          await t.tap(_setupButton);
          await t.pump();
          await t.pump(const Duration(milliseconds: 50));
          expect(wizard.opened, [SetupStep.room], reason: '$hint');
          expect(c.phase, PracticePhase.idle, reason: '$hint');
        } else {
          await t.tap(_close);
          await t.pump();
          expect(_card, findsNothing, reason: '$hint');
          expect(c.phase, PracticePhase.running);
        }
        await dispose05f(t, rig);
      }
    });

    testWidgets('stage mode: no setup button (the stage owns that way)', (
      t,
    ) async {
      final rig = Rig05f();
      await boot05f(t, _host(rig, _Wizard(), stage: true), size: _tall);
      final c = await _live(t, rig);
      _micSilent(c);
      await _refresh(t, c);
      expect(_card, findsOneWidget);
      expect(_setupButton, findsNothing);
      await dispose05f(t, rig);
    });

    testWidgets('the permission hint keeps its own button and no setup one', (
      t,
    ) async {
      final rig = Rig05f(permission: PermissionStatus.denied);
      await boot05f(t, _host(rig, _Wizard()), size: _tall);
      await _play(t);
      expect(rig.controller!.failure, 'permission');
      expect(find.byKey(const Key('practice-failure-action')), findsOneWidget);
      expect(_setupButton, findsNothing);
      await dispose05f(t, rig);
    });

    testWidgets(
      'accessible: named, at least 48 x 48, read by the screen reader',
      (t) async {
        final sem = t.ensureSemantics();
        final rig = Rig05f();
        await boot05f(t, _host(rig, _Wizard()), size: _tall);
        final c = await _live(t, rig);
        _micSilent(c);
        await _refresh(t, c);
        final rect = t.getRect(_setupButton);
        expect(rect.width, greaterThanOrEqualTo(48));
        expect(rect.height, greaterThanOrEqualTo(48));
        expect(
          t.getSemantics(_setupButton).label,
          contains(HearingHintCopy.stopAndCheckSetup.$1),
        );
        expect(t.getSemantics(_setupButton).flagsCollection.isButton, isTrue);
        sem.dispose();
        await dispose05f(t, rig);
      },
    );

    testWidgets('14 languages: the label comes from the catalog', (t) async {
      for (final tag in supportedLanguageTags) {
        final rig = Rig05f();
        await boot05f(t, _host(rig, _Wizard(), tag: tag), size: _tall);
        final c = await _live(t, rig);
        _micSilent(c);
        await _refresh(t, c);
        final label = _in(tag, HearingHintCopy.stopAndCheckSetup);
        expect(
          find.descendant(of: _setupButton, matching: find.text(label)),
          findsOneWidget,
          reason: tag,
        );
        if (tag != 'en' && tag != 'tr') {
          expect(
            label,
            isNot(HearingHintCopy.stopAndCheckSetup.$1),
            reason: tag,
          );
        }
        await dispose05f(t, rig);
      }
    });

    for (final tag in ['ar', 'de', 'tr']) {
      testWidgets('$tag, text 2.0, 360x640: card with button, no overflow', (
        t,
      ) async {
        for (final arrange in [_micSilent, _noisyRoom]) {
          final rig = Rig05f();
          await boot05f(
            t,
            _host(rig, _Wizard(), tag: tag, scale: 2),
            size: const Size(360, 640),
          );
          final c = await _live(t, rig);
          arrange(c);
          await _refresh(t, c);
          expect(_setupButton, findsOneWidget, reason: tag);
          await t.ensureVisible(_setupButton);
          await t.pump();
          final rect = t.getRect(_setupButton);
          expect(rect.width, greaterThanOrEqualTo(48));
          expect(rect.height, greaterThanOrEqualTo(48));
          expect(rect.left, greaterThanOrEqualTo(0));
          expect(rect.right, lessThanOrEqualTo(360));
          expect(t.takeException(), isNull, reason: tag);
          await dispose05f(t, rig);
        }
      });
    }
  });

  group('O2-116 S14: the way to own practice', () {
    late Directory home;
    const paths = MethodChannel('plugins.flutter.io/path_provider');
    setUp(() {
      home = Directory.systemTemp.createTempSync('o2116own');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(paths, (_) async => home.path);
    });
    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(paths, null);
      if (home.existsSync()) home.deleteSync(recursive: true);
    });

    for (final stage in [false, true]) {
      testWidgets('two unclear results, then own practice: the run stops, the '
          'microphone closes, no result; Play starts again '
          '(${stage ? 'stage' : 'page'})', (t) async {
        final rig = Rig05f();
        final wizard = _Wizard();
        await boot05f(t, _host(rig, wizard, stage: stage), size: _tall);
        final c = await _live(t, rig);
        _feed(c, HearingReason.unclear, n: 1);
        await _refresh(t, c);
        expect(_card, findsNothing, reason: 'one is not two');
        _feed(c, HearingReason.unclear, n: 1);
        await _refresh(t, c);
        expect(_card, findsOneWidget);
        expect(_ownCard, findsNothing);

        await _tapOwn(t);
        expect(c.phase, PracticePhase.idle);
        expect(rig.channel.isRunning, isFalse);
        expect(c.outcomes, isEmpty);
        expect(wizard.opened, isEmpty, reason: 'not the setup');
        expect(find.byType(PracticeResultScreen), findsNothing);
        expect(_card, findsNothing);
        expect(t.widget<Text>(_ownText).data, HearingHintCopy.ownPracticeOn.$1);

        // Play again: the microphone listens, the card is gone, the count of
        // the old run with it.
        await _live(t, rig);
        expect(_ownCard, findsNothing);
        _feed(c, HearingReason.unclear, n: 1);
        await _refresh(t, c);
        expect(_card, findsNothing);
        await dispose05f(t, rig);
      });
    }

    testWidgets('"I practised on my own" is one own mark for the week, never '
        'a recorded run', (t) async {
      final rig = Rig05f();
      final progress = _CountingProgress();
      await boot05f(t, _host(rig, _Wizard(), progress: progress), size: _tall);
      final c = await _live(t, rig);
      _tooClose(c);
      await _refresh(t, c);
      await _tapOwn(t);
      final before = WeeklyGoalStore.revision.value;
      await t.tap(_ownDone);
      // The write is real file work begun under the test's clock: let both run.
      for (
        var i = 0;
        i < 200 && WeeklyGoalStore.revision.value == before;
        i++
      ) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await t.pump();
      }
      expect(WeeklyGoalStore.revision.value, before + 1);
      expect(_ownDone, findsNothing, reason: 'marked once');
      expect(t.widget<Text>(_ownText).data, NextDayRepeatCopy.onMyOwn.$1);
      final file = home
          .listSync(recursive: true)
          .whereType<File>()
          .singleWhere((f) => f.path.endsWith(WeeklyGoalStore.fileName));
      final data = WeeklyGoalData.fromJson(
        jsonDecode(file.readAsStringSync()) as Map<String, dynamic>,
      );
      expect(data.entries.map((e) => (e.kind, e.course)), [
        (PracticeEntryKind.offApp, PracticeCourse.guitar),
      ]);
      expect(progress.recorded, 0);
      await dispose05f(t, rig);
    });

    for (final tag in supportedLanguageTags) {
      testWidgets('$tag, text 2.0, 360x640: both cards fit', (t) async {
        final rig = Rig05f();
        await boot05f(
          t,
          _host(rig, _Wizard(), tag: tag, scale: 2),
          size: const Size(360, 640),
        );
        final c = await _live(t, rig);
        _noisyRoom(c);
        await _refresh(t, c);
        expect(
          find.descendant(
            of: _ownButton,
            matching: find.text(_in(tag, HearingHintCopy.ownPractice)),
          ),
          findsOneWidget,
        );
        for (final button in [_ownButton, _ownDone]) {
          if (button == _ownDone) await _tapOwn(t);
          await t.ensureVisible(button);
          await t.pump();
          final rect = t.getRect(button);
          expect(rect.height, greaterThanOrEqualTo(48));
          expect(rect.left, greaterThanOrEqualTo(0));
          expect(rect.right, lessThanOrEqualTo(360));
        }
        expect(
          t.widget<Text>(_ownText).data,
          _in(tag, HearingHintCopy.ownPracticeOn),
        );
        expect(t.takeException(), isNull);
        await dispose05f(t, rig);
      });
    }
  });
}

final class _CountingProgress implements V1PracticeProgress {
  int recorded = 0;
  @override
  Future<Map<String, V1PracticeRecord>> load() async => {};
  @override
  Future<V1PracticeRecord> recordRun(
    String id,
    PracticeRunSummary s, {
    DateTime? at,
  }) async {
    recorded++;
    return V1PracticeRecord(lessonId: id).withRun(s, DateTime.utc(2026, 11, 1));
  }
}
