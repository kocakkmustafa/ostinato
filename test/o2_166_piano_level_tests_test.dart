// O2-166: the three piano level tests as parts that are played. The judge is
// the real one; keyboard and microphone are stand-ins.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/audio/audio_capture_channel.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/audio/mic_permission_gate.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/design/ostinato_theme.dart';
import 'package:ostinato/app/midi/midi_event.dart';
import 'package:ostinato/app/midi/midi_keyboard_host.dart';
import 'package:ostinato/app/piano/piano_copy.dart';
import 'package:ostinato/app/piano/piano_key_run.dart';
import 'package:ostinato/app/piano/piano_line_maker.dart';
import 'package:ostinato/app/piano/piano_task.dart';
import 'package:ostinato/app/piano/piano_task_screen.dart';
import 'package:ostinato/app/practice/loop/practice_judge.dart';
import 'package:ostinato/app/practice/loop/practice_loop_screen.dart';
import 'package:ostinato/app/practice/loop/practice_marks.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/practice_session_controller.dart';
import 'package:ostinato/app/practice/loop/practice_transport.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_course_copy.dart';
import 'package:ostinato/app/practice/loop/v1_lesson_reader_screen.dart';
import 'package:ostinato/app/practice/loop/v1_practice_catalog.dart';
import 'package:ostinato/app/test_flow/test_flow_copy.dart';
import 'package:ostinato/app/test_flow/test_flow_screen.dart';
import 'package:ostinato/app/test_flow/test_flow_store.dart';
import 'package:ostinato/src/rust/api.dart';
import 'package:ostinato/src/rust/frb_generated.dart';
import 'package:permission_handler/permission_handler.dart';

import 'support/localized_widget_ready.dart';
import 'support/piano_rig.dart';

const _tests = ['pno-s1-test', 'pno-s2-test', 'pno-s3-test'];

/// The parts that ask for a line of the course, and the lesson it is from.
const _written = {
  ('pno-s2-test', 0): 'pno-s2-m05-12',
  ('pno-s2-test', 1): 'pno-s2-m06-12',
  ('pno-s2-test', 2): 'pno-s2-m07-11',
  ('pno-s3-test', 0): 'pno-s3-m10-12',
  ('pno-s3-test', 1): 'pno-s3-m14-01',
  ('pno-s3-test', 4): 'pno-s3-m14-04',
};

Finder _key(String name) => find.byKey(Key(name));

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 12; i++) {
    await t.pump(const Duration(milliseconds: 1));
  }
}

Future<void> _tap(WidgetTester t, String key) async {
  await t.tap(_key(key));
  await _settle(t);
}

Future<void> _show(WidgetTester t, Widget screen) async {
  t.view.physicalSize = const Size(420, 4000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(theme: ostinatoTheme(), home: screen));
  await _settle(t);
}

/// A made or written line of a part as the task the page gets.
PianoTask _task(V1Lesson test, V1TestSection part, [int seed = 0]) {
  final made = part.line == null
      ? (hands: part.hands!, sequence: part.sequence!, notation: null)
      : makePianoLine(part.line!, math.Random(seed));
  return PianoTask.of(
    test.forKeys(part, hands: made.hands, sequence: made.sequence),
  )!;
}

void main() {
  setUpAll(() async {
    await prepareRootTranslations();
    await loadHostKeyJudge();
  });
  tearDownAll(RustLib.dispose);
  setUp(() {
    MicPermissionGate.resetForTest();
    MicPermissionGate.status = () async => PermissionStatus.granted;
  });
  tearDown(MicPermissionGate.resetForTest);

  test('every part is played or clapped, and all of them decide', () {
    final kinds = {
      for (final id in _tests)
        id: [for (final p in pianoLesson(id).practice.sections) p.kind.name],
    };
    expect(kinds, {
      'pno-s1-test': ['keys', 'keys', 'keys', 'clap'],
      'pno-s2-test': ['keys', 'keys', 'keys', 'keys', 'keys'],
      'pno-s3-test': ['keys', 'keys', 'keys', 'keys', 'keys'],
    });
    for (final id in _tests) {
      final parts = pianoLesson(id).practice.sections;
      expect(parts.every((p) => p.required), isTrue, reason: id);
      for (final (i, p) in parts.indexed) {
        final source = _written[(id, i)];
        expect(p.hands == null, source == null, reason: '$id $i');
        if (source == null) continue;
        final from = pianoLesson(source).practice;
        expect(
          (p.hands!.right, p.hands!.left, p.sequence, p.tempo!.target),
          (
            from.hands!.right,
            from.hands!.left,
            from.sequence,
            from.tempo!.target,
          ),
          reason: '$id $i',
        );
      }
    }
  });

  test('a made line never has two keys at once, and it changes', () {
    for (final id in _tests) {
      final test = pianoLesson(id);
      for (final part in test.practice.sections) {
        final spec = part.line;
        if (spec == null) continue;
        final seen = <String>{};
        for (var seed = 0; seed < 200; seed++) {
          final task = _task(test, part, seed);
          final why =
              '${part.title.en}, seed $seed: ${task.hands.right} / '
              '${task.hands.left}';
          final line = task.schedule(judgeKeyRun);
          expect(SingleKeyLine.of(task, line), isNotNull, reason: why);
          expect(line.beatsPerBar, 4, reason: why);
          expect(barCountOf(line), spec.bars, reason: why);
          expect(line.totalBeats, spec.bars * 4, reason: why);
          expect(
            line.notes.every((n) => n.midi >= 36 && n.midi <= 84),
            isTrue,
            reason: why,
          );
          expect(
            {for (final n in line.notes) n.leftHand},
            switch (spec.form) {
              V1KeyForm.namedKeys || V1KeyForm.rightHand => {false},
              V1KeyForm.accompaniment => {true},
              _ => {true, false},
            },
            reason: why,
          );
          if (spec.form == V1KeyForm.namedKeys) {
            expect({for (final n in line.notes) n.midi}, hasLength(8));
          }
          if (spec.form == V1KeyForm.bassAndMelody) {
            // Module 8 has taught C3–G3 and C4–G4, and nothing outside.
            var before = 64;
            for (final n in line.notes) {
              expect(
                n.midi,
                n.leftHand
                    ? inInclusiveRange(48, 55)
                    : inInclusiveRange(60, 67),
                reason: why,
              );
              if (n.leftHand) continue;
              expect((n.midi - before).abs(), lessThan(6), reason: why);
              before = n.midi;
            }
          }
          seen.add(task.lesson.practice.sequence!);
        }
        expect(seen.length, greaterThan(20), reason: part.title.en);
      }
    }
  });

  test('the written parts can be judged by the microphone too', () {
    for (final (id, i) in _written.keys) {
      final test = pianoLesson(id);
      final task = _task(test, test.practice.sections[i]);
      expect(
        SingleKeyLine.of(task, task.schedule(judgeKeyRun)),
        isNotNull,
        reason: '$id $i',
      );
    }
  });

  group('what passes', () {
    /// A run of [task] without its first [wrong] keys, with [extra] keys more
    /// and every key [lateMs] late.
    PianoKeyResult played(
      PianoTask task, {
      int wrong = 0,
      int extra = 0,
      double lateMs = 0,
      bool calibrated = true,
    }) {
      final line = task.schedule(judgeKeyRun);
      final bpm = task.tempo?.target.toDouble();
      final beat = 60000 / (bpm ?? 60);
      return PianoKeyResult(
        source: const MidiSource(id: 'kbd', name: 'Test keys'),
        report: judgeKeyRun(
          input: task.input(
            presses: [
              for (final n in line.notes.skip(wrong))
                KeyRunPress(
                  midi: n.midi,
                  downMs: n.startBeat * beat + lateMs,
                  upMs: (n.startBeat + n.holdBeats * .9) * beat + lateMs,
                ),
              for (var i = 0; i < extra; i++)
                KeyRunPress(midi: 21, downMs: 40.0 * i, upMs: 40.0 * i + 20),
            ],
            bpm: bpm,
            calibrated: calibrated,
          ),
        ),
        withClick: bpm != null,
        timingKnown: bpm != null && calibrated,
      );
    }

    final first = pianoLesson('pno-s1-test');
    final second = pianoLesson('pno-s2-test');

    test('named keys: 7 of 8', () {
      final task = _task(first, first.practice.sections[0]);
      bool passes({int wrong = 0, int extra = 0}) =>
          played(task, wrong: wrong, extra: extra).passes(task.lesson);
      expect(passes(), isTrue);
      expect(passes(wrong: 1), isTrue);
      expect(passes(wrong: 2), isFalse);
      expect(passes(extra: 1), isTrue);
      expect(passes(extra: 2), isFalse, reason: 'pressing every key');
    });

    test('a line: the share of the level, not the count for named keys', () {
      final task = _task(second, second.practice.sections[2]);
      final notes = task.schedule(judgeKeyRun).notes.length;
      final may = notes - (notes * .85).ceil();
      expect(played(task, wrong: may).passes(task.lesson), isTrue);
      expect(played(task, wrong: may + 1).passes(task.lesson), isFalse);
      final right = _task(first, first.practice.sections[1]);
      final all = right.schedule(judgeKeyRun).notes.length;
      expect(all, greaterThan(9));
      expect(played(right, wrong: all - 7).passes(right.lesson), isFalse);
    });

    test('late counts only when the delay was measured', () {
      final task = _task(second, second.practice.sections[2]);
      final late = played(task, lateMs: 240);
      expect(late.passes(task.lesson), isFalse);
      final unknown = played(task, lateMs: 240, calibrated: false);
      expect(unknown.passes(task.lesson), isTrue);
    });
  });

  test('the microphone: the share of all notes, not of those it heard', () {
    final task = _task(
      pianoLesson('pno-s2-test'),
      pianoLesson('pno-s2-test').practice.sections[2],
    );
    final line = SingleKeyLine.of(task, task.schedule(judgeKeyRun))!;
    final all = line.score.events.length;
    bool passes({required int wrong, required int unheard}) => microphonePasses(
      PracticeRunSummary.of(
        score: line.score,
        outcomes: [
          for (var i = 0; i < all; i++)
            NoteOutcome(
              eventIndex: i,
              bar: 0,
              pass: 0,
              mark: i < wrong
                  ? PracticeMark.differentNote
                  : i < wrong + unheard
                  ? PracticeMark.couldNotHear
                  : PracticeMark.correct,
            ),
        ],
        bpm: 80,
        openBpm: 80,
        targetBpm: 80,
        completed: true,
        loopUsed: false,
        waitUsed: false,
        criteria: PassCriteria.forLesson(task.lesson),
      ),
      task.lesson,
    );
    final may = all - (all * .85).ceil();
    expect(passes(wrong: 0, unheard: 0), isTrue);
    expect(passes(wrong: may, unheard: 0), isTrue);
    expect(passes(wrong: 0, unheard: may), isTrue);
    expect(passes(wrong: 1, unheard: may), isFalse, reason: 'together');
  });

  test('the count for named keys does not reach a part with a tempo', () {
    final first = pianoLesson('pno-s1-test');
    expect(first.practice.pass.minCorrect, 7);
    for (final part in first.practice.sections) {
      final lesson = part.kind == V1SectionKind.clap
          ? first.forSection(part)
          : _task(first, part).lesson;
      expect(
        lesson.practice.pass.minCorrect,
        part.tempo == null ? 7 : null,
        reason: part.title.en,
      );
    }
  });

  test('claps nobody heard count as missed in a piano test', () {
    final first = pianoLesson('pno-s1-test');
    final clap = first.forSection(first.practice.sections[3]);
    final score = V1PracticeCatalog.scoreOf(clap, seed: 1)!;
    final all = score.events.length;
    final level = PassCriteria.forLesson(clap, score: score);
    bool passes(PassCriteria criteria, {required int late, int unheard = 0}) =>
        PracticeRunSummary.of(
          score: score,
          outcomes: [
            for (final (i, e) in score.events.indexed)
              NoteOutcome(
                eventIndex: e.index,
                bar: 0,
                pass: 0,
                mark: i < late
                    ? PracticeMark.differentNote
                    : i < late + unheard
                    ? PracticeMark.couldNotHear
                    : PracticeMark.correct,
              ),
          ],
          bpm: 70,
          openBpm: 70,
          targetBpm: 70,
          completed: true,
          loopUsed: false,
          waitUsed: false,
          criteria: criteria,
        ).gate.passed;
    final may = all - (all * .75).ceil();
    final unheard = (all * .2).floor();
    expect(passes(level.ofAll(all), late: may), isTrue);
    expect(passes(level.ofAll(all), late: may + 1), isFalse);
    // The rule names one share: as many may be unheard as may be late.
    expect(passes(level.ofAll(all), late: 0, unheard: may), isTrue);
    expect(passes(level.ofAll(all), late: 0, unheard: may + 1), isFalse);
    final late = may - unheard + 1;
    expect(passes(level, late: late, unheard: unheard), isTrue);
    expect(
      passes(level.ofAll(all), late: late, unheard: unheard),
      isFalse,
      reason: 'less than 75 % of all claps',
    );
  });

  group('the page as one try', () {
    testWidgets('no key at all: the try does not count, and it says so', (
      t,
    ) async {
      final told = <bool>[];
      final first = pianoLesson('pno-s1-test');
      final rig = PianoRig(
        _task(first, first.practice.sections[0]).lesson,
        test: PianoTestTry(hearFirst: false, onResult: told.add),
      );
      await _show(t, rig.screen);
      rig.phone.port.plug();
      await _settle(t);
      await _tap(t, 'piano-start');
      await _tap(t, 'piano-done');
      expect(told, isEmpty);
      expect(find.text(PianoCopy.testNotCounted.$1), findsOneWidget);
      expect(_key('piano-test-verdict'), findsNothing);
      expect(_key('piano-back-to-test'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      await _settle(t);
      rig.phone.keyboard.dispose();
    });

    testWidgets('named keys with a keyboard: verdict, then back', (t) async {
      final told = <bool>[];
      final first = pianoLesson('pno-s1-test');
      final task = _task(first, first.practice.sections[0]);
      final rig = PianoRig(
        task.lesson,
        test: PianoTestTry(hearFirst: false, onResult: told.add),
      );
      await _show(t, rig.screen);
      rig.phone.port.plug();
      await _settle(t);
      expect(_key('piano-one-try'), findsOneWidget);
      expect(_key('piano-listen'), findsNothing, reason: 'not before the try');
      expect(_key('piano-click'), findsNothing);
      expect(_key('piano-pass-rule'), findsOneWidget);
      expect(find.text(PianoCopy.eitherHand.$1), findsOneWidget);
      expect(find.text(PianoCopy.rightHand.$1), findsNothing);
      await _tap(t, 'piano-start');
      final keys = [for (final n in task.schedule(judgeKeyRun).notes) n.midi];
      for (final (i, key) in keys.indexed) {
        rig.phone.port
          ..press(key, 1000000 * (i + 1), id: 'kbd')
          ..release(key, 1000000 * (i + 1) + 500000, id: 'kbd');
      }
      await _settle(t);
      expect(told, [true]);
      expect(
        t.widget<Text>(_key('piano-test-verdict')).data,
        TestFlowCopy.partPassed.$1,
      );
      expect(find.text(PianoCopy.notSaved.$1), findsNothing);
      expect(_key('piano-start'), findsNothing, reason: 'one try');
      expect(_key('piano-back-to-test'), findsOneWidget);
      expect(_key('piano-listen'), findsOneWidget, reason: 'now it may sound');
      await t.pumpWidget(const SizedBox());
      await _settle(t);
      expect(told, [true]);
      rig.phone.keyboard.dispose();
    });

    for (final pulled in [false, true]) {
      testWidgets('${pulled ? 'pulled out' : 'stopped'}: nothing is told', (
        t,
      ) async {
        final told = <bool>[];
        final rig = PianoRig(
          pianoLesson('pno-s1-m02-02'),
          test: PianoTestTry(hearFirst: true, onResult: told.add),
        );
        await _show(t, rig.screen);
        rig.phone.port.appear('a');
        await _settle(t);
        expect(_key('piano-listen'), findsOneWidget);
        await _tap(t, 'piano-start');
        if (pulled) {
          rig.phone.port.pullCable(2000, 'a');
          await _settle(t);
          expect(_key('piano-failure'), findsOneWidget);
        } else {
          await _tap(t, 'piano-stop');
        }
        expect(told, isEmpty);
        expect(find.text(PianoCopy.testNotCounted.$1), findsOneWidget);
        expect(_key('piano-test-verdict'), findsNothing);
        expect(_key('piano-back-to-test'), findsOneWidget);
        await t.pumpWidget(const SizedBox());
        await _settle(t);
        rig.phone.keyboard.dispose();
      });
    }

    for (final wrong in [0, 3]) {
      testWidgets('the microphone tells its verdict: $wrong of 7 wrong', (
        t,
      ) async {
        final told = <bool>[];
        final rig =
            PianoRig(
                pianoLesson('pno-s1-m02-02', passText: 'Four of five.'),
                keyboard: false,
                test: PianoTestTry(hearFirst: false, onResult: told.add),
              )
              ..answers.addAll([
                for (var i = 0; i < wrong; i++)
                  const NoteJudgement(
                    PracticeMark.differentNote,
                    observedMidi: 40,
                  ),
              ]);
        await _show(t, rig.screen);
        await _tap(t, 'piano-start');
        rig.phone.channel.pushRouteChange('ios:BuiltInMic');
        rig.listenTo(100000);
        await _settle(t);
        rig.phone.channel.pushMetronomeAnchor(PianoRig.anchorUs);
        await _settle(t);
        for (var us = 200000; us < rig.beatAt(11); us += 100000) {
          rig.listenTo(us);
          await t.pump(const Duration(milliseconds: 1));
          await t.pump(const Duration(milliseconds: 1));
        }
        await _settle(t);
        expect(told, [wrong == 0]);
        expect(
          t.widget<Text>(_key('piano-test-verdict')).data,
          (wrong == 0 ? TestFlowCopy.partPassed : TestFlowCopy.partNotYet).$1,
        );
        // Why it was not enough stands under the verdict.
        expect(
          _key('piano-pass-rule'),
          wrong == 0 ? findsNothing : findsOneWidget,
        );
        await t.pumpWidget(const SizedBox());
        await _settle(t);
        rig.phone.keyboard.dispose();
      });
    }
  });

  testWidgets('the test runs its parts on the piano page', (t) async {
    final lesson = pianoLesson('pno-s2-test');
    final flow = _Flow();
    Future<PianoTaskScreen> next() async {
      await t.tap(_key('test-flow-continue'));
      await _settle(t);
      await t.pump(const Duration(seconds: 1));
      return t.widget<PianoTaskScreen>(find.byType(PianoTaskScreen));
    }

    Future<void> back() async {
      Navigator.of(t.element(find.byType(PianoTaskScreen))).pop();
      await _settle(t);
      await t.pump(const Duration(seconds: 1));
      await _settle(t);
    }

    Widget screen() => MidiKeyboardHost(
      available: false,
      child: TestFlowScreen(lesson: lesson, store: flow, checks: _Checks()),
    );
    await _show(t, screen());
    final page = await next();
    expect(page.test!.hearFirst, isTrue);
    expect(page.keyboard, isNull);
    expect(
      page.task.lesson.practice.sequence,
      lesson.practice.sections[0].sequence,
    );
    page.test!.onResult(true);
    await back();
    expect(flow.data.keys, [0]);

    // A made part is another line at every try.
    for (final i in [1, 2]) {
      flow.data[i] = TestSectionResult(
        index: i,
        passed: true,
        at: DateTime.utc(2026),
      );
    }
    await t.pumpWidget(const SizedBox());
    await _show(t, screen());
    final lines = <String>{};
    for (var i = 0; i < 2; i++) {
      final page = await next();
      expect(page.test!.hearFirst, isFalse);
      lines.add(page.task.lesson.practice.sequence!);
      await back();
    }
    expect(lines, hasLength(2));
    expect(flow.data.keys, [0, 1, 2], reason: 'left without a try');
  });

  testWidgets('the clapping part starts at the tempo it passes at', (t) async {
    final lesson = pianoLesson('pno-s1-test');
    final flow = _Flow();
    for (final i in [0, 1, 2]) {
      flow.data[i] = TestSectionResult(
        index: i,
        passed: true,
        at: DateTime.utc(2026),
      );
    }
    await _show(
      t,
      TestFlowScreen(lesson: lesson, store: flow, checks: _Checks()),
    );
    await t.tap(_key('test-flow-continue'));
    await _settle(t);
    await t.pump(const Duration(seconds: 1));
    final page = t.widget<PracticeLoopScreen>(find.byType(PracticeLoopScreen));
    expect(page.testTry, isTrue);
    expect(page.lesson.practice.practiceTempo!.open, 50);

    PracticeTempo? tempo;
    PassCriteria? criteria;
    int? notes;
    await t.pumpWidget(const SizedBox());
    await _settle(t);
    final audio = AudioInputController(
      channel: FakeAudioCaptureChannel(),
      requestMicrophonePermission: () async => PermissionStatus.granted,
    );
    await _show(
      t,
      PracticeLoopScreen(
        lesson: page.lesson,
        progress: page.progress,
        testTry: true,
        controllerFactory: (score, asked, c) {
          (tempo, criteria, notes) = (asked, c, score.events.length);
          return PracticeSessionController(
            score: score,
            tempo: asked,
            audio: audio,
            criteria: c,
            analyzer: (r) async => judgeNote(r),
          );
        },
      ),
    );
    expect((tempo!.openBpm, tempo!.targetBpm), (70, 70));
    expect(criteria!.minCorrect, (notes! * .75).ceil());
    await t.pumpWidget(const SizedBox());
    await audio.dispose();
  });

  test('only a piano test played at the keys shows its pass rule', () {
    for (final id in _tests) {
      final lesson = pianoLesson(id);
      expect(pianoTestRule(lesson), same(lesson.practice.pass.text));
      expect(pianoTestRule(lesson), isNotNull);
    }
    // In a voice lesson the same field holds the author's notes.
    var notes = 0;
    for (final file in Directory(
      'content/v1/voc',
    ).listSync().whereType<File>().where((f) => f.path.endsWith('.json'))) {
      final lesson = V1Lesson.fromJson(
        jsonDecode(file.readAsStringSync()) as Map<String, dynamic>,
      );
      if (lesson.practice.pass.text != null) notes++;
      expect(pianoTestRule(lesson), isNull, reason: lesson.id);
    }
    expect(notes, greaterThan(0));
  });

  testWidgets('the reader names the test as one that is played', (t) async {
    for (final id in _tests) {
      final lesson = V1CourseCatalog([pianoLesson(id)], course: 'pno');
      await _show(
        t,
        V1LessonReaderScreen(lesson: lesson.lessons.single, checks: _Checks()),
      );
      expect(find.text(TestFlowCopy.bannerPlayed.$1), findsOneWidget);
      expect(find.text(V1CourseCopy.reasonPiano.$1), findsNothing);
      expect(_key('v1-reader-reference'), findsNothing);
      expect(_key('v1-reader-pass-rule'), findsOneWidget);
      expect(_key('v1-reader-test-flow'), findsOneWidget);
      // Only playing its parts passes a test.
      expect(_key('v1-reader-mark-done'), findsNothing);
      expect(_key('v1-reader-check-0'), findsNothing);
      await t.pumpWidget(const SizedBox());
    }
  });
}

final class _Flow implements TestFlowProgress {
  final data = <int, TestSectionResult>{};
  @override
  Future<Map<int, TestSectionResult>> load(String lessonId) async =>
      Map.of(data);
  @override
  Future<TestSectionResult> record(
    String lessonId,
    int index, {
    required bool passed,
    DateTime? at,
  }) async => data[index] = TestSectionResult(
    index: index,
    passed: passed,
    at: DateTime.utc(2026),
  );
}

final class _Checks implements V1LessonChecks {
  @override
  Future<Map<String, V1LessonCheck>> load() async => const {};
  @override
  Future<V1LessonCheck> record(
    String lessonId,
    V1CheckEvidence evidence, {
    DateTime? at,
  }) async => V1LessonCheck(
    lessonId: lessonId,
    evidence: evidence,
    at: DateTime.utc(2026),
  );
}
