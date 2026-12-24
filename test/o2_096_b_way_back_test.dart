// O2-096: a checkpoint the microphone judged and that was missed names the
// lesson to go back to: on its result page, from the course list and from the
// stage. Whoever was not judged is sent nowhere.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/practice/loop/practice_loop_screen.dart';
import 'package:ostinato/app/practice/loop/practice_marks.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/practice_result_screen.dart';
import 'package:ostinato/app/practice/loop/practice_session_controller.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_course_copy.dart';
import 'package:ostinato/app/practice/loop/v1_practice_list_screen.dart';
import 'package:ostinato/app/practice/loop/way_back.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';
import 'package:ostinato/app/stage/listening_off_store.dart';
import 'package:ostinato/app/stage/stage_home_screen.dart';

import 'practice_result_test.dart' show score, summary;
import 'support/practice_host.dart';
import 'support/ux_05f_rig.dart';

V1Lesson _lesson(String id) => V1Lesson.fromJson(
  jsonDecode(File('content/v1/gtr/$id.json').readAsStringSync()),
);

const _back = 'gtr-s1-m01-07', _checkpoint = 'gtr-s1-m01-08';

V1CourseCatalog _catalog() =>
    V1CourseCatalog([_lesson(_checkpoint), _lesson(_back)], course: 'gtr');

const _c = PracticeMark.correct, _d = PracticeMark.differentNote;
const _u = PracticeMark.couldNotHear;
const _missed = [_c, _c, _d, _d, _d, _d, _c, _c];

/// The lesson before the checkpoint is passed, so the stage is at it.
class _BackPassed extends Mem05f {
  @override
  Future<Map<String, V1PracticeRecord>> load() async => {
    _back: await recordRun(_back, summary(List.filled(8, _c))),
  };
}

void _tall(WidgetTester t) {
  t.view.physicalSize = const Size(800, 5000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

/// Ends the run of [rig] with [s]: the screen opens its result.
Future<void> _finish(WidgetTester t, Rig05f rig, PracticeRunSummary s) async {
  final c = rig.controller!
    ..summary = s
    ..phase = PracticePhase.finished;
  c.metronomeSound = c.metronomeSound; // tells the screen
  await t.pumpAndSettle();
  expect(find.byType(PracticeResultScreen), findsOneWidget);
}

void main() {
  testWidgets('only a judged miss names the lesson', (t) async {
    _tall(t);
    final way = WayBack(
      state: V1CourseState(_catalog(), const {}, const {}),
      onOpen: (_) {},
    );
    for (final (name, s, shown) in [
      ('missed', summary(_missed), true),
      ('passed', summary(List.filled(8, _c)), false),
      ('hardly heard', summary([_d, _u, _u, _u, _u, _u, _u, _u]), false),
      ('silent', summary(List.filled(8, _u)), false),
      ('stopped early', summary(_missed, completed: false), false),
      ('looped', summary(_missed, loop: true), false),
      ('only too slow', summary(List.filled(8, _c), bpm: 45), false),
    ]) {
      await t.pumpWidget(
        practiceHost(
          PracticeResultScreen(
            lesson: _lesson(_checkpoint),
            score: score,
            summary: s,
            wayBack: way,
          ),
        ),
      );
      expect(
        find.text(V1CourseCopy.wayBackFailed.$1),
        shown ? findsOneWidget : findsNothing,
        reason: name,
      );
    }
    await t.pumpWidget(
      practiceHost(
        PracticeResultScreen(
          lesson: _lesson(_checkpoint),
          score: score,
          summary: summary(_missed),
        ),
      ),
    );
    expect(find.byKey(const Key('way-back')), findsNothing);
  });

  testWidgets('the practice screen hands its way back to the result', (
    t,
  ) async {
    _tall(t);
    final rig = Rig05f();
    final opened = <String>[];
    await t.pumpWidget(
      practiceHost(
        PracticeLoopScreen(
          lesson: _lesson(_checkpoint),
          progress: Mem05f(),
          controllerFactory: rig.factory,
          setupStore: MemorySetupProfileStore(),
          wayBack: WayBack(
            state: V1CourseState(_catalog(), const {}, const {}),
            onOpen: (l) => opened.add(l.id),
          ),
        ),
      ),
    );
    await t.pump();
    await _finish(t, rig, summary(_missed));
    await t.tap(find.byKey(const Key('way-back-$_back')));
    expect(opened, [_back]);
    await dispose05f(t, rig);
  });

  testWidgets('from the course list: back to the list, then the lesson', (
    t,
  ) async {
    _tall(t);
    await t.pumpWidget(
      practiceHost(
        V1PracticeListScreen(
          catalog: Future.value(_catalog()),
          progressFactory: (_) => Mem05f(),
          checksFactory: (_) => Checks05f(),
          setupStore: MemorySetupProfileStore(),
          paidFeaturesAvailable: false,
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('v1-practice-$_checkpoint')));
    await t.pumpAndSettle();
    final practice = t.widget<PracticeLoopScreen>(
      find.byType(PracticeLoopScreen),
    );
    expect(practice.lesson.id, _checkpoint);
    practice.wayBack!.onOpen(_catalog().lesson(_back)!);
    await t.pumpAndSettle();
    PracticeLoopScreen shown() =>
        t.widget<PracticeLoopScreen>(find.byType(PracticeLoopScreen));
    expect(shown().lesson.id, _back);
    Navigator.of(t.element(find.byType(Scaffold).last)).pop();
    await t.pumpAndSettle();
    expect(find.byType(V1PracticeListScreen), findsOneWidget);
  });

  testWidgets('from the stage: the lesson opens above the course list', (
    t,
  ) async {
    final rig = Rig05f();
    await boot05f(
      t,
      practiceHost(
        StageHomeScreen(
          catalog: _catalog(),
          progressFactory: (_) => _BackPassed(),
          checksFactory: (_) => Checks05f(),
          controllerFactory: rig.factory,
          seed: 1,
          setupStore: MemorySetupProfileStore(),
          listeningOffStore: MemoryListeningOffStore(),
        ),
      ),
      size: const Size(800, 5000),
    );
    final practice = t.widget<PracticeLoopScreen>(
      find.byType(PracticeLoopScreen),
    );
    expect(practice.lesson.id, _checkpoint);
    await _finish(t, rig, summary(_missed));
    await t.tap(find.byKey(const Key('way-back-$_back')));
    await t.pumpAndSettle();
    expect(find.byType(PracticeResultScreen), findsNothing);
    final opened = t.widget<PracticeLoopScreen>(
      find.byType(PracticeLoopScreen),
    );
    expect((opened.lesson.id, opened.stageMode), (_back, false));
    Navigator.of(t.element(find.byType(Scaffold).last)).pop();
    await t.pumpAndSettle();
    expect(find.byType(V1PracticeListScreen), findsOneWidget);
    Navigator.of(t.element(find.byType(V1PracticeListScreen))).pop();
    await t.pumpAndSettle();
    expect(
      t.widget<PracticeLoopScreen>(find.byType(PracticeLoopScreen)).stageMode,
      isTrue,
    );
    await dispose05f(t, rig);
  });
}
