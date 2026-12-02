// OST-072 (H-8 KABUL eki 2): a run that ends on the stage counts toward the
// weekly goal and the streak, exactly like the library path does
// (`guitar_practice_cards.dart` MeasuredPracticeCard). The stage shell hands the
// practice screen an `onSessionFinished`; the event is injected by calling
// that very callback (a real run is too heavy in the rig, same as the Ghost
// wiring test `ux_05g_ghost_run_test.dart`). The recorder is the injected seam
// `StageHomeScreen.weeklyGoalRecorder`.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/design/app_scope.dart' as scope;
import 'package:ostinato/app/practice/loop/practice_loop_screen.dart';
import 'package:ostinato/app/practice/loop/practice_marks.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_practice_list_screen.dart';
import 'package:ostinato/app/retention/weekly_goal.dart';
import 'package:ostinato/app/retention/weekly_goal_store.dart';
import 'package:ostinato/app/stage/ghost_store.dart';
import 'package:ostinato/app/stage/stage_home_screen.dart';

import 'support/localized_widget_ready.dart';
import 'support/practice_host.dart';
import 'support/slow_disk.dart';
import 'support/ux_05f_rig.dart';

final _score = PracticeScore.parse('E2 F2 G2 F2 | E2 F2 G2 F2');

PracticeRunSummary _summary() => PracticeRunSummary.of(
  score: _score,
  outcomes: [
    for (var i = 0; i < 8; i++)
      NoteOutcome(
        eventIndex: i,
        bar: _score.events[i].bar,
        pass: 0,
        mark: PracticeMark.correct,
        reason: null,
        expectedMidi: _score.events[i].midi,
      ),
  ],
  bpm: 60,
  openBpm: 50,
  targetBpm: 60,
  completed: true,
  loopUsed: false,
  waitUsed: false,
  criteria: const PassCriteria(minAccuracy: .8),
);

PracticeSessionFinished _event({
  String id = 'gtr-s1-m02-02',
  String course = 'guitar',
}) => PracticeSessionFinished(
  lessonId: id,
  course: course,
  activeDuration: const Duration(seconds: 75),
  heardEvents: 8,
  summary: _summary(),
);

/// One stored run: the path layer shows no weekly row without stored history
/// (`path_layer.dart` `_history`), and the injected event does not write
/// progress (the real practice screen does, through `onRunRecorded`).
final class _Seeded implements V1PracticeProgress {
  _Seeded(this.lessonId);
  final String lessonId;

  @override
  Future<V1PracticeRecord> recordRun(
    String id,
    PracticeRunSummary s, {
    DateTime? at,
  }) async =>
      V1PracticeRecord(lessonId: id).withRun(s, DateTime.utc(2026, 11, 1));

  @override
  Future<Map<String, V1PracticeRecord>> load() async {
    await slowDisk();
    return {
      lessonId: V1PracticeRecord(
        lessonId: lessonId,
        runs: 1,
        bestHeard: .9,
        bestAccuracy: .9,
        lastRunAt: DateTime.utc(2026, 11, 1),
      ),
    };
  }
}

/// Stands in for `WeeklyGoalStore`: keeps what it was handed and can fail.
final class _Recorder implements PracticeSessionRecorder {
  final List<MeasuredPracticeSession> calls = <MeasuredPracticeSession>[];
  final List<PracticeEntry> entries = <PracticeEntry>[];
  bool failSync = false;
  bool failAsync = false;
  String? lastAccount;

  static final LocalDay today = LocalDay(2026, 11, 11);

  WeeklyGoalStatus get status =>
      evaluateWeeklyGoal(entries: entries, today: today);

  @override
  Future<PracticeRecordResult> recordPracticeSession(
    MeasuredPracticeSession session,
  ) {
    calls.add(session);
    if (failSync) throw StateError('write failed (sync)');
    if (failAsync) return Future<PracticeRecordResult>.error(StateError('x'));
    final counted = practiceSessionQualifies(session);
    if (counted) {
      entries.add(
        PracticeEntry(
          day: today,
          kind: PracticeEntryKind.measuredSession,
          course: session.course,
        ),
      );
    }
    return Future<PracticeRecordResult>.value(
      PracticeRecordResult(counted: counted, status: status),
    );
  }
}

Widget _stage(
  Rig05f rig,
  V1CourseCatalog catalog,
  _Recorder recorder, {
  bool ghost = false,
  GhostStore? ghostStore,
  WidgetBuilder? earScreenBuilder,
}) => practiceHost(
  // The path layer reads copy through the content repository.
  scope.ContentRepositoryScope(
    repo: _repo,
    cueText: _cueText,
    child: StageHomeScreen(
      catalog: catalog,
      progressFactory: (_) => _Seeded(catalog.lessons.first.id),
      checksFactory: (_) => Checks05f(),
      controllerFactory: rig.factory,
      seed: 1,
      ghostOpen: ghost,
      ghostStore: ghostStore,
      tunerOpener: (_) async {},
      earScreenBuilder: earScreenBuilder,
      weeklyGoalRecorder: (account) {
        recorder.lastAccount = account;
        return recorder;
      },
      weeklyGoalLoader: () async => recorder.status,
    ),
  ),
);

late ContentRepository _repo;
late CueTextResolver _cueText;

Future<void> _pumpFew(WidgetTester t) async {
  for (var i = 0; i < 4; i++) {
    await t.pump();
  }
}

Future<void> _finishOnStage(WidgetTester t, PracticeSessionFinished e) async {
  final cb = t
      .widget<PracticeLoopScreen>(find.byType(PracticeLoopScreen))
      .onSessionFinished;
  expect(cb, isNotNull, reason: 'the stage must wire onSessionFinished');
  cb?.call(e);
  await _pumpFew(t);
}

Future<void> _settleReads(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.runAsync(() => Future<void>.delayed(Duration.zero));
    await t.pump(const Duration(milliseconds: 100));
  }
  await settleLayerLoads(t);
}

String _weeklyLine(WidgetTester t) =>
    t.widget<Text>(find.byKey(const Key('stage-history-weekly'))).data!;

void main() {
  late final catalog = catalog05f();
  setUp(resetAudioCaptureCoordinatorForTest);
  setUpAll(() async {
    await prepareRootTranslations();
    _repo = await ContentRepository.load();
    _cueText = await CueTextResolver.load();
  });

  testWidgets('H-8/2: a guitar run on the stage reaches the recorder once '
      '(Ghost off): course, lesson, time, heard', (t) async {
    final rig = Rig05f();
    final rec = _Recorder();
    await boot05f(t, _stage(rig, catalog, rec));
    await _finishOnStage(t, _event());
    expect(rec.calls, hasLength(1));
    final s = rec.calls.single;
    expect(s.course, PracticeCourse.guitar);
    expect(s.lessonId, 'gtr-s1-m02-02');
    expect(s.activeDuration, const Duration(seconds: 75));
    expect(s.heardEvents, 8);
    await dispose05f(t, rig);
  });

  testWidgets('H-8/2: Ghost on: the weekly goal AND the Ghost counter both '
      'move, each once per run', (t) async {
    final rig = Rig05f();
    final rec = _Recorder();
    final store = MemoryGhostStore();
    await boot05f(t, _stage(rig, catalog, rec, ghost: true, ghostStore: store));
    await _finishOnStage(t, _event());
    expect(rec.calls, hasLength(1));
    expect(store.state.validRuns, 1);
    await _finishOnStage(t, _event());
    expect(rec.calls, hasLength(2), reason: 'one call per run, no double');
    expect(store.state.validRuns, 2);
    await dispose05f(t, rig);
  });

  testWidgets('H-8/2: a recorder that fails (sync or async) never stops the '
      'stage or the Ghost', (t) async {
    final rig = Rig05f();
    final rec = _Recorder()..failSync = true;
    final store = MemoryGhostStore();
    await boot05f(t, _stage(rig, catalog, rec, ghost: true, ghostStore: store));
    await _finishOnStage(t, _event());
    expect(t.takeException(), isNull);
    expect(store.state.validRuns, 1, reason: 'Ghost runs after a sync failure');
    rec
      ..failSync = false
      ..failAsync = true;
    await _finishOnStage(t, _event());
    expect(t.takeException(), isNull);
    expect(store.state.validRuns, 2, reason: 'Ghost runs after async failure');
    expect(rec.calls, hasLength(2));
    expect(find.byKey(const Key('stage-home')), findsOneWidget);
    await dispose05f(t, rig);
  });

  testWidgets('H-8/2: the recorder is built for the signed-in account '
      '(none here)', (t) async {
    final rig = Rig05f();
    final rec = _Recorder();
    await boot05f(t, _stage(rig, catalog, rec));
    await _finishOnStage(t, _event());
    expect(rec.calls, hasLength(1));
    expect(rec.lastAccount, isNull);
    await dispose05f(t, rig);
  });

  testWidgets('H-8/2: after the run the path layer shows the new weekly '
      'line (the layer reads on every open)', (t) async {
    final rig = Rig05f();
    final rec = _Recorder();
    await boot05f(t, _stage(rig, catalog, rec));
    await t.tap(find.byKey(const Key('stage-handle-path')));
    await _settleReads(t);
    final before = _weeklyLine(t);
    await t.binding.handlePopRoute();
    await _settleReads(t);
    await _finishOnStage(t, _event());
    await t.tap(find.byKey(const Key('stage-handle-path')));
    await _settleReads(t);
    expect(_weeklyLine(t), isNot(before));
    expect(rec.status.practiceDays, 1);
    await dispose05f(t, rig);
  });

  testWidgets('H-8/2: the ear course screen keeps counting as '
      'PracticeCourse.ear through the same recorder', (t) async {
    final rig = Rig05f();
    final rec = _Recorder();
    await boot05f(t, _stage(rig, catalog, rec));
    await t.tap(find.byKey(const Key('stage-handle-other')));
    await _settleReads(t);
    await t.tap(find.byKey(const Key('stage-instr-ear')));
    await _settleReads(t);
    final cb = t
        .widget<V1PracticeListScreen>(find.byType(V1PracticeListScreen))
        .onSessionFinished;
    expect(cb, isNotNull);
    cb?.call(_event(id: 'ear-s1-m01-01', course: 'ear'));
    await _pumpFew(t);
    expect(rec.calls, hasLength(1));
    expect(rec.calls.single.course, PracticeCourse.ear);
    expect(rec.calls.single.lessonId, 'ear-s1-m01-01');
    await t.pumpWidget(const SizedBox());
    await t.runAsync(rig.audio.dispose);
  });

  testWidgets('OST-168: a run finished in the lesson list opened from "My '
      'path" counts through the same recorder (guitar)', (t) async {
    final rig = Rig05f();
    final rec = _Recorder();
    await boot05f(t, _stage(rig, catalog, rec));
    await t.tap(find.byKey(const Key('stage-handle-path')));
    await _settleReads(t);
    final row = find.byKey(
      Key('stage-path-lesson-${catalog.units.first.lessons.first.id}'),
      skipOffstage: false,
    );
    await t.ensureVisible(row);
    await t.pump();
    await t.tap(row);
    await _settleReads(t);
    final cb = t
        .widget<V1PracticeListScreen>(find.byType(V1PracticeListScreen))
        .onSessionFinished;
    expect(cb, isNotNull);
    cb?.call(_event());
    await _pumpFew(t);
    expect(rec.calls, hasLength(1));
    expect(rec.calls.single.course, PracticeCourse.guitar);
    expect(rec.calls.single.lessonId, 'gtr-s1-m02-02');
    await t.pumpWidget(const SizedBox());
    await t.runAsync(rig.audio.dispose);
  });
}
