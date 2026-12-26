// O2-072: the stage follows the learner. A lesson passed on the stage gives way
// to the next one (and its result leads there), a member stays near their own
// place in the course, a purchase or a restore made on the pages above the
// stage reaches it, and a page opened by keyboard keeps the focus.
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/account_connection.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/audio/mic_permission_gate.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/course_access.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/design/app_scope.dart';
import 'package:ostinato/app/membership_resume.dart';
import 'package:ostinato/app/practice/loop/practice_judge.dart';
import 'package:ostinato/app/practice/loop/practice_loop_screen.dart';
import 'package:ostinato/app/practice/loop/practice_marks.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/practice_result_screen.dart';
import 'package:ostinato/app/practice/loop/practice_session_controller.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';
import 'package:ostinato/app/screens/instrument_screen.dart';
import 'package:ostinato/app/screens/library_screen.dart';
import 'package:ostinato/app/stage/stage_home_screen.dart';
import 'package:permission_handler/permission_handler.dart';

import 'support/localized_widget_ready.dart';
import 'support/pump_until.dart';
import 'support/slow_disk.dart';
import 'support/stage_root.dart';
import 'support/ux_05f_rig.dart';

/// Real records in memory: a run is judged and written by the real rule.
final class _Records implements V1PracticeProgress {
  _Records([Iterable<String> done = const []]) {
    done.forEach(complete);
  }

  final Map<String, V1PracticeRecord> records = {};

  void complete(String id) => records[id] = V1PracticeRecord(
    lessonId: id,
    runs: 1,
    passedAt: DateTime.utc(2026, 11, 1),
    passedBpm: 60,
    completedAt: DateTime.utc(2026, 11, 1),
    completedBpm: 60,
  );

  @override
  Future<Map<String, V1PracticeRecord>> load() async {
    await slowDisk();
    return Map.of(records);
  }

  @override
  Future<V1PracticeRecord> recordRun(
    String id,
    PracticeRunSummary s, {
    DateTime? at,
  }) async => records[id] = (records[id] ?? V1PracticeRecord(lessonId: id))
      .withRun(s, DateTime.utc(2026, 11, 2));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ContentRepository repo;
  late CueTextResolver cueText;
  final catalog = catalog05f();

  bool measured(V1CourseLesson l) =>
      l.availability == V1LessonAvailability.measured;
  bool free(String id) => isFreeV1Lesson(id, paidFeaturesAvailable: true);

  /// Every lesson of the course before [id] ([id] itself with [through]).
  List<String> before(String id, {bool through = false}) {
    final at = catalog.orderedIds.indexOf(id);
    expect(at, greaterThanOrEqualTo(0), reason: id);
    return catalog.orderedIds.take(through ? at + 1 : at).toList();
  }

  final firstPaid = catalog.lessons.firstWhere(
    (l) => measured(l) && !free(l.id),
  );

  setUpAll(() async {
    await prepareRootTranslations();
    repo = await ContentRepository.load();
    cueText = await CueTextResolver.load();
  });
  setUp(resetAudioCaptureCoordinatorForTest);
  setUp(useTemporaryAppFolder);

  Widget app(Widget home) => ContentRepositoryScope(
    repo: repo,
    cueText: cueText,
    child: MaterialApp(
      locale: const Locale('en'),
      supportedLocales: appSupportedLocales,
      localizationsDelegates: appLocalizationsDelegates,
      home: home,
    ),
  );

  Widget stage(
    Rig05f rig,
    V1PracticeProgress records, {
    Future<bool> Function()? paid,
    bool playsWell = true,
    AudioInputController? audio,
  }) => StageHomeScreen(
    catalog: catalog,
    progressFactory: (_) => records,
    checksFactory: (_) => Checks05f(),
    controllerFactory: (score, tempo, criteria) =>
        rig.controller = PracticeSessionController(
          score: score,
          tempo: tempo,
          audio: audio ?? rig.audio,
          criteria: criteria,
          localClockUs: () => rig.local,
          analyzer: (_) async => NoteJudgement(
            playsWell ? PracticeMark.correct : PracticeMark.differentNote,
          ),
        ),
    seed: 1,
    setupStore: MemorySetupProfileStore(),
    micStatus: () async => PermissionStatus.granted,
    weeklyGoalLoader: () async => null,
    paidFeaturesAvailable: true,
    paidAccessCheck: paid,
  );

  Future<void> frames(WidgetTester t, [int rounds = 8]) async {
    for (var i = 0; i < rounds; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 2)),
      );
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> show(WidgetTester t, Widget home) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(app(home));
    await settleStageRoot(t);
  }

  Future<void> tap(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pump();
    await t.tap(f);
    await frames(t);
  }

  Future<void> closePage(WidgetTester t) async {
    await t.binding.handlePopRoute();
    await frames(t);
  }

  String shown(WidgetTester t) => t
      .widget<PracticeLoopScreen>(
        find.byType(PracticeLoopScreen, skipOffstage: false),
      )
      .lesson
      .id;

  /// The whole line on the stage, to the result page.
  /// (or only to the stored pass, when the result still waits).
  Future<void> playThrough(
    WidgetTester t,
    Rig05f rig, {
    V1PracticeRecord? Function()? untilPassed,
  }) async {
    final c = rig.controller!;
    await tap(t, find.byKey(const Key('practice-start')));
    await t.pump(const Duration(seconds: 3)); // the preview, if any
    var at = rig.local;
    for (
      var i = 0;
      i < 2000 && find.byType(PracticeResultScreen).evaluate().isEmpty;
      i++
    ) {
      if (untilPassed?.call()?.passed ?? false) return;
      if (!c.running) {
        await t.runAsync(() => Future<void>.delayed(Duration.zero));
        await t.pump(const Duration(milliseconds: 10));
        continue;
      }
      final x = Float64List(4800);
      for (var k = 0; k < x.length; k++) {
        x[k] = k.isEven ? .001 : -.001;
      }
      rig.channel.pushChunk(x, sampleRate: 48000, tNativeUs: at);
      at += 100000;
      rig.local = at;
      await t.pump();
      if (rig.channel.metronome != null && c.timeline == null) {
        rig.channel.pushMetronomeAnchor(at + 200000);
        await t.pump();
      }
      c.tick();
      await t.pump();
    }
    await frames(t);
    expect(find.byType(PracticeResultScreen), findsOneWidget);
  }

  /// The first permission question of a fresh install: it comes before the
  /// controller starts, so the stage cannot see a run yet.
  void askForMicrophone(Completer<PermissionStatus> answer) {
    MicPermissionGate.resetForTest();
    MicPermissionGate.status = () async => PermissionStatus.denied;
    MicPermissionGate.request = () => answer.future;
    addTearDown(() {
      MicPermissionGate.resetForTest();
      MicPermissionGate.knownGranted = true;
    });
  }

  Future<void> closeResult(WidgetTester t) async {
    await closePage(t);
    expect(find.byType(PracticeResultScreen), findsNothing);
  }

  group('a lesson passed on the stage', () {
    testWidgets('gives way to the next one when the result is closed', (
      t,
    ) async {
      final rig = Rig05f();
      final records = _Records();
      await show(t, stage(rig, records));
      final first = shown(t);
      await playThrough(t, rig);
      expect(records.records[first]!.passed, isTrue, reason: 'a real pass');
      expect(shown(t), first, reason: 'the result still belongs to it');
      await closeResult(t);
      final second = shown(t);
      expect(second, isNot(first));
      expect(records.records.containsKey(second), isFalse);
      expect(find.byKey(const Key('stage-home')), findsOneWidget);

      // And on from there, without leaving the stage.
      await playThrough(t, rig);
      expect(records.records[second]!.passed, isTrue);
      await closeResult(t);
      expect(shown(t), isNot(anyOf(first, second)));
      await dispose05f(t, rig);
    });

    testWidgets('the result leads to it', (t) async {
      final rig = Rig05f();
      final records = _Records();
      await show(t, stage(rig, records));
      final first = shown(t);
      final c = rig.controller!;
      c.tempo = c.tempo.withBpm(c.tempo.targetBpm);
      await playThrough(t, rig);
      expect(records.records[first]!.completed, isTrue);
      final step = find.byKey(const Key('result-next-step'));
      expect(find.text('Go to the next lesson'), findsOneWidget);
      // O2-096: it says what the pass opened. The next lesson was open all
      // along; only the pass of a checkpoint opens a module.
      expect(find.byKey(const Key('result-next-opened')), findsNothing);
      await tap(t, step);
      expect(find.byKey(const Key('stage-home')), findsOneWidget);
      expect(shown(t), isNot(first));
      await dispose05f(t, rig);
    });

    testWidgets('the result of a checkpoint says that a module is open', (
      t,
    ) async {
      final gate = catalog.lessons.firstWhere(
        (l) =>
            measured(l) &&
            V1CourseState(
              catalog,
              _Records(before(l.id)).records,
              const {},
            ).passOpensUnit(l),
      );
      final rig = Rig05f();
      final records = _Records(before(gate.id));
      await show(t, stage(rig, records, paid: () async => true));
      expect(shown(t), gate.id);
      final c = rig.controller!;
      c.tempo = c.tempo.withBpm(c.tempo.targetBpm);
      await playThrough(t, rig);
      expect(records.records[gate.id]!.passed, isTrue);
      expect(find.byKey(const Key('result-next-opened')), findsOneWidget);
      expect(find.text('The next module is open.'), findsOneWidget);
      await dispose05f(t, rig);
    });

    testWidgets('"Try again" keeps the lesson; closing later moves on', (
      t,
    ) async {
      final rig = Rig05f();
      await show(t, stage(rig, _Records()));
      final first = shown(t);
      await playThrough(t, rig);
      await tap(t, find.byKey(const Key('result-retry')));
      expect(find.byType(PracticeResultScreen), findsNothing);
      expect(shown(t), first);
      await playThrough(t, rig);
      await closeResult(t);
      expect(shown(t), isNot(first));
      await dispose05f(t, rig);
    });

    testWidgets('a run that was not passed keeps the lesson', (t) async {
      final rig = Rig05f();
      final records = _Records();
      await show(t, stage(rig, records, playsWell: false));
      final first = shown(t);
      await playThrough(t, rig);
      expect(records.records[first]!.passed, isFalse);
      expect(find.text('Go to the next lesson'), findsNothing);
      await closeResult(t);
      expect(shown(t), first);
      await dispose05f(t, rig);
    });

    for (final passes in [true, false]) {
      testWidgets('O2-057: the age question comes after the result, '
          '${passes ? 'passed' : 'not passed'}', (t) async {
        final rig = Rig05f();
        final missing = Completer<bool>();
        final slow = Completer<bool>();
        var member = Future<bool>.value(false);
        // As below: the way from the run to its result is slow.
        final last = catalog.lessons.lastWhere(
          (l) => measured(l) && free(l.id),
        );
        final records = _Records(before(firstPaid.id))..records.remove(last.id);
        final userId = ValueNotifier<String?>('u1');
        addTearDown(userId.dispose);
        await show(
          t,
          AccountScope(
            currentUserId: 'u1',
            connection: AccountConnection(
              userId: userId,
              pageBuilder: (_) => const SizedBox(),
              ageQuestion: AgeQuestion(
                missing: () => missing.future,
                pageBuilder: (_) => const Scaffold(body: Text('AGE_QUESTION')),
              ),
            ),
            child: stage(rig, records, paid: () => member, playsWell: passes),
          ),
        );
        final question = find.text('AGE_QUESTION');
        if (passes) {
          member = slow.future;
          await playThrough(
            t,
            rig,
            untilPassed: () => records.records[last.id],
          );
          expect(find.byType(PracticeResultScreen), findsNothing);
          missing.complete(true);
          await frames(t, 3);
          expect(question, findsNothing, reason: 'the result is on its way');
          await t.pump(stageNextLessonTimeout);
          await frames(t);
          expect(find.byType(PracticeResultScreen), findsOneWidget);
        } else {
          await playThrough(t, rig);
          missing.complete(true);
          await frames(t);
        }
        expect(question, findsNothing, reason: 'the result is open');
        await closeResult(t);
        expect(question, findsOneWidget);
        if (!slow.isCompleted) slow.complete(false);
        await dispose05f(t, rig);
      });
    }

    testWidgets('while the result is on its way, Play and the handles wait', (
      t,
    ) async {
      final rig = Rig05f();
      final slow = Completer<bool>();
      var member = Future<bool>.value(false);
      // One free lesson is left: what follows it needs a membership, and that
      // answer is slow.
      final last = catalog.lessons.lastWhere((l) => measured(l) && free(l.id));
      final records = _Records(before(firstPaid.id))..records.remove(last.id);
      await show(t, stage(rig, records, paid: () => member));
      expect(shown(t), last.id);
      member = slow.future;
      await playThrough(t, rig, untilPassed: () => records.records[last.id]);
      expect(find.byType(PracticeResultScreen), findsNothing);
      await t.tap(find.byKey(const Key('practice-start')));
      await t.pump();
      expect(rig.controller!.running, isFalse, reason: 'no run is lost');
      await t.tap(find.byKey(const Key('stage-handle-other')));
      await t.pump();
      expect(find.byKey(const Key('stage-library-entry')), findsNothing);
      // The result does not wait longer than its limit.
      await t.pump(stageNextLessonTimeout);
      await frames(t);
      expect(find.byType(PracticeResultScreen), findsOneWidget);
      expect(find.text('Go to the next lesson'), findsNothing);
      member = Future<bool>.value(true);
      slow.complete(true);
      await closeResult(t);
      expect(shown(t), firstPaid.id);
      await dispose05f(t, rig);
    });

    testWidgets('an answer that arrives during a start waits for its end', (
      t,
    ) async {
      final rig = Rig05f();
      final slow = Completer<bool>();
      var member = Future<bool>.value(false);
      final ask = Completer<PermissionStatus>();
      final audio = AudioInputController(
        channel: rig.channel,
        requestMicrophonePermission: () => ask.future,
        pcmDeliveryTimeout: const Duration(minutes: 5),
      );
      askForMicrophone(ask);
      await show(
        t,
        stage(
          rig,
          _Records(before(firstPaid.id)),
          paid: () => member,
          audio: audio,
        ),
      );
      final during = shown(t);
      member = slow.future;
      await openSettingsFromStage(t);
      await closePage(t);
      await tap(t, find.byKey(const Key('stage-layer-close')));
      await t.tap(find.byKey(const Key('practice-start')));
      await t.pump();
      // The system's microphone question is open; now the answer comes.
      member = Future<bool>.value(true);
      slow.complete(true);
      await frames(t, 3);
      expect(shown(t), during);
      ask.complete(PermissionStatus.granted);
      await frames(t, 12); // the gate waits for a quiet moment
      await listen05f(t, rig);
      expect(rig.controller!.running, isTrue, reason: 'the start went on');
      await t.tap(find.byKey(const Key('practice-stop')));
      await frames(t);
      if (find.byType(PracticeResultScreen).evaluate().isNotEmpty) {
        await closeResult(t);
      }
      expect(shown(t), firstPaid.id);
      await dispose05f(t, rig);
      await t.runAsync(audio.dispose);
    });

    testWidgets('an answer that arrives while Play asks for the membership', (
      t,
    ) async {
      final rig = Rig05f();
      final reading = Completer<bool>();
      final asking = Completer<bool>();
      var member = Future<bool>.value(true);
      final records = _Records(before(firstPaid.id));
      await show(t, stage(rig, records, paid: () => member));
      expect(shown(t), firstPaid.id);
      member = reading.future;
      await openSettingsFromStage(t);
      records.complete(firstPaid.id);
      await closePage(t);
      await tap(t, find.byKey(const Key('stage-layer-close')));
      member = asking.future;
      await t.tap(find.byKey(const Key('practice-start')));
      await t.pump();
      reading.complete(true);
      await frames(t, 3);
      expect(shown(t), firstPaid.id, reason: 'not rebuilt under the start');
      // Refused: nothing runs, so the stage moves on now.
      asking.complete(false);
      await frames(t);
      expect(shown(t), isNot(firstPaid.id));
      await dispose05f(t, rig);
    });

    // O2-065: the learner goes on while the microphone question is open. The
    // start is dropped; the answer that Play held back is read all the same.
    for (final way in ['a layer', 'a page', 'another app']) {
      testWidgets('O2-065: a start dropped because of $way lets the stage move '
          'on', (t) async {
        final rig = Rig05f();
        final slow = Completer<bool>();
        var member = Future<bool>.value(false);
        final ask = Completer<PermissionStatus>();
        askForMicrophone(ask);
        var questions = 0;
        MicPermissionGate.request = () {
          questions++;
          return ask.future;
        };
        await show(
          t,
          stage(rig, _Records(before(firstPaid.id)), paid: () => member),
        );
        final during = shown(t);
        member = slow.future;
        await openSettingsFromStage(t);
        await closePage(t);
        await tap(t, find.byKey(const Key('stage-layer-close')));
        await t.tap(find.byKey(const Key('practice-start')));
        await t.pump();
        member = Future<bool>.value(true);
        slow.complete(true);
        await frames(t, 3);
        expect(shown(t), during, reason: 'held back');
        final app = t.binding;
        switch (way) {
          case 'a layer':
            await t.tap(find.byKey(const Key('stage-handle-setup')));
          case 'a page':
            unawaited(
              Navigator.of(
                t.element(find.byType(StageHomeScreen)),
              ).push(MaterialPageRoute<void>(builder: (_) => const Scaffold())),
            );
          default:
            app.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
            app.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
            app.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        }
        await frames(t, 3);
        ask.complete(PermissionStatus.granted);
        await frames(t, 12); // the gate waits for a quiet moment
        await t.pump(const Duration(seconds: 5));
        if (way == 'a page') await closePage(t);
        if (way == 'another app') {
          app.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
          app.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
          app.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        }
        await frames(t);
        expect(rig.controller?.running ?? false, isFalse);
        expect(questions, 1);
        expect(shown(t), firstPaid.id);
        if (way == 'a layer') {
          await tap(t, find.byKey(const Key('stage-layer-close')));
          expect(shown(t), firstPaid.id);
        }
        await dispose05f(t, rig);
      });
    }

    testWidgets('an answer that Play held back does not end a paused run', (
      t,
    ) async {
      final rig = Rig05f();
      final slow = Completer<bool>();
      var member = Future<bool>.value(false);
      await show(
        t,
        stage(rig, _Records(before(firstPaid.id)), paid: () => member),
      );
      final during = shown(t);
      member = slow.future;
      await openSettingsFromStage(t);
      await closePage(t);
      await tap(t, find.byKey(const Key('stage-layer-close')));
      await t.tap(find.byKey(const Key('practice-start')));
      await t.pump(const Duration(milliseconds: 50));
      member = Future<bool>.value(true);
      slow.complete(true);
      await t.pump(const Duration(seconds: 3)); // the preview, if any
      await listen05f(t, rig);
      final c = rig.controller!;
      expect(c.phase, PracticePhase.running);
      // A call comes in.
      await t.runAsync(c.pauseForBackground);
      await frames(t);
      expect(c.phase, PracticePhase.paused);
      // Another phone's results and a page opened meanwhile change nothing.
      progressMerged.value++;
      await openSettingsFromStage(t);
      await closePage(t);
      await tap(t, find.byKey(const Key('stage-layer-close')));
      expect(shown(t), during);
      expect(identical(rig.controller, c), isTrue, reason: 'the same run');
      expect(find.byKey(const Key('practice-resume')), findsOneWidget);
      // O2-065: Continue, dropped because a layer opens, leaves it paused.
      final ask = Completer<PermissionStatus>();
      askForMicrophone(ask);
      await t.tap(find.byKey(const Key('practice-resume')));
      await t.pump();
      await t.tap(find.byKey(const Key('stage-handle-setup')));
      await frames(t, 3);
      ask.complete(PermissionStatus.granted);
      await frames(t, 12);
      await tap(t, find.byKey(const Key('stage-layer-close')));
      expect(shown(t), during);
      expect(identical(rig.controller, c), isTrue, reason: 'the same run');
      expect(c.phase, PracticePhase.paused);
      expect(find.byKey(const Key('practice-resume')), findsOneWidget);
      await dispose05f(t, rig);
    });

    testWidgets('an answer that arrives during a run is not lost', (t) async {
      final rig = Rig05f();
      final slow = Completer<bool>();
      var member = Future<bool>.value(false);
      await show(
        t,
        stage(rig, _Records(before(firstPaid.id)), paid: () => member),
      );
      expect(free(shown(t)), isTrue);
      // The learner bought on another page; the answer comes late.
      member = slow.future;
      await openSettingsFromStage(t);
      await closePage(t);
      await tap(t, find.byKey(const Key('stage-layer-close')));
      final during = shown(t);
      await t.tap(find.byKey(const Key('practice-start')));
      await t.pump();
      await t.pump(const Duration(milliseconds: 50));
      member = Future<bool>.value(true);
      slow.complete(true);
      await frames(t, 2);
      expect(shown(t), during, reason: 'a run is never taken away');
      await t.pump(const Duration(seconds: 3)); // the preview, if any
      await listen05f(t, rig);
      expect(rig.controller!.running, isTrue);
      await t.tap(find.byKey(const Key('practice-stop')));
      await frames(t);
      if (find.byType(PracticeResultScreen).evaluate().isNotEmpty) {
        await closeResult(t);
      }
      expect(shown(t), firstPaid.id);
      await dispose05f(t, rig);
    });
  });

  group('results of another phone', () {
    testWidgets('move an untouched stage on, without the loading state', (
      t,
    ) async {
      final rig = Rig05f();
      final records = _Records();
      await show(t, stage(rig, records));
      final first = shown(t);
      records.complete(first);
      progressMerged.value++;
      await t.pump();
      expect(shown(t), first, reason: 'it stays until the answer is there');
      await frames(t);
      expect(shown(t), isNot(first));
      await dispose05f(t, rig);
    });

    testWidgets('never take a lesson away during a start or after it', (
      t,
    ) async {
      final rig = Rig05f();
      final ask = Completer<PermissionStatus>();
      final audio = AudioInputController(
        channel: rig.channel,
        requestMicrophonePermission: () => ask.future,
        pcmDeliveryTimeout: const Duration(minutes: 5),
      );
      final records = _Records();
      askForMicrophone(ask);
      await show(t, stage(rig, records, audio: audio));
      final first = shown(t);
      await t.tap(find.byKey(const Key('practice-start')));
      await t.pump();
      // The system's microphone question is open; now the other phone's pass
      // of this lesson comes in.
      records.complete(first);
      progressMerged.value++;
      await frames(t, 3);
      expect(shown(t), first);
      ask.complete(PermissionStatus.granted);
      await frames(t, 12); // the gate waits for a quiet moment
      await listen05f(t, rig);
      expect(rig.controller!.running, isTrue, reason: 'the start went on');
      progressMerged.value++;
      await frames(t, 3);
      expect(rig.controller!.running, isTrue);
      await t.tap(find.byKey(const Key('practice-stop')));
      await frames(t);
      if (find.byType(PracticeResultScreen).evaluate().isNotEmpty) {
        await tap(t, find.byKey(const Key('result-retry')));
      }
      progressMerged.value++;
      await frames(t);
      expect(shown(t), first, reason: 'played in this visit');
      await dispose05f(t, rig);
      await t.runAsync(audio.dispose);
    });

    testWidgets('never take a lesson away while the membership is asked', (
      t,
    ) async {
      final rig = Rig05f();
      final slow = Completer<bool>();
      var member = Future<bool>.value(true);
      final records = _Records(before(firstPaid.id));
      await show(t, stage(rig, records, paid: () => member));
      expect(shown(t), firstPaid.id);
      member = slow.future;
      await t.tap(find.byKey(const Key('practice-start')));
      await t.pump();
      member = Future<bool>.value(true);
      records.complete(firstPaid.id);
      progressMerged.value++;
      await frames(t, 3);
      expect(shown(t), firstPaid.id);
      slow.complete(false);
      await frames(t, 3);
      await dispose05f(t, rig);
    });
  });

  testWidgets('a next lesson passed on the other phone while the result is '
      'open is not shown', (t) async {
    final rig = Rig05f();
    final records = _Records();
    await show(t, stage(rig, records));
    final first = shown(t);
    final ids = [
      for (final l in catalog.lessons)
        if (measured(l)) l.id,
    ];
    final second = ids[ids.indexOf(first) + 1];
    await playThrough(t, rig);
    records.complete(second);
    progressMerged.value++;
    await frames(t, 2);
    expect(shown(t), first);
    await closeResult(t);
    expect(shown(t), isNot(anyOf(first, second)));
    await dispose05f(t, rig);
  });

  group('a member stays near their place', () {
    for (final id in const ['gtr-s2-m07-11', 'gtr-s2-m08-09']) {
      testWidgets('next lesson not measured: $id', (t) async {
        expect(measured(catalog.lesson(id)!), isFalse, reason: 'the case');
        final rig = Rig05f();
        await show(t, stage(rig, _Records(before(id)), paid: () async => true));
        expect(shown(t), startsWith('gtr-s2-'));
        await dispose05f(t, rig);
      });
    }

    testWidgets('done up to and with gtr-s2-m08-09', (t) async {
      final rig = Rig05f();
      final done = before('gtr-s2-m08-09', through: true);
      await show(t, stage(rig, _Records(done), paid: () async => true));
      expect(shown(t), isNot(startsWith('gtr-s1-')));
      await dispose05f(t, rig);
    });

    testWidgets('the whole course done: the last lesson, not the first', (
      t,
    ) async {
      final rig = Rig05f();
      final all = _Records(catalog.orderedIds);
      await show(t, stage(rig, all, paid: () async => true));
      expect(shown(t), catalog.lessons.lastWhere(measured).id);
      await dispose05f(t, rig);
    });

    testWidgets('no place past level 1 sends a member back to level 1', (
      t,
    ) async {
      final rig = Rig05f();
      // One lesson of every paid unit that cannot be shown here, else its first.
      final units = catalog.units.where((u) => !free(u.lessons.first.id));
      for (final l in units.map(
        (u) => u.lessons.firstWhere(
          (l) => !measured(l),
          orElse: () => u.lessons.first,
        ),
      )) {
        // The very first paid lessons may have only level 1 behind them.
        final at = catalog.orderedIds.indexOf(l.id);
        final paidBehind = catalog.lessons
            .take(at + 1)
            .any((b) => measured(b) && !free(b.id));
        if (!paidBehind) continue;
        await show(
          t,
          KeyedSubtree(
            key: ValueKey(l.id),
            child: stage(rig, _Records(before(l.id)), paid: () async => true),
          ),
        );
        expect(shown(t), isNot(startsWith('gtr-s1-')), reason: l.id);
      }
      await dispose05f(t, rig);
    });

    testWidgets('not a member at the same place: a free lesson', (t) async {
      final rig = Rig05f();
      final done = _Records(before('gtr-s2-m08-09'));
      await show(t, stage(rig, done, paid: () async => false));
      expect(free(shown(t)), isTrue);
      await dispose05f(t, rig);
    });

    testWidgets('a lesson left out in level 1 does not pull a member back', (
      t,
    ) async {
      final rig = Rig05f();
      final done = _Records(before('gtr-s2-m07-01'));
      final left = catalog.lessons.firstWhere(
        (l) => measured(l) && !catalog.units.any((u) => u.gate.id == l.id),
      );
      expect(left.id, startsWith('gtr-s1-'));
      done.records.remove(left.id);
      await show(t, stage(rig, done, paid: () async => true));
      expect(shown(t), startsWith('gtr-s2-'));
      await dispose05f(t, rig);
    });

    testWidgets(
      'a membership answer that never comes keeps what stands there',
      (t) async {
        final rig = Rig05f();
        Future<bool> Function() paid = () async => true;
        final done = _Records(before(firstPaid.id));
        await show(t, stage(rig, done, paid: () => paid()));
        expect(shown(t), firstPaid.id);
        var asked = false;
        paid = () {
          asked = true;
          return Completer<bool>().future;
        };
        await openSettingsFromStage(t);
        await closePage(t);
        // The stage reads its files first; the time limit starts here.
        await pumpUntilTrue(t, () => asked, 'the membership is asked for');
        await t.pump(stagePaidCheckTimeout);
        await frames(t);
        expect(shown(t), firstPaid.id);
        await dispose05f(t, rig);
      },
    );
  });

  group('a purchase reaches the stage', () {
    late bool paid;
    setUp(() => paid = false);

    AccountConnection connection({MembershipResume? resume}) {
      final user = ValueNotifier<String?>('u1');
      addTearDown(user.dispose);
      return AccountConnection(
        userId: user,
        pageBuilder: (_) => const Scaffold(body: Text('account page')),
        membershipPageBuilder: (_) =>
            const Scaffold(body: Text('membership page')),
        membershipResume: resume,
        hasPaidAccess: () async => paid,
      );
    }

    for (final (key, page) in const [
      ('stage-device-account', 'account page'),
      ('stage-device-membership', 'membership page'),
    ]) {
      testWidgets('made on the $page', (t) async {
        final rig = Rig05f();
        await show(
          t,
          AccountScope(
            currentUserId: 'u1',
            connection: connection(),
            child: stage(rig, _Records(before(firstPaid.id))),
          ),
        );
        expect(free(shown(t)), isTrue);
        await tap(t, find.byKey(const Key('stage-handle-setup')));
        await tap(t, find.byKey(Key(key)));
        expect(find.text(page), findsOneWidget);
        paid = true;
        await closePage(t);
        expect(shown(t), firstPaid.id);
        await dispose05f(t, rig);
      });
    }

    testWidgets('continued after signing in', (t) async {
      final rig = Rig05f();
      final resume = MembershipResume()..hold(const MembershipIntent.restore());
      final account = connection(resume: resume);
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        AccountScope(
          currentUserId: 'u1',
          connection: account,
          child: app(
            MembershipResumeHost(
              connection: account,
              userId: 'u1',
              child: stage(rig, _Records(before(firstPaid.id))),
            ),
          ),
        ),
      );
      await waitFor(t, find.text('membership page'), what: 'the resumed page');
      await waitFor(
        t,
        find.byType(PracticeLoopScreen, skipOffstage: false),
        what: 'the stage under it',
      );
      await frames(t);
      expect(free(shown(t)), isTrue, reason: 'loaded before the purchase');
      paid = true;
      await closePage(t);
      expect(shown(t), firstPaid.id);
      await dispose05f(t, rig);
    });
  });

  group('opened by keyboard, the focus is in the new page', () {
    for (final (key, screen) in const [
      ('stage-library-entry', LibraryScreen),
      ('stage-guitar-courses-entry', InstrumentScreenRoute),
    ]) {
      testWidgets(key, (t) async {
        final rig = Rig05f();
        await show(t, stage(rig, _Records()));

        bool inside(Finder f) {
          final focus = FocusManager.instance.primaryFocus?.context;
          final target = f.evaluate().firstOrNull;
          if (focus == null || target == null) return false;
          var found = identical(focus, target);
          focus.visitAncestorElements((e) {
            found |= identical(e, target);
            return !found;
          });
          return found;
        }

        Future<void> open(Key button) async {
          for (var i = 0; i < 80 && !inside(find.byKey(button)); i++) {
            await t.sendKeyEvent(LogicalKeyboardKey.tab);
            await t.pump();
          }
          expect(inside(find.byKey(button)), isTrue, reason: '$button');
          await t.sendKeyEvent(LogicalKeyboardKey.enter);
          await frames(t);
        }

        await open(const Key('stage-handle-other'));
        await open(Key(key));
        expect(find.byType(screen), findsOneWidget);
        final focus = FocusManager.instance.primaryFocus!.context!;
        expect(
          ModalRoute.of(focus),
          same(ModalRoute.of(t.element(find.byType(screen)))),
          reason: 'not on the stage it covers',
        );
        await t.sendKeyEvent(LogicalKeyboardKey.tab);
        await t.pump();
        expect(inside(find.byType(screen)), isTrue);

        // Back: the focus is on the stage again.
        await closePage(t);
        expect(find.byType(screen), findsNothing);
        expect(inside(find.byKey(const Key('stage-handle-other'))), isTrue);
        await dispose05f(t, rig);
      });
    }
  });
}
