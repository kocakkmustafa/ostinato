// O2-059: "could not be checked" is neither "a member" nor "not a member". The
// stage opens nothing paid, says it, offers to try again, and asks by itself.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/account_connection.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/course_access.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/design/app_scope.dart';
import 'package:ostinato/app/membership_recheck.dart';
import 'package:ostinato/app/ostinato_paid_access.dart';
import 'package:ostinato/app/practice/loop/practice_loop_screen.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_practice_catalog.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';
import 'package:ostinato/app/stage/ghost_policy.dart';
import 'package:ostinato/app/stage/ghost_store.dart';
import 'package:ostinato/app/stage/next_day_repeat.dart';
import 'package:ostinato/app/stage/stage_home_screen.dart';
import 'package:permission_handler/permission_handler.dart';

import 'support/localized_widget_ready.dart';
import 'support/slow_disk.dart';
import 'support/stage_root.dart';
import 'support/ux_05f_rig.dart';

final class _Records implements V1PracticeProgress {
  _Records(Iterable<String> done)
    : _records = {
        for (final id in done)
          id: V1PracticeRecord(
            lessonId: id,
            runs: 1,
            passedAt: DateTime.utc(2026, 11),
            passedBpm: 60,
            completedAt: DateTime.utc(2026, 11),
            completedBpm: 60,
          ),
      };

  final Map<String, V1PracticeRecord> _records;

  @override
  Future<Map<String, V1PracticeRecord>> load() async {
    await slowDisk();
    return Map.of(_records);
  }

  @override
  Future<V1PracticeRecord> recordRun(
    String id,
    PracticeRunSummary s, {
    DateTime? at,
  }) async => _records[id]!;
}

/// The membership question; [answer] null is "could not be checked".
class _Question {
  bool? answer;
  int asked = 0;

  /// The network is slow: the answer waits for this.
  Completer<void>? held;

  Future<bool> call() async {
    asked++;
    await held?.future;
    return answer ?? (throw const MembershipNotChecked());
  }
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const notice = Key('stage-member-unchecked');
  const retry = Key('stage-member-retry');
  const refused = Key('stage-start-unverified');
  late ContentRepository repo;
  late CueTextResolver cueText;
  final catalog = catalog05f();
  final firstPaid = catalog.lessons.firstWhere(
    (l) =>
        l.availability == V1LessonAvailability.measured &&
        !isFreeV1Lesson(l.id, paidFeaturesAvailable: true),
  );
  final before = catalog.orderedIds
      .take(catalog.orderedIds.indexOf(firstPaid.id))
      .toList();

  setUpAll(() async {
    await prepareRootTranslations();
    repo = await ContentRepository.load();
    cueText = await CueTextResolver.load();
  });
  setUp(resetAudioCaptureCoordinatorForTest);
  setUp(useTemporaryAppFolder);
  tearDown(() {
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  });

  var offers = 0;
  var admits = false;
  setUp(() {
    offers = 0;
    admits = false;
  });

  Future<Rig05f> show(
    WidgetTester t,
    _Question question, {
    List<String>? done,
    ValueNotifier<int>? opened,
    GhostStore? ghosts,
  }) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final rig = Rig05f();
    final user = ValueNotifier<String?>('user-a');
    addTearDown(user.dispose);
    await t.pumpWidget(
      ContentRepositoryScope(
        repo: repo,
        cueText: cueText,
        child: AccountScope(
          currentUserId: 'user-a',
          connection: AccountConnection(
            userId: user,
            pageBuilder: (_) => const Text('account page'),
            membershipOpened: opened,
            hasPaidAccess: question.call,
            requirePaidAccess: (_) async {
              offers++;
              return admits;
            },
          ),
          child: MaterialApp(
            locale: const Locale('en'),
            supportedLocales: appSupportedLocales,
            localizationsDelegates: appLocalizationsDelegates,
            home: StageHomeScreen(
              catalog: catalog,
              progressFactory: (_) => _Records(done ?? before),
              checksFactory: (_) => Checks05f(),
              controllerFactory: rig.factory,
              ghostStore: ghosts,
              seed: 1,
              setupStore: MemorySetupProfileStore(),
              micStatus: () async => PermissionStatus.granted,
              weeklyGoalLoader: () async => null,
              paidFeaturesAvailable: true,
            ),
          ),
        ),
      ),
    );
    await settleStageRoot(t);
    return rig;
  }

  Future<void> frames(WidgetTester t) async {
    for (var i = 0; i < 8; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 2)),
      );
      await t.pump(const Duration(milliseconds: 20));
    }
  }

  String shown(WidgetTester t) =>
      t.widget<PracticeLoopScreen>(find.byType(PracticeLoopScreen)).lesson.id;
  bool free(String id) => isFreeV1Lesson(id, paidFeaturesAvailable: true);

  testWidgets('said on the stage, a free lesson is there, no purchase page; '
      '"Try again" brings a member to the paid lesson', (t) async {
    final question = _Question();
    await show(t, question);
    expect(find.byKey(notice), findsOneWidget);
    expect(free(shown(t)), isTrue);
    expect(find.byKey(refused), findsNothing);

    await t.tap(find.byKey(retry));
    await frames(t);
    expect(find.byKey(notice), findsOneWidget);
    question.answer = true;
    await t.tap(find.byKey(retry));
    await frames(t);
    expect(find.byKey(notice), findsNothing);
    expect(shown(t), firstPaid.id);
    expect(offers, 0);
  });

  testWidgets('asks again by itself: a member moves on', (t) async {
    final question = _Question();
    await show(t, question);
    question.answer = true;
    await t.pump(MembershipRecheck.delays.first);
    await frames(t);
    expect(find.byKey(notice), findsNothing);
    expect(shown(t), firstPaid.id);
    expect(offers, 0);
  });

  testWidgets('"not a member" is an answer: the notice goes, the free lesson '
      'stays, nobody asks again', (t) async {
    final question = _Question();
    await show(t, question);
    final id = shown(t);
    question.answer = false;
    await t.pump(MembershipRecheck.delays.first);
    await frames(t);
    expect(find.byKey(notice), findsNothing);
    expect(shown(t), id);
    final asked = question.asked;
    await t.pump(const Duration(minutes: 5));
    expect(question.asked, asked);
    expect(offers, 0);
  });

  testWidgets('someone who is still in the free lessons is not told '
      'anything', (t) async {
    final question = _Question();
    await show(t, question, done: const []);
    expect(find.byKey(notice), findsNothing);
    expect(question.asked, 0);
  });

  testWidgets('a run that has begun is not disturbed', (t) async {
    final question = _Question();
    final rig = await show(t, question);
    final id = shown(t);
    await t.ensureVisible(find.byKey(const Key('practice-start')));
    await t.tap(find.byKey(const Key('practice-start')));
    await frames(t);
    await t.pump(const Duration(seconds: 3));
    await frames(t);
    expect(rig.controller!.running, isTrue);
    expect(find.byKey(notice), findsNothing);
    final asked = question.asked;
    question.answer = true;
    await t.pump(const Duration(minutes: 1));
    await frames(t);
    expect(question.asked, asked);
    expect(rig.controller!.running, isTrue);
    expect(shown(t), id);
  });

  testWidgets('the lesson that was just played stays when the answer comes '
      'by itself', (t) async {
    final question = _Question();
    final rig = await show(t, question);
    final id = shown(t);
    await t.ensureVisible(find.byKey(const Key('practice-start')));
    await t.tap(find.byKey(const Key('practice-start')));
    await frames(t);
    await t.pump(const Duration(seconds: 3));
    await frames(t);
    await t.runAsync(() async => rig.controller!.stop());
    await frames(t);
    expect(rig.controller!.running, isFalse);
    expect(find.byKey(notice), findsOneWidget);
    await t.tap(find.byKey(retry));
    await frames(t);
    expect(shown(t), id);
    question.answer = true;
    await t.pump(const Duration(minutes: 1));
    await frames(t);
    expect(find.byKey(notice), findsNothing);
    expect(shown(t), id, reason: 'never under the learner');
  });

  testWidgets('a start that never came (the microphone question was left): '
      'the stage goes on', (t) async {
    final question = _Question()..answer = false;
    final opened = ValueNotifier(0);
    addTearDown(opened.dispose);
    await show(t, question, opened: opened);
    final id = shown(t);
    final screen = t.widget<PracticeLoopScreen>(
      find.byType(PracticeLoopScreen),
    );
    screen.onStarted!();
    question.answer = true;
    opened.value++;
    await frames(t);
    expect(shown(t), id, reason: 'a start is on its way');
    binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pump(const Duration(seconds: 9));
    await frames(t);
    expect(shown(t), id);
    await t.pump(const Duration(seconds: 2));
    await frames(t);
    expect(shown(t), firstPaid.id);
  });

  testWidgets('a start that still waits for the phone to come back is not '
      'given up meanwhile', (t) async {
    final question = _Question()..answer = false;
    final opened = ValueNotifier(0);
    addTearDown(opened.dispose);
    await show(t, question, opened: opened);
    final id = shown(t);
    t.widget<PracticeLoopScreen>(find.byType(PracticeLoopScreen)).onStarted!();
    question.answer = true;
    opened.value++;
    await frames(t);
    // Back from the question, and at once the shade over the app.
    binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed)
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await t.pump(const Duration(seconds: 20));
    await frames(t);
    expect(shown(t), id, reason: 'the start goes on when the app is back');
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pump(const Duration(seconds: 11));
    await frames(t);
    expect(shown(t), firstPaid.id);
  });

  testWidgets('Play refused on a paid lesson: said, no purchase page, and the '
      'line goes by itself', (t) async {
    final question = _Question()..answer = true;
    await show(t, question);
    expect(shown(t), firstPaid.id);
    question.answer = null;
    await t.ensureVisible(find.byKey(const Key('practice-start')));
    await t.tap(find.byKey(const Key('practice-start')));
    await frames(t);
    expect(find.byKey(refused), findsOneWidget);
    expect(find.byKey(notice), findsNothing, reason: 'said once');
    expect(offers, 0);
    question.answer = true;
    await t.pump(MembershipRecheck.delays.first);
    await frames(t);
    expect(find.byKey(refused), findsNothing);
    expect(shown(t), firstPaid.id);
  });

  testWidgets('Play on a paid lesson, and the learner has gone on when the '
      'answer comes: no gate, no run, and Play is there again (O2-065)', (
    t,
  ) async {
    final question = _Question()..answer = true;
    final rig = await show(t, question);
    expect(shown(t), firstPaid.id);
    question.held = Completer<void>();
    final before = question.asked;
    await t.ensureVisible(find.byKey(const Key('practice-start')));
    await t.tap(find.byKey(const Key('practice-start')));
    await frames(t);
    expect(question.asked, before + 1);
    final navigator = t.state<NavigatorState>(find.byType(Navigator).first);
    unawaited(
      navigator.push(
        MaterialPageRoute<void>(builder: (_) => const Text('on top')),
      ),
    );
    await t.pump(const Duration(seconds: 1));
    question.held!.complete();
    question.held = null;
    await frames(t);
    expect(offers, 0);
    expect(find.text('on top'), findsOneWidget);
    navigator.pop();
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await frames(t);
    expect(find.byKey(refused), findsNothing);
    expect(rig.permissionCalls, 0, reason: 'no microphone');
    // The person is on the stage again: the same tap asks the gate.
    await t.ensureVisible(find.byKey(const Key('practice-start')));
    await t.pump();
    await t.tap(find.byKey(const Key('practice-start')));
    await frames(t);
    expect(offers, 1);
  });

  testWidgets('Play on a paid lesson, and the learner has opened a layer when '
      'the answer comes: no gate over it, and Play is there again (O2-065)', (
    t,
  ) async {
    final question = _Question()..answer = true;
    final rig = await show(t, question);
    expect(shown(t), firstPaid.id);
    question.held = Completer<void>();
    await t.ensureVisible(find.byKey(const Key('practice-start')));
    await t.tap(find.byKey(const Key('practice-start')));
    await frames(t);
    await t.tap(find.byKey(const Key('stage-handle-path')));
    await frames(t);
    await t.pump(const Duration(seconds: 1));
    expect(find.byKey(const Key('stage-layer-close')), findsOneWidget);
    // No member after all: the gate would open the membership page.
    question.answer = false;
    question.held!.complete();
    question.held = null;
    await frames(t);
    expect(offers, 0);
    expect(rig.permissionCalls, 0, reason: 'no microphone');
    // Back on the stage: the same tap asks the gate.
    question.answer = true;
    await t.tap(find.byKey(const Key('stage-layer-close')));
    await frames(t);
    await t.pump(const Duration(seconds: 1));
    await t.ensureVisible(find.byKey(const Key('practice-start')));
    await t.pump();
    await t.tap(find.byKey(const Key('practice-start')));
    await frames(t);
    expect(offers, 1);
  });

  for (final gone in [false, true]) {
    testWidgets('the bar that comes back from a paid lesson: a member '
        '${gone ? 'who has gone on starts nothing' : 'who waits starts it'} '
        '(O2-065)', (t) async {
      final question = _Question()..answer = true;
      admits = true;
      final line = catalog.lessons.firstWhere(
        (l) =>
            !free(l.id) &&
            !(V1PracticeCatalog.scoreOf(l.lesson)?.isRhythmOnly ?? true),
      );
      final rig = await show(
        t,
        question,
        ghosts: MemoryGhostStore(
          GhostState(
            repeats: NextDayRepeatPolicy.startWithoutMeasure(
              const RepeatState(),
              lessonId: line.id,
              score: V1PracticeCatalog.scoreOf(line.lesson)!,
              bpm: 60,
              today: NextDayRepeatPolicy.dayOf(
                DateTime.now().subtract(const Duration(days: 1)),
              ),
            ),
          ),
        ),
      );
      for (final key in ['stage-repeat-due', 'repeat-play-memory']) {
        await t.ensureVisible(find.byKey(Key(key)));
        await t.pump();
        await t.tap(find.byKey(Key(key)));
        await frames(t);
        await t.pump(const Duration(seconds: 1));
      }
      question.held = Completer<void>();
      await t.tap(find.byKey(const Key('practice-start')));
      await frames(t);
      final navigator = t.state<NavigatorState>(find.byType(Navigator).first);
      if (gone) {
        unawaited(
          navigator.push(
            MaterialPageRoute<void>(builder: (_) => const Text('on top')),
          ),
        );
        await t.pump(const Duration(seconds: 1));
      }
      question.held!.complete();
      await frames(t);
      expect(offers, gone ? 0 : 1);
      expect(rig.permissionCalls, gone ? 0 : 1);
    });
  }

  testWidgets('a purchase approved while the stage is there opens the paid '
      'lesson', (t) async {
    final question = _Question()..answer = false;
    final opened = ValueNotifier(0);
    addTearDown(opened.dispose);
    await show(t, question, opened: opened);
    expect(free(shown(t)), isTrue);
    question.answer = true;
    opened.value++;
    await frames(t);
    expect(shown(t), firstPaid.id);
  });

  group('MembershipRecheck', () {
    testWidgets('waits longer each time and stops with an answer', (t) async {
      var asked = 0;
      final recheck = MembershipRecheck(() async => asked++)..wanted = true;
      addTearDown(recheck.dispose);
      await t.pump(const Duration(seconds: 4));
      expect(asked, 0);
      for (final (seconds, count) in [
        (1, 1),
        (15, 2),
        (30, 3),
        (60, 4),
        (60, 5),
      ]) {
        await t.pump(Duration(seconds: seconds));
        expect(asked, count);
      }
      recheck.wanted = false;
      await t.pump(const Duration(minutes: 10));
      expect(asked, 5);
    });

    testWidgets('a question that fails is asked again', (t) async {
      var asked = 0;
      final recheck = MembershipRecheck(() async {
        asked++;
        throw const MembershipNotChecked();
      })..wanted = true;
      addTearDown(recheck.dispose);
      await t.pump(const Duration(seconds: 5));
      await t.pump(const Duration(seconds: 15));
      expect(asked, 2);
      recheck.wanted = false;
    });

    testWidgets('never in the background, at once on the return', (t) async {
      var asked = 0;
      final recheck = MembershipRecheck(() async => asked++)..wanted = true;
      addTearDown(recheck.dispose);
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        binding.handleAppLifecycleStateChanged(state);
      }
      await t.pump(const Duration(minutes: 10));
      expect(asked, 0);
      for (final state in [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        binding.handleAppLifecycleStateChanged(state);
      }
      await t.pump();
      expect(asked, 1);
      recheck.wanted = false;
    });

    testWidgets('disposed: never asks', (t) async {
      var asked = 0;
      final recheck = MembershipRecheck(() async => asked++)..wanted = true;
      recheck.dispose();
      recheck.wanted = false;
      await t.pump(const Duration(minutes: 10));
      expect(asked, 0);
    });
  });
}
