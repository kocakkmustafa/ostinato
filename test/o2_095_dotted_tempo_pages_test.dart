// O2-095: every page prints the note the lesson's tempo counts. The lesson
// page said `♩.=50`, the practice page, the result, the list and the path of
// the same lesson would say `♩=50`. The numbers stay as they are.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/practice/loop/listen_try_fix.dart';
import 'package:ostinato/app/practice/loop/practice_marks.dart';
import 'package:ostinato/app/practice/loop/practice_loop_screen.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/practice_result_screen.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';
import 'package:ostinato/app/practice/loop/practice_tempo_ladder.dart';
import 'package:ostinato/app/practice/loop/practice_transport.dart';
import 'package:ostinato/app/practice/loop/reference_listen.dart';
import 'package:ostinato/app/practice/loop/reference_listen_bar.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_lesson_reader_screen.dart';
import 'package:ostinato/app/practice/loop/v1_practice_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_practice_list_screen.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';
import 'package:ostinato/app/stage/next_day_repeat.dart';
import 'package:ostinato/app/stage/next_day_repeat_screen.dart';
import 'package:ostinato/app/stage/path_layer.dart';
import 'package:ostinato/app/stage/path_summary.dart';
import 'package:ostinato/app/stage/stage_metronome.dart';
import 'package:ostinato/app/stage/tool_shelf.dart';

import 'support/practice_host.dart';
import 'support/ux_05f_rig.dart';
import 'support/voice_screen_rig.dart';

/// The tempo of the first counts dotted quarters, of the second plain ones.
const _dotted = 'gtr-s2-m06-12', _plain = 'gtr-s1-m02-02';
final _day = DateTime.utc(2026, 12, 20, 9);

V1Lesson _lesson(String id) =>
    V1Lesson.decode(File('content/v1/gtr/$id.json').readAsBytesSync());

final class _Progress extends Mem05f {
  _Progress(this.record);
  final V1PracticeRecord record;
  @override
  Future<Map<String, V1PracticeRecord>> load() async => {
    record.lessonId: record,
  };
}

final class _Checks implements V1LessonChecks {
  @override
  Future<Map<String, V1LessonCheck>> load() async => {};
  @override
  Future<V1LessonCheck> record(
    String lessonId,
    V1CheckEvidence evidence, {
    DateTime? at,
  }) => throw UnimplementedError();
}

PracticeRunSummary _run(PracticeScore score, V1Lesson lesson) {
  final tempo = lesson.practice.tempo!;
  return PracticeRunSummary.of(
    score: score,
    outcomes: [
      for (final e in score.events)
        NoteOutcome(
          eventIndex: e.index,
          bar: e.bar,
          pass: 0,
          mark: PracticeMark.correct,
          expectedMidi: e.midi,
        ),
    ],
    bpm: tempo.open,
    openBpm: tempo.open,
    targetBpm: tempo.target,
    completed: true,
    loopUsed: false,
    waitUsed: false,
    criteria: const PassCriteria(minAccuracy: .8),
  );
}

/// What stands on the page; a screen reader must say the same.
Set<String> _signs(WidgetTester t) {
  final said = <String>[];
  void walk(SemanticsNode n) {
    said.addAll([n.label, n.value]);
    n.visitChildren((c) {
      walk(c);
      return true;
    });
  }

  walk(t.binding.renderViews.single.owner!.semanticsOwner!.rootSemanticsNode!);
  final seen = [
    for (final text in t.widgetList<Text>(find.byType(Text)))
      text.data ?? text.textSpan!.toPlainText(),
  ];
  Set<String> of(List<String> all) => {
    for (final text in all)
      for (final m in RegExp('♩.?=').allMatches(text)) m[0]!,
  };
  expect(of(said), of(seen), reason: 'heard as shown');
  return of(seen);
}

void main() {
  for (final (id, sign) in [(_dotted, '♩.='), (_plain, '♩=')]) {
    group('$id prints $sign', () {
      final lesson = _lesson(id);
      final score = V1PracticeCatalog.scoreOf(lesson)!;
      final open = lesson.practice.tempo!.open;
      final target = lesson.practice.tempo!.target;

      Future<void> show(WidgetTester t, Widget page) async {
        t.view.physicalSize = const Size(500, 4000);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        await t.pumpWidget(practiceHost(page));
        await t.pumpAndSettle();
      }

      testWidgets('the lesson page', (t) async {
        await show(
          t,
          V1LessonReaderScreen(
            lesson: V1CourseCatalog([lesson]).lesson(id)!,
            checks: _Checks(),
          ),
        );
        expect(find.text('Tempo $sign$open → $sign$target'), findsOneWidget);
      });

      testWidgets('the practice page', (t) async {
        final rig = Rig05f();
        await show(
          t,
          PracticeLoopScreen(
            lesson: lesson,
            progress: Mem05f(),
            seed: 1,
            controllerFactory: rig.factory,
          ),
        );
        expect(find.text('$sign$open/$target'), findsOneWidget);
        expect(find.textContaining('Tempo $sign$open ·'), findsOneWidget);
        expect(find.textContaining('the target $sign$target'), findsOneWidget);
        final slider = t.widget<Slider>(
          find.byKey(const Key('practice-tempo-slider')),
        );
        expect(slider.label, '$sign$open');
        expect(_signs(t), {sign});
      });

      testWidgets('the result', (t) async {
        final summary = _run(score, lesson);
        Future<void> result(TempoLadderOutcome ladder, {FixCorrection? fix}) =>
            show(
              t,
              PracticeResultScreen(
                key: UniqueKey(),
                lesson: lesson,
                score: score,
                summary: summary,
                ladder: ladder,
                fix: fix,
              ),
            );
        await result(
          TempoLadderStepped(fromBpm: open, nextBpm: target),
          fix: FixCorrection(
            kind: FixKind.late,
            bar: 0,
            count: 2,
            plan: FixRepeatPlan(
              steps: [open - 10, open],
              nextBpm: open - 10,
              loop: null,
            ),
          ),
        );
        for (final line in [
          '$sign$open / $target',
          'Try again at $sign${open - 10}',
          'Repeat in steps: $sign${open - 10} → $sign$open',
        ]) {
          expect(find.text(line), findsOneWidget, reason: line);
        }
        expect(find.textContaining('target $sign$target'), findsWidgets);
        expect(_signs(t), {sign});
        await result(TempoLadderHeld(open));
        expect(find.textContaining('stays at $sign$open'), findsOneWidget);
        expect(_signs(t), {sign});
        await result(TempoLadderStepped(fromBpm: open, nextBpm: open + 5));
        expect(find.text('Play at $sign${open + 5}'), findsOneWidget);
        expect(_signs(t), {sign});
      });

      for (final completed in [false, true]) {
        final status = completed ? 'COMPLETED' : 'PASSED';
        final bpm = completed ? target : open;
        final record = V1PracticeRecord(
          lessonId: id,
          runs: 2,
          bestBpm: bpm,
          bestHeard: 1,
          bestAccuracy: .9,
          lastRunAt: _day,
          passedAt: _day,
          passedBpm: open,
          completedAt: completed ? _day : null,
          completedBpm: completed ? target : null,
        );

        testWidgets('the lesson list, $status', (t) async {
          await show(
            t,
            V1PracticeListScreen(
              catalog: Future.value(V1CourseCatalog([lesson])),
              progressFactory: (_) => _Progress(record),
              checksFactory: (_) => _Checks(),
              setupStore: MemorySetupProfileStore(),
            ),
          );
          final row = find.textContaining('$status · $sign$bpm');
          if (row.evaluate().isEmpty) {
            final unit = V1CourseCatalog([lesson]).levels.single.units.single;
            await t.tap(find.byKey(Key('v1-course-unit-${unit.id}')));
            await t.pumpAndSettle();
          }
          expect(row, findsOneWidget);
          expect(_signs(t), {sign});
        });

        testWidgets('the path, $status', (t) async {
          final catalog = V1CourseCatalog([lesson]);
          final data = PathLayerData(
            catalog,
            pathSummary(catalog, {id: record}, const {}),
            null,
          );
          await show(t, Scaffold(body: PathLayer(load: () async => data)));
          final row = find.textContaining('$status · $sign$bpm');
          if (row.evaluate().isEmpty) {
            final unit = data.summary.levels.single.units.single.id;
            await t.tap(find.byKey(Key('stage-path-unit-title-$unit')));
            await t.pumpAndSettle();
          }
          expect(row, findsOneWidget);
          expect(find.textContaining('Best tempo $sign$bpm'), findsOneWidget);
          expect(_signs(t), {sign});
        });
      }

      testWidgets('the next-day repeat', (t) async {
        final rig = Rig05f();
        await show(
          t,
          NextDayRepeatScreen(
            lesson: lesson,
            score: score,
            state: RepeatState(
              item: NextDayRepeat(
                lessonId: id,
                bar: 0,
                bpm: open,
                day: '2026-12-20',
                tries: const [RepeatResult.notYet],
              ),
            ),
            onChanged: (_) {},
            progress: Mem05f(),
            controllerFactory: rig.factory,
          ),
        );
        expect(find.textContaining('$sign$open'), findsWidgets);
        expect(_signs(t), {sign});
      });

      testWidgets('the example of one bar', (t) async {
        final listen = ReferenceListenController();
        addTearDown(listen.dispose);
        await show(
          t,
          Scaffold(
            body: ReferenceListenBar(
              controller: listen,
              score: score.onlyBar(0),
              tempoSign: lesson.tempoSign,
              tempos: [open],
            ),
          ),
        );
        expect(find.text('Listen at $sign$open'), findsOneWidget);
      });

      testWidgets('the metronome and the tools of the stage', (t) async {
        final rig = Rig05f();
        final run = rig.factory(
          score,
          PracticeTempo(openBpm: open, targetBpm: target),
          const PassCriteria(minAccuracy: .8),
        );
        final listen = ReferenceListenController();
        final metronome = StageMetronome(listen, () => null)
          ..attach(run, tempoSign: lesson.tempoSign);
        await show(
          t,
          Scaffold(
            body: ToolShelf(
              open: true,
              onToggle: () {},
              controller: run,
              listen: listen,
              metronome: metronome,
              pinned: false,
              onPinned: (_) {},
            ),
          ),
        );
        expect(find.text('Listen at $sign$open'), findsOneWidget);
        expect(_signs(t), {sign});
        expect(metronome.tempoSign('♩=${metronome.bpm}'), '$sign$open');
        // The next lesson on the stage brings its own sign.
        final other = _lesson(id == _dotted ? _plain : _dotted);
        final next = rig.factory(
          score,
          PracticeTempo(openBpm: open, targetBpm: target),
          const PassCriteria(minAccuracy: .8),
        );
        metronome.attach(next, tempoSign: other.tempoSign);
        expect(metronome.tempoSign('♩=1'), other.tempoSign('♩=1'));
        expect(metronome.tempoSign('♩=1'), isNot('${sign}1'));
        await t.pumpWidget(const SizedBox());
        metronome.dispose();
        next.dispose();
        listen.dispose();
        run.dispose();
        await t.runAsync(rig.audio.dispose);
      });
    });
  }

  testWidgets('the voice screen; a plain lesson keeps its BPM', (t) async {
    for (final (id, tempo) in [
      ('voc-s2-m07-06', '♩.=50'),
      ('voc-s3-m12-09', '♩.=50'),
      ('voc-s4-m18-11', '♩.=50'),
      ('voc-s1-m04-01', null),
    ]) {
      final rig = VoiceScreenRig(id);
      t.view.physicalSize = const Size(800, 5000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(const SizedBox());
      await t.pumpWidget(practiceHost(rig.screen));
      await t.pumpAndSettle();
      expect(
        t.widget<Text>(find.byKey(const Key('voice-bpm'))).data,
        tempo ?? '${rig.session.tempo} BPM',
        reason: id,
      );
    }
  });

  // The guitar and ear practice page takes the number as plain quarters: a
  // click on every big beat of `♩.=50` would sound 33 times a minute. None of
  // the six runs there; the voice screen counts them right. The one that opens
  // there first needs its tempo counted in dotted quarters before this list
  // may change.
  test('no lesson in dotted quarters runs on that practice page yet', () {
    final measured = <String>[
      for (final f in Directory('content/v1').listSync(recursive: true))
        if (f is File && f.path.endsWith('.json'))
          if (V1Lesson.decode(f.readAsBytesSync()) case final l
              when l.countsDottedQuarters &&
                  V1CourseCatalog.classify(l).$1 ==
                      V1LessonAvailability.measured)
            l.id,
    ];
    expect(measured, isEmpty);
  });

  test('the number, the beats and the clicks are the ones of the line', () {
    final lesson = _lesson(_dotted);
    final signed = V1PracticeCatalog.scoreOf(lesson)!;
    final bare = PracticeScore.parse(
      lesson.practice.sequence!,
      powerChordLabels: true,
    );
    expect(lesson.countsDottedQuarters, isTrue);
    expect(signed.totalBeats, bare.totalBeats);
    expect(signed.beatsPerBar, bare.beatsPerBar);
    expect(signed.clicksInBar(0), bare.clicksInBar(0));
    expect(
      [for (final e in signed.events) e.startBeat],
      [for (final e in bare.events) e.startBeat],
    );
  });
}
