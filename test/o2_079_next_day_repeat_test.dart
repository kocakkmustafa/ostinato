// O2-079: one bar comes back on a later day. The rule, the storage, the stage
// and the page: with help, without help and not measured stay apart, and
// nothing counts against the player.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_message_ids.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/practice/loop/practice_loop_screen.dart';
import 'package:ostinato/app/practice/loop/practice_loop_settings_panel.dart';
import 'package:ostinato/app/practice/loop/practice_marks.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_result_screen.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';
import 'package:ostinato/app/practice/loop/practice_session_controller.dart';
import 'package:ostinato/app/practice/loop/v1_practice_catalog.dart';
import 'package:ostinato/app/screens/settings_screen.dart';
import 'package:ostinato/app/stage/ghost_policy.dart';
import 'package:ostinato/app/stage/ghost_store.dart';
import 'package:ostinato/app/stage/next_day_repeat.dart';
import 'package:ostinato/app/stage/next_day_repeat_screen.dart';
import 'package:ostinato/app/stage/stage_copy.dart';
import 'package:ostinato/app/stage/stage_home_screen.dart';
import 'package:permission_handler/permission_handler.dart';

import 'support/localized_widget_ready.dart';
import 'support/practice_host.dart';
import 'support/ux_05f_rig.dart';

const _id = 'gtr-s1-m02-02';
const _c = PracticeMark.correct, _d = PracticeMark.differentNote;
const _u = PracticeMark.couldNotHear;
const _day1 = '2026-12-22', _day2 = '2026-12-23', _day3 = '2026-12-24';
final _score = PracticeScore.parse('E2 F2 G2 F2 | E2 F2 G2 F2');

PracticeRunSummary _run(
  List<PracticeMark> marks, {
  PracticeScore? score,
  int from = 0,
  bool wait = false,
  bool loop = false,
}) {
  final line = score ?? _score;
  return PracticeRunSummary.of(
    score: line,
    outcomes: [
      for (var i = 0; i < marks.length; i++)
        NoteOutcome(
          eventIndex: from + i,
          bar: line.events[from + i].bar,
          pass: 0,
          mark: marks[i],
        ),
    ],
    bpm: 50,
    openBpm: 50,
    targetBpm: 60,
    completed: !loop,
    loopUsed: loop,
    waitUsed: wait,
  );
}

RepeatState _after(
  RepeatState s,
  PracticeRunSummary run, {
  String day = _day1,
  String id = _id,
}) => NextDayRepeatPolicy.afterRun(
  s,
  run,
  lessonId: id,
  score: _score,
  today: day,
);

RepeatState _waiting({
  String day = _day1,
  List<RepeatResult> tries = const [RepeatResult.notYet],
  RepeatResult? answer,
  String id = _id,
  int bar = 1,
}) => RepeatState(
  item: NextDayRepeat(
    lessonId: id,
    bar: bar,
    bpm: 50,
    day: day,
    tries: tries,
    answer: answer,
  ),
);

RepeatState _answer(RepeatState s, RepeatResult r, [String day = _day2]) =>
    NextDayRepeatPolicy.answered(s, r, day);

void main() {
  group('the result of one bar', () {
    RepeatResult? of(List<PracticeMark> marks, {int from = 0, int bar = 0}) =>
        NextDayRepeatPolicy.resultOf(_run(marks, from: from), _score, bar);

    test('matched, not yet, unclear, not reached', () {
      expect(of([_c, _c, _c, _c]), RepeatResult.matched);
      expect(of([_c, _d, _c, _c]), RepeatResult.notYet);
      expect(of([_c, _u, _c, _c]), RepeatResult.unclear, reason: '75 % heard');
      expect(of([_c, _c, _c]), RepeatResult.unclear, reason: 'not to its end');
      expect(of([_c, _c, _c, _c], bar: 1), isNull);
    });

    test('"Wait for me" gives no result', () {
      final run = _run([_c, _c, _c, _c], wait: true);
      expect(
        NextDayRepeatPolicy.resultOf(run, _score, 0),
        RepeatResult.unclear,
      );
    });

    test('a loop: only the first pass is the try', () {
      NoteOutcome note(int i, int pass, PracticeMark m) =>
          NoteOutcome(eventIndex: i, bar: 0, pass: pass, mark: m);
      final run = PracticeRunSummary.of(
        score: _score,
        outcomes: [
          for (var i = 0; i < 4; i++) note(i, 0, _d),
          for (var i = 0; i < 4; i++) note(i, 1, _c),
        ],
        bpm: 50,
        openBpm: 50,
        targetBpm: 60,
        completed: false,
        loopUsed: true,
        waitUsed: false,
      );
      expect(NextDayRepeatPolicy.resultOf(run, _score, 0), RepeatResult.notYet);
    });

    test('notes not judged (O2-065) are unclear, never right or wrong', () {
      RepeatResult? of(List<int> notJudged, Map<int, int> passOf) {
        final run = PracticeRunSummary.of(
          score: _score,
          outcomes: [
            for (final MapEntry(key: i, value: pass) in passOf.entries)
              NoteOutcome(eventIndex: i, bar: 0, pass: pass, mark: _c),
          ],
          notJudged: notJudged,
          bpm: 50,
          openBpm: 50,
          targetBpm: 60,
          completed: false,
          loopUsed: true,
          waitUsed: false,
        );
        return NextDayRepeatPolicy.resultOf(run, _score, 0);
      }

      expect(of([3], {0: 0, 1: 0, 2: 0}), RepeatResult.unclear);
      expect(of([0, 1, 2, 3], {}), RepeatResult.unclear);
      // The first pass was not judged at all: the second is not the try.
      expect(of([0], {for (var i = 0; i < 4; i++) i: 1}), RepeatResult.unclear);
      expect(of([4], {}), isNull, reason: 'another bar');
    });
  });

  group('the bar that waits', () {
    test('the bar with the most differing notes; else the first played', () {
      final s = _after(
        const RepeatState(),
        _run([_d, _c, _c, _c, _d, _d, _c, _c]),
      );
      expect((s.item!.bar, s.item!.bpm, s.item!.day), (1, 50, _day1));
      expect(s.item!.tries, [RepeatResult.notYet]);
      expect(
        _after(const RepeatState(), _run(List.filled(8, _c))).item!.bar,
        0,
      );
      expect(_after(const RepeatState(), _run(const [])).item, isNull);
    });

    test('two tries with help on the day, not a third', () {
      var s = _waiting();
      s = _after(s, _run(List.filled(8, _c)));
      s = _after(s, _run(List.filled(8, _u)));
      expect(s.item!.tries, [RepeatResult.notYet, RepeatResult.matched]);
      expect(s.item!.bar, 1);
    });

    test('another lesson the same day takes over; a due bar stays', () {
      final run = _run(List.filled(8, _c));
      expect(_after(_waiting(), run, id: 'x').item!.lessonId, 'x');
      final due = _waiting();
      expect(identical(_after(due, run, id: 'x', day: _day2), due), isTrue);
      expect(
        _after(due, run, id: 'x', day: '2026-12-30').item!.lessonId,
        'x',
        reason: 'nobody came back for 8 days',
      );
      expect(
        _after(_waiting(day: '2027-01-05'), run, id: 'x').item!.lessonId,
        'x',
        reason: 'the clock was ahead',
      );
    });

    test('played with help on the later day: it waits another night', () {
      final s = _after(_waiting(), _run(List.filled(8, _c)), day: _day2);
      expect((s.item!.day, s.item!.bar), (_day2, 1));
      expect(s.item!.tries, [RepeatResult.matched]);
      expect(NextDayRepeatPolicy.due(s.item, _day2), isFalse);
      expect(NextDayRepeatPolicy.due(s.item, _day3), isTrue);
      expect(s.log, isEmpty);
    });

    test('due on a later day only', () {
      final item = _waiting().item;
      expect(NextDayRepeatPolicy.due(item, _day1), isFalse);
      expect(NextDayRepeatPolicy.due(item, _day2), isTrue);
      expect(NextDayRepeatPolicy.due(null, _day2), isFalse);
      final today = _waiting();
      expect(_answer(today, RepeatResult.matched, _day1), same(today));
    });
  });

  group('the result without help', () {
    test('matched and "on my own" close it, each under its own name', () {
      for (final r in [RepeatResult.matched, RepeatResult.onMyOwn]) {
        final s = _answer(_waiting(), r);
        expect(s.item!.closed, isTrue);
        expect(NextDayRepeatPolicy.due(s.item, _day3), isFalse);
        expect(s.log.single.result, r);
        expect(
          _after(s, _run(List.filled(8, _c)), id: 'x', day: _day2).log,
          s.log,
          reason: 'the history stays when the next bar begins',
        );
      }
    });

    test('not yet: comes back the next day', () {
      final s = _answer(_waiting(), RepeatResult.notYet);
      expect(NextDayRepeatPolicy.due(s.item, _day2), isFalse);
      expect(NextDayRepeatPolicy.due(s.item, _day3), isTrue);
    });

    test('unclear is no "not yet": it can be tried again at once', () {
      var s = _answer(_waiting(), RepeatResult.unclear);
      expect(NextDayRepeatPolicy.due(s.item, _day2), isTrue);
      expect(s.log.single.result, RepeatResult.unclear);
      s = _answer(s, RepeatResult.matched);
      expect(s.log.single.result, RepeatResult.matched, reason: 'one a day');
    });

    test('"on my own" on the practice day is a try, not a result', () {
      final s = NextDayRepeatPolicy.practisedAlone(_waiting(), _day1);
      expect(s.item!.tries, [RepeatResult.notYet, RepeatResult.onMyOwn]);
      expect(s.item!.answer, isNull);
      expect(s.log, isEmpty);
      expect(
        NextDayRepeatPolicy.practisedAlone(s, _day1),
        same(s),
        reason: 'two tries',
      );
      expect(
        NextDayRepeatPolicy.practisedAlone(s, _day2).item!.answer,
        RepeatResult.onMyOwn,
      );
    });

    test('the history keeps the newest 20', () {
      var s = const RepeatState();
      for (var i = 0; i < 25; i++) {
        s = _answer(
          RepeatState(
            item: _waiting(bar: i).item,
            log: s.log,
          ),
          RepeatResult.matched,
        );
      }
      expect(s.log, hasLength(20));
      expect((s.log.first.bar, s.log.last.bar), (5, 24));
    });

    test('nothing measured: the next bar of the lesson on the stage', () {
      RepeatState start(RepeatState s, [String id = _id]) =>
          NextDayRepeatPolicy.startWithoutMeasure(
            s,
            lessonId: id,
            score: _score,
            bpm: 50,
            today: _day2,
          );
      final closed = _waiting(bar: 0, answer: RepeatResult.onMyOwn);
      expect(start(const RepeatState()).item!.bar, 0);
      expect(start(closed).item!.bar, 1);
      expect(
        start(_waiting(answer: RepeatResult.onMyOwn)).item!.bar,
        0,
        reason: 'after the last bar the first',
      );
      expect(start(closed, 'x').item!.bar, 0);
      final open = _waiting();
      expect(start(open), same(open));
    });
  });

  group('storage', () {
    late Directory dir;
    late FileGhostStore store;
    setUp(() {
      dir = Directory.systemTemp.createTempSync('o2079');
      store = FileGhostStore(directoryProvider: () async => dir);
    });
    tearDown(() => dir.deleteSync(recursive: true));
    File file() => File('${dir.path}/${FileGhostStore.fileName}');

    test(
      'it comes back whole, in the file the help level already has',
      () async {
        final repeats = _answer(_waiting(), RepeatResult.notYet);
        await store.save(
          GhostState(level: GhostLevel.recall, validRuns: 2, repeats: repeats),
        );
        final back = await store.load();
        expect((back.level, back.validRuns), (GhostLevel.recall, 2));
        expect(jsonEncode(back.repeats.toJson()), jsonEncode(repeats.toJson()));
        expect(dir.listSync(), hasLength(1));
      },
    );

    test('an unreadable row costs neither the bar nor the other rows', () {
      final good = _answer(_waiting(), RepeatResult.notYet).toJson();
      final log = good['log']! as List;
      final back = RepeatState.fromJson(
        jsonDecode(
          jsonEncode({
            ...good,
            'log': [
              ...log,
              {...log.first as Map, 'result': 'fromANewerApp'},
              7,
            ],
          }),
        ),
      );
      expect(back.item!.bar, 1);
      expect(back.log.single.result, RepeatResult.notYet);
    });

    test('"Reset lesson progress" removes it; the help level stays', () async {
      await store.save(
        GhostState(
          level: GhostLevel.recall,
          repeats: _answer(_waiting(), RepeatResult.matched),
        ),
      );
      await ProgressResetSettingCard.resetDevice(
        null,
        directoryProvider: () async => dir,
      );
      final back = await store.load();
      expect(back.level, GhostLevel.recall);
      expect(back.repeats.isEmpty, isTrue);
      expect(file().readAsStringSync(), isNot(contains(_id)));
    });

    test('a damaged bar costs only the bar', () async {
      for (final bad in [
        1,
        {'log': 1},
        {
          'item': {'lessonId': _id, 'bar': -1},
          'log': <Object>[],
        },
        {
          'item': {
            'lessonId': _id,
            'bar': 0,
            'bpm': 50,
            'day': 'yesterday',
            'tries': <Object>[],
          },
          'log': <Object>[],
        },
      ]) {
        file().writeAsStringSync(
          jsonEncode({
            'schemaVersion': 1,
            'level': 'recall',
            'validRuns': 2,
            'lastRun': 'none',
            'repeats': bad,
          }),
        );
        final back = await store.load();
        expect(back.level, GhostLevel.recall, reason: '$bad');
        expect(back.repeats.isEmpty, isTrue, reason: '$bad');
      }
    });

    test('a new help level keeps the bar', () {
      final s = GhostState(validRuns: 3, repeats: _waiting());
      final next = GhostPolicy.select(s, GhostLevel.recall);
      expect((next.level, next.validRuns), (GhostLevel.recall, 0));
      expect(next.repeats, same(s.repeats));
    });
  });

  test('the example is the bar alone', () {
    final bar = _score.onlyBar(1);
    expect(bar.barCount, 1);
    expect(bar.meter, _score.meter);
    expect(bar.events.map((e) => (e.index, e.startBeat, e.pitchName)), [
      (0, 0.0, 'E2'),
      (1, 1.0, 'F2'),
      (2, 2.0, 'G2'),
      (3, 3.0, 'F2'),
    ]);
  });

  test('no word of blame in English, Turkish or German', () {
    final german = File('assets/l10n/de.json').readAsStringSync();
    final all = (jsonDecode(german) as Map).values
        .whereType<Map<String, dynamic>>()
        .fold(<String, dynamic>{}, (a, m) => a..addAll(m));
    for (final copy in NextDayRepeatCopy.all) {
      final de = all[appMessageIds[copy]];
      expect(de, isA<String>(), reason: copy.$1);
      for (final word in [
        'wrong',
        'fail',
        'streak',
        'lost',
        'yanlış',
        'seri',
        'falsch',
        'fehler',
        'verloren',
      ]) {
        expect(
          '${copy.$1} ${copy.$2} $de'.toLowerCase(),
          isNot(contains(word)),
          reason: copy.$1,
        );
      }
    }
  });

  group('on the stage', () {
    late final catalog = catalog05f();
    late final lesson = catalog.lesson(_id)!.lesson;
    late final line = V1PracticeCatalog.scoreOf(lesson)!;
    late MemoryGhostStore store;
    late Rig05f rig;
    setUpAll(prepareRootTranslations);
    setUp(() {
      resetAudioCaptureCoordinatorForTest();
      rig = Rig05f();
      store = MemoryGhostStore();
    });

    Future<void> open(WidgetTester t, {PermissionStatus? mic}) => boot05f(
      t,
      practiceHost(
        locale: 'en',
        StageHomeScreen(
          catalog: catalog,
          progressFactory: (_) => Mem05f(),
          checksFactory: (_) => Checks05f(),
          controllerFactory: rig.factory,
          ghostStore: store,
          micStatus: mic == null ? null : () async => mic,
          // The store of the weekly goal reads a real file.
          weeklyGoalLoader: () async => null,
          now: () => DateTime(2026, 12, 23, 9),
        ),
      ),
    );

    Future<void> settle(WidgetTester t) async {
      for (var i = 0; i < 8; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> tap(WidgetTester t, String key) async {
      await t.ensureVisible(find.byKey(Key(key)));
      await t.pump();
      await t.tap(find.byKey(Key(key)));
      await settle(t);
    }

    String text(WidgetTester t, String key) =>
        t.widget<Text>(find.byKey(Key(key))).data!;

    /// Bar 0 played with [marks]; a real run needs the audio of a guitar.
    PracticeRunSummary played(List<PracticeMark> marks) => _run(
      [
        for (var i = 0; i < line.events.where((e) => e.bar == 0).length; i++)
          marks[i % marks.length],
      ],
      score: line,
      from: line.events.indexWhere((e) => e.bar == 0),
      loop: true,
    );

    /// What the stage is told after a run.
    Future<void> stageRun(WidgetTester t, List<PracticeMark> marks) async {
      t
          .widget<PracticeLoopScreen>(find.byType(PracticeLoopScreen))
          .onSessionFinished!(
        PracticeSessionFinished(
          lessonId: _id,
          course: 'guitar',
          activeDuration: const Duration(seconds: 8),
          heardEvents: 4,
          summary: played(marks),
        ),
      );
      await settle(t);
    }

    /// The run on the page is over: the practice screen goes its whole way
    /// from here (store, result page or none, closing).
    Future<void> finish(WidgetTester t, List<PracticeMark> marks) async {
      final c = rig.controller!
        ..summary = played(marks)
        ..phase = PracticePhase.finished;
      c.metronomeSound = c.metronomeSound; // tells the screen
      await settle(t);
    }

    testWidgets('a finished run leaves one bar; it is not asked for today', (
      t,
    ) async {
      await open(t);
      expect(find.byKey(const Key('stage-repeat-due')), findsNothing);
      await stageRun(t, [_d]);
      expect(store.state.repeats.item!.lessonId, _id);
      expect(store.state.repeats.item!.day, _day2);
      expect(find.byKey(const Key('stage-repeat-due')), findsNothing);
      await dispose05f(t, rig);
    });

    testWidgets('the next day: from memory, without line, beat or example', (
      t,
    ) async {
      store.state = GhostState(repeats: _waiting(bar: 0));
      await open(t);
      await tap(t, 'stage-repeat-due');
      expect(find.byKey(const Key('repeat-due')), findsOneWidget);
      expect(find.byKey(const Key('reference-status')), findsNothing);
      expect(text(t, 'repeat-answer'), 'Not played yet');
      await tap(t, 'repeat-play-memory');
      final run = t.widget<PracticeLoopScreen>(find.byType(PracticeLoopScreen));
      expect(run.ghostLevel, GhostLevel.independent);
      expect(rig.controller!.loopBars, (first: 0, last: 0));
      expect(rig.controller!.tempo.bpm, 50);
      // Nothing on the page names the notes or changes the task.
      expect(find.byKey(const Key('practice-task')), findsNothing);
      expect(find.byType(PracticeSettingsPanel), findsNothing);
      await finish(t, [_c]);
      // No result page: straight back, with the answer.
      expect(find.byType(PracticeResultScreen), findsNothing);
      expect(store.state.repeats.log.single.result, RepeatResult.matched);
      expect(text(t, 'repeat-answer'), 'Matched the line, without help');
      expect(find.byKey(const Key('repeat-alone')), findsNothing);
      expect(
        find.byKey(const Key('repeat-practise')),
        findsNothing,
        reason: 'the bar is finished; the result stays',
      );
      expect(
        find.byKey(const Key('reference-status')),
        findsOneWidget,
        reason: 'the example opens after the try',
      );
      await tap(t, 'repeat-back');
      expect(find.byKey(const Key('stage-repeat-due')), findsNothing);
      await dispose05f(t, rig);
    });

    testWidgets('a start of the stage still waits: the bar does not open', (
      t,
    ) async {
      store.state = GhostState(repeats: _waiting(bar: 0));
      await open(t);
      final stage = t.widget<PracticeLoopScreen>(
        find.byType(PracticeLoopScreen),
      );
      stage.onStarted!();
      // The microphone question is open now; no frame was drawn since.
      await tap(t, 'stage-repeat-due');
      expect(find.byType(NextDayRepeatScreen), findsNothing);
      // The start never came: the bar is offered again, without another tap.
      stage.startHost!.dropped();
      await t.pump();
      expect(find.byKey(const Key('stage-repeat-due')), findsOneWidget);
      await dispose05f(t, rig);
    });

    testWidgets('a note that could not be judged does not keep the bar going', (
      t,
    ) async {
      store.state = GhostState(repeats: _waiting(bar: 0));
      await open(t);
      await tap(t, 'stage-repeat-due');
      await tap(t, 'repeat-play-memory');
      final c = rig.controller!;
      final notes = played([_c]).outcomes;
      final last = notes.last;
      c
        ..phase = PracticePhase.running
        ..outcomes.clear()
        ..outcomes.addAll(notes.take(notes.length - 1))
        ..notJudged.add((eventIndex: last.eventIndex, bar: 0, pass: 0));
      // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
      c.notifyListeners();
      await settle(t);
      expect(c.phase, PracticePhase.finished);
      await dispose05f(t, rig);
    });

    testWidgets('unclear: no result, the setup and "on my own" are offered', (
      t,
    ) async {
      store.state = GhostState(repeats: _waiting(bar: 0));
      await open(t);
      await tap(t, 'stage-repeat-due');
      await tap(t, 'repeat-play-memory');
      await finish(t, [_u]);
      expect(text(t, 'repeat-answer'), 'Unclear: no result');
      expect(find.byKey(const Key('repeat-unclear')), findsOneWidget);
      expect(find.byKey(const Key('repeat-setup')), findsOneWidget);
      expect(find.byKey(const Key('repeat-play-memory')), findsOneWidget);
      await tap(t, 'repeat-alone');
      expect(text(t, 'repeat-answer'), 'On your own: not measured');
      expect(store.state.repeats.log.single.result, RepeatResult.onMyOwn);
      await tap(t, 'repeat-back');
      await tap(t, 'stage-handle-path');
      await t.ensureVisible(find.byKey(const Key('stage-history-repeat-0')));
      expect(text(t, 'stage-history-repeat-0'), 'On your own: not measured');
      await dispose05f(t, rig);
    });

    testWidgets('unclear, then heard: the second try is the answer', (t) async {
      store.state = GhostState(repeats: _waiting(bar: 0));
      await open(t);
      await tap(t, 'stage-repeat-due');
      await tap(t, 'repeat-play-memory');
      await finish(t, [_u]);
      await tap(t, 'repeat-play-memory');
      await finish(t, [_d]);
      expect(text(t, 'repeat-answer'), 'Still practising');
      expect(find.byKey(const Key('repeat-comes-back')), findsOneWidget);
      expect(find.byKey(const Key('repeat-play-memory')), findsNothing);
      expect(store.state.repeats.log.single.result, RepeatResult.notYet);
      await dispose05f(t, rig);
    });

    testWidgets('with help: each try stops after the bar, also after "Try '
        'again"', (t) async {
      store.state = GhostState(
        repeats: _waiting(bar: 0, day: _day2, tries: []),
      );
      await open(t);
      await tap(t, 'stage-handle-other');
      await tap(t, 'stage-repeat-entry');
      await tap(t, 'repeat-practise');
      expect(find.byKey(const Key('practice-task')), findsOneWidget);
      for (var i = 1; i <= 2; i++) {
        final c = rig.controller!;
        if (i == 2) {
          // After a pause a new run says "starting" while the notes of the
          // last one are still there: that is no second try.
          expect(c.outcomes, isNotEmpty);
          c.phase = PracticePhase.starting;
          // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
          c.notifyListeners();
          await settle(t);
          expect(c.phase, PracticePhase.starting);
          expect(store.state.repeats.item!.tries, hasLength(1));
        }
        c
          ..phase = PracticePhase.running
          ..outcomes.clear()
          ..outcomes.addAll(played([_c]).outcomes);
        // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
        c.notifyListeners();
        await settle(t);
        expect(c.phase, PracticePhase.finished, reason: 'try $i');
        expect(find.byType(PracticeResultScreen), findsOneWidget);
        expect(store.state.repeats.item!.tries, hasLength(i));
        // A looped bar: "Try again" is the next step itself.
        await tap(t, 'result-next-step');
        expect(find.byType(PracticeResultScreen), findsNothing);
      }
      await dispose05f(t, rig);
    });

    testWidgets('microphone off: a bar of one\'s own, nothing measured', (
      t,
    ) async {
      rig = Rig05f(permission: PermissionStatus.denied);
      await open(t, mic: PermissionStatus.denied);
      await play05f(t);
      await settle(t);
      await tap(t, 'stage-handle-other');
      await tap(t, 'stage-repeat-entry');
      await tap(t, 'repeat-alone');
      expect(store.state.repeats.item!.tries, [RepeatResult.onMyOwn]);
      expect(store.state.repeats.log, isEmpty);
      await dispose05f(t, rig);
    });

    testWidgets('a lesson this build no longer has: no line, no row', (
      t,
    ) async {
      store.state = GhostState(repeats: _waiting(id: 'gtr-s9-m99-01'));
      await open(t);
      expect(find.byKey(const Key('stage-repeat-due')), findsNothing);
      await tap(t, 'stage-handle-other');
      expect(find.byKey(const Key('stage-repeat-entry')), findsNothing);
      await dispose05f(t, rig);
    });
  });
}
