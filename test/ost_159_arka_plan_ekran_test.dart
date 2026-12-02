// OST-159 (karar H-15) on the real practice screen: a run that goes to the
// background PAUSES; coming back shows the pause card with two working
// buttons (continue from the start of the bar / start over). `inactive` (the
// notification shade, an incoming call) pauses too: the audio layer closes
// capture there and the controller reads that as a pause, not a failure.
// Real screen, fake capture channel (test/support/ux_05f_rig.dart); the
// controller's own behaviour (no double count, time away, counters) is in
// test/ost_159_arka_plan_duraklat_test.dart.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/practice/loop/practice_loop_screen.dart';
import 'package:ostinato/app/practice/loop/practice_session_controller.dart';

import 'support/practice_host.dart';
import 'support/ux_05f_rig.dart';

V1Lesson _lesson() => V1Lesson.fromJson(
  jsonDecode(File('content/v1/gtr/gtr-s1-m02-02.json').readAsStringSync()),
);

Widget _screen(Rig05f rig, {String locale = 'en', double scale = 1}) =>
    practiceHost(
      locale: locale,
      Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: PracticeLoopScreen(
            lesson: _lesson(),
            progress: Mem05f(),
            seed: 1,
            controllerFactory: rig.factory,
          ),
        ),
      ),
    );

const _tall = Size(420, 2400);

Future<PracticeSessionController> _live(WidgetTester t, Rig05f rig) async {
  await play05f(t);
  await listen05f(t, rig);
  final c = rig.controller!;
  expect(c.phase, PracticePhase.running);
  return c;
}

Future<void> _toBackground(WidgetTester t) async {
  t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
  t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 20));
  }
}

final _note = find.byKey(const Key('practice-paused-note'));
final _resume = find.byKey(const Key('practice-resume'));
final _restart = find.byKey(const Key('practice-restart'));

void main() {
  testWidgets('going to the background pauses the run and shows the card', (
    t,
  ) async {
    final rig = Rig05f();
    await boot05f(t, _screen(rig), size: _tall);
    final c = await _live(t, rig);
    expect(_note, findsNothing);

    await _toBackground(t);

    expect(c.phase, PracticePhase.paused);
    expect(rig.channel.isRunning, isFalse, reason: 'nothing listens away');
    expect(_note, findsOneWidget);
    expect(_resume, findsOneWidget);
    expect(_restart, findsOneWidget);
    expect(
      find.text('Practice paused. The time you were away is not counted.'),
      findsOneWidget,
    );
    expect(find.text('Continue from the start of this bar'), findsOneWidget);
    expect(find.text('Start over'), findsOneWidget);
    expect(find.byKey(const Key('practice-stop')), findsNothing);
  });

  testWidgets('inactive (notification shade): capture closes, the run pauses '
      'and never fails', (t) async {
    // The audio layer closes capture itself on `inactive`; that must read as
    // a pause (card), not as the old "stopped" failure.
    final rig = Rig05f();
    await boot05f(t, _screen(rig), size: _tall);
    final c = await _live(t, rig);
    expect(_note, findsNothing);

    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 20));
    }

    expect(c.phase, PracticePhase.paused);
    expect(c.failure, isNull);
    expect(rig.channel.isRunning, isFalse);
    expect(_note, findsOneWidget);
    expect(_resume, findsOneWidget);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pump();
    expect(c.phase, PracticePhase.paused, reason: 'the learner decides');
  });

  testWidgets('"Continue" listens again and the card goes away', (t) async {
    final rig = Rig05f();
    await boot05f(t, _screen(rig), size: _tall);
    final c = await _live(t, rig);
    await _toBackground(t);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pump();
    expect(c.phase, PracticePhase.paused, reason: 'the learner decides');

    await t.tap(_resume);
    await t.pump();
    await t.pump();
    expect(c.phase, PracticePhase.starting);
    expect(rig.channel.isRunning, isTrue);
    expect(_note, findsNothing);

    await listen05f(t, rig);
    expect(c.phase, PracticePhase.running);
    expect(find.byKey(const Key('practice-stop')), findsOneWidget);
  });

  testWidgets('"Start over" begins a fresh run', (t) async {
    final rig = Rig05f();
    await boot05f(t, _screen(rig), size: _tall);
    final c = await _live(t, rig);
    await _toBackground(t);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pump();

    await t.tap(_restart);
    await t.pump();
    await t.pump();
    expect(c.phase, PracticePhase.starting);
    expect(c.outcomes, isEmpty);
    expect(c.summary, isNull);

    await listen05f(t, rig);
    expect(c.phase, PracticePhase.running);
    expect(_note, findsNothing);
  });

  testWidgets('leaving the screen while paused releases the microphone', (
    t,
  ) async {
    final rig = Rig05f();
    await boot05f(t, _screen(rig), size: _tall);
    await _live(t, rig);
    await _toBackground(t);
    expect(_resume, findsOneWidget);

    await t.pumpWidget(const SizedBox());
    await t.pump();
    expect(rig.channel.isRunning, isFalse);
  });

  testWidgets('leaving the screen right after "Continue" releases the '
      'microphone', (t) async {
    // Continue puts the run in `starting` (capture opening); the screen going
    // away at that moment must close what Continue opened.
    final rig = Rig05f();
    await boot05f(t, _screen(rig), size: _tall);
    final c = await _live(t, rig);
    await _toBackground(t);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pump();

    await t.tap(_resume);
    await t.pump();
    await t.pump();
    expect(c.phase, PracticePhase.starting);
    expect(rig.channel.isRunning, isTrue);

    await t.pumpWidget(const SizedBox());
    await t.pump();
    expect(rig.channel.isRunning, isFalse);
  });

  for (final locale in const ['en', 'tr']) {
    testWidgets('the card fits a small phone at 2x text ($locale)', (t) async {
      final rig = Rig05f();
      await boot05f(
        t,
        _screen(rig, locale: locale, scale: 2),
        size: const Size(320, 568),
      );
      // Small screen: scroll Play into view before the tap.
      await t.ensureVisible(find.byKey(const Key('practice-start')));
      await t.pump();
      await play05f(t);
      await listen05f(t, rig);
      await _toBackground(t);

      await t.ensureVisible(_resume);
      await t.pump();
      expect(_resume, findsOneWidget);
      expect(_restart, findsOneWidget);
      expect(t.takeException(), isNull, reason: 'no overflow at 2x text');
    });
  }
}
