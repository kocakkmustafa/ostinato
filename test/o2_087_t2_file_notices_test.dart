// O2-087-T2: the notices about the learner's own local files. The ear course's
// list of tricky exercises and the weekly goal tell what became of their file;
// the course list, the progress copy and the test parts tell only about the
// files of the signed-in account, and keep the event for the other one.
// Expected texts are LITERAL (not read from the copy classes).
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/account_connection.dart';
import 'package:ostinato/app/course/ear_review_schedule.dart';
import 'package:ostinato/app/course/ear_weak_points_store.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/practice/loop/practice_loop_screen.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_lesson_reader_screen.dart';
import 'package:ostinato/app/practice/loop/v1_practice_list_screen.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';
import 'package:ostinato/app/progress_export.dart';
import 'package:ostinato/app/retention/weekly_goal_card.dart';
import 'package:ostinato/app/retention/weekly_goal_store.dart';
import 'package:ostinato/app/screens/progress_export_card.dart';
import 'package:ostinato/app/stage/device_layer.dart';
import 'package:ostinato/app/stage/listening_off_store.dart';
import 'package:ostinato/app/stage/stage_home_screen.dart';
import 'package:ostinato/app/test_flow/test_flow_screen.dart';
import 'package:ostinato/app/test_flow/test_flow_store.dart';
import 'package:permission_handler/permission_handler.dart';

import 'support/practice_host.dart';
import 'support/pump_until.dart';
import 'support/ux_05f_rig.dart';

const _progressFile = 'v1_practice_progress.v1.json';
const _earFile = EarWeakPointsStore.fileName;
const _newer = '{"schemaVersion":2,"results":"new shape"}';
const _u1 = '00000000-0000-4000-8000-000000000001';
const _earLesson = 'ear-s1-m04-01';
const _testLesson = 'ear-s1-test';

const _earNewer =
    'Your list of tricky ear exercises was written by a newer version of the '
    'app. This version does not show it and does not add new results to it. '
    'The list is separate from your lesson progress.';
const _earDamaged =
    'Your list of tricky ear exercises could not be read, so it starts again. '
    'The damaged file stays on this device. The list is separate from your '
    'lesson progress.';
const _weeklyDamaged =
    'Your weekly goal record could not be read, so the goal and streak start '
    'again. The damaged file stays on this device.';
const _courseDamaged =
    'Your saved lesson progress could not be read, so the course starts from '
    'the beginning. The damaged file stays on this device and is not sent '
    'anywhere. You can reset progress in Settings.';

final _earNotice = find.byKey(const Key('ear-weak-notice'));
final _earCard = find.byKey(const Key('ear-weak-card'));
final _weeklyNotice = find.byKey(const Key('weekly-goal-file-notice'));
final _stageNotice = find.byKey(const Key('stage-file-notice'));
final _play = find.byKey(const Key('practice-start'));

final class _NoScheduler implements EarReviewScheduler {
  @override
  int get fallbackCount => 0;
  @override
  Future<double?> retrievabilityNow(EarReviewInput input) async => null;
}

final class _GatedScheduler implements EarReviewScheduler {
  _GatedScheduler(this.gate);
  final Future<double?> gate;
  int asked = 0;
  @override
  int get fallbackCount => 0;
  @override
  Future<double?> retrievabilityNow(EarReviewInput input) {
    asked++;
    return gate;
  }
}

/// Fails until [ok]; the course's second file, so the first one is read.
final class _FailingChecks implements V1LessonChecks {
  bool ok = false;
  @override
  Future<Map<String, V1LessonCheck>> load() async =>
      ok ? const {} : throw const FileSystemException('read failed');
  @override
  Future<V1LessonCheck> record(
    String lessonId,
    V1CheckEvidence evidence, {
    DateTime? at,
  }) => throw UnimplementedError();
}

/// Reads the real file, then holds the answer until [gate].
final class _SlowProgress
    with V1ProgressFileState
    implements V1PracticeProgress {
  _SlowProgress(this.file, this.gate);
  final V1PracticeProgressStore file;
  final Future<void> gate;
  @override
  bool get fileIsNewer => file.fileIsNewer;
  @override
  bool takeSetAside() => file.takeSetAside();
  @override
  Future<Map<String, V1PracticeRecord>> load() async {
    final records = await file.load();
    await gate;
    return records;
  }

  @override
  Future<V1PracticeRecord> recordRun(
    String lessonId,
    PracticeRunSummary summary, {
    DateTime? at,
  }) => throw UnimplementedError();
}

void main() {
  late Directory dir;
  late V1CourseCatalog ear;
  late V1CourseCatalog guitar;
  const channel = MethodChannel('plugins.flutter.io/path_provider');

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    ear = await V1CourseCatalog.load(course: 'ear');
    guitar = catalog05f();
  });
  setUp(() {
    dir = Directory.systemTemp.createTempSync('o2087t2');
    Directory('${dir.path}/accounts/$_u1').createSync(recursive: true);
    V1ProgressQuarantineNotice.resetForTest();
    V1ProgressNewerSchemaNotice.resetForTest();
    // The app's own stores, on a temporary folder.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (_) async => dir.path);
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    dir.deleteSync(recursive: true);
  });

  File file(String name) => File('${dir.path}/$name');
  List<String> names() => [
    for (final e in dir.listSync(recursive: true).whereType<File>())
      e.path.substring(dir.path.length + 1),
  ];
  String setAsideCopy() => names().singleWhere((n) => n.contains('.corrupt-'));
  EarWeakPointsStore earStore([String? id]) =>
      EarWeakPointsStore(directoryProvider: () async => dir, accountUserId: id);

  /// Lets real reads finish where nothing on the screen will change.
  Future<void> grace(WidgetTester t) async {
    for (var i = 0; i < 25; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 4)),
      );
      await t.pump();
    }
  }

  Future<void> show(
    WidgetTester t,
    Widget screen, {
    ValueNotifier<String?>? user,
    Size size = const Size(900, 5000),
  }) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      practiceHost(
        user == null
            ? screen
            : ValueListenableBuilder(
                valueListenable: user,
                builder: (_, id, _) => AccountScope(
                  currentUserId: id,
                  connection: null,
                  child: screen,
                ),
              ),
      ),
    );
  }

  ValueNotifier<String?> signedIn(String? id) {
    final user = ValueNotifier<String?>(id);
    addTearDown(user.dispose);
    return user;
  }

  Widget list({
    String course = 'ear',
    V1PracticeProgress Function(String?)? progress,
    EarReviewScheduler? scheduler,
  }) => V1PracticeListScreen(
    course: course,
    catalog: Future.value(course == 'ear' ? ear : guitar),
    progressFactory: progress,
    setupStore: MemorySetupProfileStore(),
    paidFeaturesAvailable: false,
    earReviewScheduler: scheduler ?? _NoScheduler(),
  );
  Future<void> seen(WidgetTester t, Finder f, String what) =>
      pumpUntilTrue(t, () => f.evaluate().isNotEmpty, what);

  /// Two results below 80 % = one tricky exercise.
  Future<void> seedWeak(WidgetTester t, [String? id]) => t.runAsync(() async {
    for (final hours in [2, 1]) {
      await earStore(id).record(
        course: 'ear',
        lessonId: _earLesson,
        firstTries: 10,
        matched: 5,
        passed: false,
        at: DateTime.now().toUtc().subtract(Duration(hours: hours)),
      );
    }
  });

  group('ear list', () {
    for (final (name, bytes, text) in [
      ('newer', _newer, _earNewer),
      ('damaged', '{ half', _earDamaged),
    ]) {
      testWidgets('$name file: says so, bytes stay', (t) async {
        final semantics = t.ensureSemantics();
        file(_earFile).writeAsStringSync(bytes);
        await show(t, list());
        await seen(t, _earNotice, 'the notice');
        expect(find.text(text), findsOneWidget);
        expect(_earCard, findsNothing);
        final node = t.getSemantics(_earNotice);
        expect(node.flagsCollection.isLiveRegion, isTrue);
        expect(node.label, text);
        expect(file(_earFile).readAsStringSync(), bytes);
        semantics.dispose();
      });
    }

    for (final (name, bytes) in [('empty', ''), ('missing', null)]) {
      testWidgets('$name file: no notice', (t) async {
        if (bytes != null) file(_earFile).writeAsStringSync(bytes);
        await show(t, list());
        await seen(t, find.byType(ListView), 'the course');
        await grace(t);
        expect(_earNotice, findsNothing);
      });
    }

    testWidgets('good file: the card and no notice', (t) async {
      await seedWeak(t);
      await show(t, list());
      await seen(t, _earCard, 'the card');
      expect(_earNotice, findsNothing);
    });

    testWidgets('set aside by a new result: told once, above the card', (
      t,
    ) async {
      file(_earFile).writeAsStringSync('{ half');
      await seedWeak(t);
      expect(names(), hasLength(3)); // the list, the copy, the mark
      expect(names(), contains('device_only/damaged/local/$_earFile.untold'));
      expect(file(setAsideCopy()).readAsStringSync(), '{ half');
      await show(t, list());
      await seen(t, _earNotice, 'the notice');
      expect(find.text(_earDamaged), findsOneWidget);
      expect(names(), hasLength(2));
      expect(
        t.getBottomLeft(_earNotice).dy,
        lessThan(t.getTopLeft(_earCard).dy),
      );
      await t.pumpWidget(const SizedBox());
      await show(t, list());
      await seen(t, _earCard, 'the card again');
      expect(_earNotice, findsNothing);
    });

    testWidgets('set aside while the list is open: a reload keeps it', (
      t,
    ) async {
      final gate = Completer<double?>();
      final waits = _GatedScheduler(gate.future);
      file(_earFile).writeAsStringSync('{ half');
      await seedWeak(t);
      final user = signedIn(null);
      await show(t, list(scheduler: waits), user: user);
      await pumpUntilTrue(t, () => waits.asked > 0, 'the scheduler is asked');
      // Signed out before that read ends: it must not take the event.
      user.value = _u1;
      await t.pump();
      gate.complete(null);
      await grace(t);
      expect(_earNotice, findsNothing);
      user.value = null;
      await t.pump();
      await seen(t, _earNotice, 'the notice of the first account');
      // A lesson opened and left: the list reads again and still says it.
      final row = find.byKey(const Key('ear-weak-action-$_earLesson'));
      await t.ensureVisible(row);
      await t.tap(row);
      await seen(t, find.byType(V1LessonReaderScreen), 'the lesson');
      await t.pump(const Duration(seconds: 1));
      Navigator.of(t.element(find.byType(V1LessonReaderScreen))).pop();
      await grace(t);
      await t.pump(const Duration(seconds: 1));
      expect(find.byType(V1LessonReaderScreen), findsNothing);
      expect(_earNotice, findsOneWidget);
    });

    testWidgets('clock set back: a good file is not called damaged', (t) async {
      await t.runAsync(
        () => earStore().record(
          course: 'ear',
          lessonId: _earLesson,
          firstTries: 10,
          matched: 5,
          passed: false,
        ),
      );
      final behind = EarWeakPointsStore(
        directoryProvider: () async => dir,
        now: () => DateTime.now().subtract(const Duration(days: 1)),
      );
      final read = await t.runAsync(behind.load);
      expect(read!.keys, [_earLesson]);
      expect((behind.fileIsDamaged, behind.fileIsNewer), (false, false));
    });

    testWidgets('guitar list: never told', (t) async {
      file(_earFile).writeAsStringSync('{ half');
      await show(t, list(course: 'gtr'));
      await seen(t, find.byType(ListView), 'the course');
      await grace(t);
      expect(_earNotice, findsNothing);
    });

    testWidgets('two accounts: only its own, and it is not lost', (t) async {
      file(_earFile).writeAsStringSync('{ half');
      await seedWeak(t);
      await seedWeak(t, _u1);
      final user = signedIn(_u1);
      await show(t, list(), user: user);
      await seen(t, _earCard, 'the card of the second account');
      expect(_earNotice, findsNothing);
      user.value = null;
      await t.pump();
      await seen(t, _earNotice, 'the notice of the first account');
      user.value = _u1;
      await t.pump();
      expect(_earNotice, findsNothing, reason: 'gone in the same frame');
      await seen(t, _earCard, 'the card of the second account');
      expect(_earNotice, findsNothing);
    });
  });

  group('weekly goal', () {
    Widget card() =>
        const Scaffold(body: SingleChildScrollView(child: WeeklyGoalCard()));
    final shown = find.byKey(const Key('weekly-goal-card'));

    testWidgets('damaged: told once in the card, bytes kept', (t) async {
      final semantics = t.ensureSemantics();
      file(WeeklyGoalStore.fileName).writeAsStringSync('{ half');
      await show(t, card());
      await seen(t, shown, 'the card');
      expect(find.text(_weeklyDamaged), findsOneWidget);
      final node = t.getSemantics(_weeklyNotice);
      expect(node.flagsCollection.isLiveRegion, isTrue);
      expect(node.label, _weeklyDamaged);
      expect(file(setAsideCopy()).readAsStringSync(), '{ half');
      await t.pumpWidget(const SizedBox());
      await show(t, card());
      await seen(t, shown, 'the card again');
      expect(_weeklyNotice, findsNothing);
      semantics.dispose();
    });

    testWidgets('read under another screen: told when the card is seen', (
      t,
    ) async {
      file(WeeklyGoalStore.fileName).writeAsStringSync('{ half');
      await show(t, const Scaffold());
      final navigator = t.state<NavigatorState>(find.byType(Navigator).first);
      unawaited(
        navigator.push(MaterialPageRoute<void>(builder: (_) => card())),
      );
      unawaited(
        navigator.push(
          MaterialPageRoute<void>(builder: (_) => const Scaffold()),
        ),
      );
      await pumpUntilTrue(
        t,
        () => names().any((n) => n.contains('.corrupt-')),
        'the file is set aside',
      );
      await grace(t);
      expect(names().where((n) => n.endsWith('.untold')), hasLength(1));
      navigator.pop();
      await seen(t, _weeklyNotice, 'the notice');
      expect(names().where((n) => n.endsWith('.untold')), isEmpty);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('goes when the learner uses the card', (t) async {
      file(WeeklyGoalStore.fileName).writeAsStringSync('{');
      await show(t, card());
      await seen(t, _weeklyNotice, 'the notice');
      await t.tap(find.byKey(const Key('weekly-goal-off-app')));
      await t.pump();
      expect(_weeklyNotice, findsNothing);
      await grace(t);
      expect(_weeklyNotice, findsNothing);
      await t.pumpWidget(const SizedBox());
    });

    for (final (name, bytes) in [('missing', null), ('empty', '')]) {
      testWidgets('$name file: no notice', (t) async {
        if (bytes != null) {
          file(WeeklyGoalStore.fileName).writeAsStringSync(bytes);
        }
        await show(t, card());
        await seen(t, shown, 'the card');
        expect(_weeklyNotice, findsNothing);
      });
    }

    testWidgets('two accounts: only its own, and it is not lost', (t) async {
      file(WeeklyGoalStore.fileName).writeAsStringSync('{');
      // Read (and set aside) where no screen could tell it.
      await t.runAsync(
        () => WeeklyGoalStore(directoryProvider: () async => dir).load(),
      );
      final user = signedIn(_u1);
      await show(t, card(), user: user);
      await seen(t, shown, 'the card of the second account');
      expect(_weeklyNotice, findsNothing);
      user.value = null;
      await t.pump();
      await seen(t, _weeklyNotice, 'the notice of the first account');
      user.value = _u1;
      await t.pump();
      expect(_weeklyNotice, findsNothing);
      await seen(t, shown, 'the card of the second account');
      expect(_weeklyNotice, findsNothing);
    });
  });

  group('two accounts, damaged course file', () {
    final told = find.text(_courseDamaged);

    /// The first account's file is read where no screen tells it.
    Future<void> setAside(WidgetTester t) async {
      file(_progressFile).writeAsStringSync('{');
      await t.runAsync(
        () =>
            V1PracticeProgressStore(directoryProvider: () async => dir).load(),
      );
    }

    testWidgets('course list', (t) async {
      await setAside(t);
      final user = signedIn(_u1);
      await show(t, list(course: 'gtr'), user: user);
      await seen(t, find.byType(ListView), 'the course');
      await grace(t);
      expect(told, findsNothing);
      user.value = null;
      await t.pump();
      await seen(t, told, 'the notice of the first account');
    });

    testWidgets('course list: signed out while it loads', (t) async {
      file(_progressFile).writeAsStringSync('{');
      final gate = Completer<void>();
      final user = signedIn(null);
      await show(
        t,
        list(
          course: 'gtr',
          progress: (id) => id == null
              ? _SlowProgress(V1PracticeProgressStore(), gate.future)
              : V1PracticeProgressStore(accountUserId: id),
        ),
        user: user,
      );
      await pumpUntilTrue(t, () => !file(_progressFile).existsSync(), 'read');
      user.value = _u1;
      await t.pump();
      gate.complete();
      await grace(t);
      expect(told, findsNothing);
      user.value = null;
      await t.pump();
      await seen(t, told, 'the notice of the first account');
    });

    testWidgets('progress copy', (t) async {
      await setAside(t);
      final user = signedIn(_u1);
      await show(t, const Scaffold(body: ProgressExportCard()), user: user);
      final button = find.byKey(const Key('settings-progress-copy'));
      await t.tap(button);
      await seen(t, find.byType(SnackBar), 'the answer');
      expect(told, findsNothing);
      await t.pumpAndSettle();
      await t.pump(const Duration(seconds: 11));
      await t.pumpAndSettle();
      user.value = null;
      await t.pump();
      await t.tap(button);
      await seen(t, told, 'the notice of the first account');
    });

    testWidgets('progress copy: signed out while it reads', (t) async {
      file(_progressFile).writeAsStringSync('{');
      final stores = ProgressExportStores(null);
      final read = stores.read();
      await pumpUntilEvent(t, read, 'the damaged file is read');
      final answer = Completer<ProgressExport>();
      final user = signedIn(null);
      await show(
        t,
        Scaffold(
          body: ProgressExportCard(
            collect: (_) => answer.future,
            storesFor: (_) => stores,
          ),
        ),
        user: user,
      );
      await t.tap(find.byKey(const Key('settings-progress-copy')));
      user.value = _u1;
      await t.pump();
      answer.complete(read);
      await seen(t, find.byType(SnackBar), 'the answer');
      expect(told, findsNothing);
      expect(stores.practice.takeSetAside(), isTrue, reason: 'not lost');
    });

    testWidgets('test parts', (t) async {
      file(TestFlowStore.fileName).writeAsStringSync('{');
      await t.runAsync(
        () =>
            TestFlowStore(directoryProvider: () async => dir).load(_testLesson),
      );
      final lesson = V1Lesson.fromJson(
        jsonDecode(File('content/v1/ear/$_testLesson.json').readAsStringSync())
            as Map<String, dynamic>,
      );
      final open = find.byKey(const Key('test-flow-continue'));
      for (final id in [_u1, null]) {
        await t.pumpWidget(const SizedBox());
        await show(
          t,
          TestFlowScreen(
            lesson: lesson,
            store: TestFlowStore(accountUserId: id),
            checks: V1LessonCheckStore(accountUserId: id),
          ),
          user: signedIn(id),
        );
        await seen(t, open, 'the test of $id');
        await t.pump();
        expect(
          find.byType(SnackBar),
          id == null ? findsOneWidget : findsNothing,
        );
      }
    });
  });

  group('stage', () {
    late Rig05f rig;
    setUp(() => rig = Rig05f());

    Widget stage({
      V1LessonChecks? checks,
      Future<void> Function(BuildContext)? settings,
    }) => StageHomeScreen(
      catalog: guitar,
      checksFactory: checks == null ? null : (_) => checks,
      controllerFactory: rig.factory,
      seed: 1,
      paidFeaturesAvailable: false,
      setupStore: MemorySetupProfileStore(),
      listeningOffStore: MemoryListeningOffStore(),
      micStatus: () async => PermissionStatus.granted,
      settingsOpener: settings,
    );
    const phone = Size(390, 844);
    final path = find.byKey(const Key('stage-handle-path'));

    testWidgets('weekly file set aside after a run: told until the next run', (
      t,
    ) async {
      file(WeeklyGoalStore.fileName).writeAsStringSync('{ half');
      await show(t, stage(), size: phone);
      await seen(t, _play, 'the stage');
      expect(_stageNotice, findsNothing);
      t
          .widget<PracticeLoopScreen>(find.byType(PracticeLoopScreen))
          .onSessionFinished!(_finished());
      await seen(t, _stageNotice, 'the notice');
      expect(find.text(_weeklyDamaged), findsOneWidget);
      expect(file(setAsideCopy()).readAsStringSync(), '{ half');
      await play05f(t);
      expect(rig.controller!.running, isTrue);
      expect(_stageNotice, findsNothing);
      await t.binding.handlePopRoute();
      await t.pump();
      await t.pump();
      expect(_stageNotice, findsNothing);
      await dispose05f(t, rig);
    });

    testWidgets('weekly file set aside under another screen: told when the '
        'stage is seen again', (t) async {
      file(WeeklyGoalStore.fileName).writeAsStringSync('{ half');
      await show(t, stage(), size: phone);
      await seen(t, _play, 'the stage');
      final finished = t
          .widget<PracticeLoopScreen>(find.byType(PracticeLoopScreen))
          .onSessionFinished!;
      final navigator = t.state<NavigatorState>(find.byType(Navigator).first);
      unawaited(
        navigator.push(
          MaterialPageRoute<void>(builder: (_) => const Scaffold()),
        ),
      );
      await grace(t);
      finished(_finished());
      await pumpUntilTrue(
        t,
        () => names().any((n) => n.contains('.corrupt-')),
        'the file is set aside',
      );
      await grace(t);
      expect(names().where((n) => n.endsWith('.untold')), hasLength(1));
      navigator.pop();
      await seen(t, _stageNotice, 'the notice');
      expect(find.text(_weeklyDamaged), findsOneWidget);
      await dispose05f(t, rig);
    });

    testWidgets('weekly file, My path, two accounts', (t) async {
      file(WeeklyGoalStore.fileName).writeAsStringSync('{');
      await t.runAsync(
        () => WeeklyGoalStore(directoryProvider: () async => dir).load(),
      );
      final user = signedIn(_u1);
      await show(t, stage(), user: user, size: phone);
      await seen(t, _play, 'the stage of the second account');
      await t.tap(path);
      await grace(t);
      expect(_stageNotice, findsNothing);
      await t.binding.handlePopRoute();
      await t.pump(const Duration(seconds: 1));
      user.value = null;
      await t.pump();
      await seen(t, _play, 'the stage of the first account');
      await t.tap(path);
      await seen(t, _stageNotice, 'the notice of the first account');
      expect(find.text(_weeklyDamaged), findsOneWidget);
      user.value = _u1;
      await t.pump();
      expect(_stageNotice, findsNothing);
      await seen(t, _play, 'the stage of the second account');
      expect(_stageNotice, findsNothing);
      await dispose05f(t, rig);
    });

    testWidgets('a failed first load keeps the event', (t) async {
      file(_progressFile).writeAsStringSync('{');
      final checks = _FailingChecks();
      final user = signedIn(null);
      await show(
        t,
        stage(checks: checks),
        user: user,
        size: phone,
      );
      await pumpUntilTrue(t, () => !file(_progressFile).existsSync(), 'read');
      await grace(t);
      expect(_play, findsNothing);
      expect(_stageNotice, findsNothing);
      checks.ok = true;
      user.value = _u1;
      await t.pump();
      await seen(t, _play, 'the stage of the second account');
      expect(_stageNotice, findsNothing);
      user.value = null;
      await t.pump();
      await seen(t, _stageNotice, 'the notice of the first account');
      expect(find.text(_courseDamaged), findsOneWidget);
      await dispose05f(t, rig);
    });

    for (final weekly in [false, true]) {
      testWidgets('back from Settings: the told damage goes '
          '(${weekly ? 'weekly goal' : 'course'})', (t) async {
        final name = weekly ? WeeklyGoalStore.fileName : _progressFile;
        file(name).writeAsStringSync('{');
        await show(t, stage(settings: (_) async {}), size: phone);
        await seen(t, _play, 'the stage');
        if (weekly) {
          t
              .widget<PracticeLoopScreen>(find.byType(PracticeLoopScreen))
              .onSessionFinished!(_finished());
        }
        await seen(t, _stageNotice, 'the notice');
        await t.tap(find.byKey(const Key('stage-handle-setup')));
        await t.pump();
        t.widget<DeviceLayer>(find.byType(DeviceLayer)).openSettings();
        await pumpUntilTrue(
          t,
          () => _stageNotice.evaluate().isEmpty,
          'the notice goes',
        );
        await dispose05f(t, rig);
      });
    }
  });
}

PracticeSessionFinished _finished() => PracticeSessionFinished(
  lessonId: 'gtr-s1-m02-02',
  course: 'guitar',
  activeDuration: const Duration(seconds: 75),
  heardEvents: 8,
  summary: PracticeRunSummary.of(
    score: PracticeScore.parse('E2 F2 G2 F2 | E2 F2 G2 F2'),
    outcomes: const [],
    bpm: 60,
    openBpm: 50,
    targetBpm: 60,
    completed: true,
    loopUsed: false,
    waitUsed: false,
    criteria: const PassCriteria(minAccuracy: .8),
  ),
);
