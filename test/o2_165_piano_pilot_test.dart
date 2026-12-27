// O2-165: the pilot itself, with a stand-in for the phone's keyboard system and
// the real judge. It has to pass on a good one and to say so on a bad one: an
// instrument that finds nothing wrong anywhere measures nothing.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/design/ostinato_theme.dart';
import 'package:ostinato/app/midi/midi_keyboard.dart';
import 'package:ostinato/app/piano/piano_task.dart';
import 'package:ostinato/app/piano/piano_task_screen.dart';
import 'package:ostinato/src/rust/api.dart';
import 'package:ostinato/src/rust/frb_generated.dart';

import '../tool/piano_pilot/pilot.dart';
import 'support/fake_midi_bluetooth.dart';
import 'support/localized_widget_ready.dart';
import 'support/piano_rig.dart';

/// Its clock is the test's; a frame takes [frame].
final class _Stage implements PilotStage {
  _Stage(
    this.t, {
    this.frame = const Duration(milliseconds: 16),
    this.drops,
    this.blind = false,
    this.sendUs = 200,
    this.refuses = false,
    this.judge = judgeKeyRun,
  });

  final WidgetTester t;
  final Duration frame;

  /// The end of every fifth frame is never reported.
  final bool blind;
  int _frames = 0;

  /// How long the system takes for one message.
  final int sendUs;

  /// The system allows no virtual keyboard.
  final bool refuses;

  /// Which messages never arrive (counted from 0).
  final bool Function(int message, int status)? drops;

  @override
  final KeyJudge judge;

  final rig = MidiScreenRig(bluetooth: false);
  int _us = 5000000;
  int _messages = 0;
  int _waiting = 0;
  bool _plugged = false;

  @override
  String get build => 'test';

  @override
  MidiKeyboard get keyboard => rig.keyboard;

  @override
  int get clockUs => _us;

  @override
  Future<void> plug() async {
    if (refuses) throw StateError('-10844');
    if (!_plugged) rig.port.plug('kbd', 'Yula Lab Virtual Keyboard');
    _plugged = true;
  }

  @override
  Future<void> unplug() async {
    if (_plugged) rig.port.pullCable(_us);
    _plugged = false;
  }

  @override
  Future<int> send(int status, int key, int value) async {
    if (!_plugged) throw StateError('not open');
    final at = _us;
    if (!(drops?.call(_messages++, status) ?? false)) {
      rig.port.send(at, [status, key, value]);
    }
    _us += sendUs;
    return at;
  }

  Future<void> _pump(Duration time) async {
    _us += time.inMicroseconds;
    await t.pump(time);
  }

  @override
  Future<void> wait(Duration time) async {
    final end = _us + time.inMicroseconds;
    while (_waiting > 0 && _us < end) {
      await _pump(frame);
    }
    if (_us < end) await _pump(Duration(microseconds: end - _us));
  }

  @override
  Future<void> open(PianoTask task) async {
    await t.pumpWidget(
      MaterialApp(
        theme: ostinatoTheme(),
        locale: const Locale('en'),
        supportedLocales: appSupportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        home: PianoTaskScreen(
          key: UniqueKey(),
          task: task,
          keyboard: keyboard,
          store: rig.store,
          environment: rig.environment,
          createAudio: rig.createAudio,
          loadJudge: () async {},
          judge: judge,
          port: (_) => null,
        ),
      ),
    );
    await _pump(frame);
  }

  @override
  Future<PilotFrame?> frameShowing(bool Function() shown) {
    final done = Completer<PilotFrame?>();
    _waiting++;
    var tries = 0;
    void next() => t.binding.addPostFrameCallback((_) {
      final yes = shown();
      if (!yes && ++tries < 300) return next();
      _waiting--;
      final told = yes && !(blind && _frames++ % 5 == 0);
      // It began when the time of this pump began.
      final began = _us - frame.inMicroseconds;
      done.complete(told ? (beganUs: began, endUs: _us) : null);
    });
    next();
    return done.future;
  }
}

Future<List<String>> _run(
  WidgetTester t,
  _Stage stage, {
  int pairs = 200,
  int shown = 20,
}) async {
  t.view.physicalSize = const Size(400, 700);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final lines = <String>[];
  await PianoPilot(stage, lines.add, pairs: pairs, shown: shown).run();
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 1));
  stage.keyboard.dispose();
  return lines;
}

List<String> _failed(List<String> lines) => [
  for (final l in lines)
    if (l.startsWith('FAIL ')) l.substring(5).split(' · ').first,
];

void main() {
  setUpAll(() async {
    await prepareRootTranslations();
    await loadHostKeyJudge();
  });
  tearDownAll(RustLib.dispose);

  test('the lesson of the pilot is the one of the course', () {
    final course = pianoLesson('pno-s2-m08-07');
    final pilot = pilotLesson();
    expect(pilot.hands.right, course.practice.hands!.right);
    expect(pilot.hands.left, course.practice.hands!.left);
    expect(pilot.tempo!.target, course.practice.tempo!.target);
    expect(pilot.lesson.id, course.id);
  });

  test('95 of 100 is a value that was measured', () {
    final values = [for (var i = 100; i > 0; i--) i.toDouble()];
    expect(percentile(values, .5), 50);
    expect(percentile(values, .95), 95);
    expect(percentile(values, 1), 100);
    expect(percentile([7], .95), 7);
  });

  testWidgets('a good keyboard: everything passes, nothing more is said', (
    t,
  ) async {
    final lines = await _run(t, _Stage(t), pairs: PilotLimits.pairs);
    expect(_failed(lines), isEmpty, reason: lines.join('\n'));
    expect(lines.first, startsWith('LIMITS'), reason: 'before any number');
    expect(lines, contains('| 1000 | 0 | 0 | 0 |'));
    expect(
      lines,
      contains(startsWith('| as written | 20 of 20 | 0 | 4 of 4 |')),
    );
    expect(
      lines,
      contains(
        startsWith('| one key of a chord left out | 19 of 20 | 0 | 3 of 3'),
      ),
    );
    expect(
      lines,
      contains('No student and no other outside person took part.'),
    );
    expect(lines.last, matches(RegExp(r'^DONE passed=\d+ failed=0$')));
  });

  testWidgets('lost releases are seen as stuck keys and as loss', (t) async {
    final lines = await _run(
      t,
      // Only in the first part, after the two times it is asked to play.
      _Stage(
        t,
        drops: (i, status) => i > 4 && i < 404 && i.isOdd && i % 20 == 1,
      ),
    );
    expect(_failed(lines), containsAll(['no stuck key', 'loss']));
  });

  testWidgets('a slow page is seen', (t) async {
    final lines = await _run(
      t,
      _Stage(t, frame: const Duration(milliseconds: 60)),
    );
    expect(_failed(lines), ['key to finished frame']);
    expect(
      lines,
      contains(
        startsWith('FAIL key to finished frame · virtual keyboard, test'),
      ),
    );
    // Each key by itself, in the order played: 20 keys are two runs of ten.
    final runs = lines.where((l) => l.startsWith('RUN ')).toList();
    expect(runs, hasLength(2));
    expect(runs.last, startsWith('RUN 2 | '));
    final ends = <double>[];
    for (final run in runs) {
      final keys = run.split(' | ').skip(1);
      expect(keys, hasLength(10));
      for (final key in keys) {
        final [app, began, end] = [
          for (final t in key.split('/')) double.parse(t),
        ];
        expect(app, lessThan(end));
        expect(end - began, closeTo(60, .11));
        ends.add(end);
      }
    }
    // The verdict takes the end of the frame, not its beginning.
    expect(
      lines,
      contains(
        '| the finished frame | 20 | ${percentile(ends, .5)} | '
        '${percentile(ends, .95)} | ${percentile(ends, 1)} |',
      ),
    );
  });

  testWidgets('keys that were not followed to the screen are no pass', (
    t,
  ) async {
    final lines = await _run(t, _Stage(t, blind: true));
    expect(_failed(lines), [
      'every key was marked on the page',
      'key to finished frame',
    ]);
    expect(lines.where((l) => l.startsWith('RUN ')).join(), contains('/-/-'));
  });

  testWidgets('a machine too slow for ten keys has not measured them', (
    t,
  ) async {
    final lines = await _run(t, _Stage(t, sendUs: 12000));
    expect(
      lines,
      contains(
        'FAIL keys together: both sides of the limit were played · '
        'NOT MEASURED for 8, 10 keys',
      ),
    );
  });

  testWidgets('a second keyboard ends it before any number', (t) async {
    final stage = _Stage(t);
    stage.keyboard.start(stage);
    stage.rig.port.plug('other', 'Desk piano');
    await t.pump();
    final lines = await _run(t, stage);
    stage.keyboard.stop(stage);
    expect(lines, contains('FAIL no other keyboard connected · Desk piano'));
    expect(lines.where((l) => l.startsWith('|')), isEmpty);
  });

  testWidgets('a refused keyboard is named', (t) async {
    final lines = await _run(t, _Stage(t, refuses: true));
    expect(_failed(lines), ['keyboard found']);
    expect(lines.join(), contains('refused the virtual keyboard'));
  });

  testWidgets('a judge that hears every key as right is seen', (t) async {
    KeyRunReport kind({required KeyRunInput input}) {
      final r = judgeKeyRun(input: input);
      return KeyRunReport(
        notes: [
          for (final n in r.notes)
            KeyRunNote(
              strike: n.strike,
              midi: n.midi,
              leftHand: n.leftHand,
              startBeat: n.startBeat,
              holdBeats: n.holdBeats,
              status: input.presses.isEmpty ? n.status : KeyNoteStatus.hit,
              press: n.press,
              timingMs: n.timingMs,
              onTime: n.onTime,
              heldMs: n.heldMs,
              length: n.length == null ? null : KeyNoteLength.right,
            ),
        ],
        strikes: r.strikes,
        extra: r.extra,
        beatsPerBar: r.beatsPerBar,
        totalBeats: r.totalBeats,
      );
    }

    final lines = await _run(t, _Stage(t, judge: kind));
    expect(
      _failed(lines),
      containsAll([
        'the pedal does not count as holding the key',
        'late hand as by the rule',
        'one key of a chord left out: keys, lengths and together as played',
        'one bass let go early: keys, lengths and together as played',
      ]),
    );
  });

  testWidgets('no keyboard: one fault, no numbers', (t) async {
    final lines = await _run(t, _Stage(t, drops: (_, _) => true));
    expect(_failed(lines), ['keyboard found']);
    expect(lines.where((l) => l.startsWith('|')), isEmpty);
  });
}
