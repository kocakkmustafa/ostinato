// O2-166: the nine lessons that promise a new line at every try. Many made
// lines of each are held against the lesson's own words and against the real
// judge; the page gives them one after another.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/audio/mic_permission_gate.dart';
import 'package:ostinato/app/design/ostinato_theme.dart';
import 'package:ostinato/app/piano/piano_copy.dart';
import 'package:ostinato/app/piano/piano_line_maker.dart';
import 'package:ostinato/app/piano/piano_notation.dart';
import 'package:ostinato/app/piano/piano_reading_screen.dart';
import 'package:ostinato/app/piano/piano_task.dart';
import 'package:ostinato/src/rust/api.dart';
import 'package:ostinato/src/rust/frb_generated.dart';
import 'package:permission_handler/permission_handler.dart';

import 'support/localized_widget_ready.dart';
import 'support/piano_rig.dart';

const _reading = [
  'pno-s1-m04-09',
  'pno-s2-m09-03',
  'pno-s2-m09-04',
  'pno-s2-m09-05',
  'pno-s2-m09-08',
  'pno-s2-m09-09',
  'pno-s3-m13-11',
];
const _checkpoints = ['pno-s2-m09-11', 'pno-s3-m13-12'];

/// The five keys under a hand that starts on [low].
Set<int> _five(int low) => {
  for (final s in const [0, 2, 4, 5, 7]) low + s,
};
final _c = _five(48).union(_five(60));
final _g = _five(43).union(_five(67));

typedef _Line = ({PianoTask task, PianoNotation staff, KeyRunReport written});

_Line _line(String id, int seed) {
  final lesson = pianoLesson(id);
  final section = lesson.practice.sections.firstOrNull;
  final spec = lesson.practice.line ?? section!.line!;
  final made = makePianoLine(spec, math.Random(seed));
  final task = PianoTask.of(
    section == null
        ? lesson.forMadeLine(hands: made.hands, sequence: made.sequence)
        : lesson.forKeys(section, hands: made.hands, sequence: made.sequence),
    notation: made.notation,
  )!;
  return (
    task: task,
    staff: made.notation!,
    written: task.schedule(judgeKeyRun),
  );
}

KeyRunReport _play(PianoTask task, List<KeyRunPress> presses) => judgeKeyRun(
  input: KeyRunInput(
    right: task.hands.right,
    left: task.hands.left,
    presses: presses,
    bpm: 60,
    startMs: 0,
    level: task.lesson.level,
    calibrated: true,
  ),
);

Finder _key(String name) => find.byKey(Key(name));

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 12; i++) {
    await t.pump(const Duration(milliseconds: 1));
  }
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

  for (final id in [..._reading, ..._checkpoints]) {
    test('$id: the staff shows what the judge asks, one key at a time', () {
      final seen = <String>{};
      for (var seed = 0; seed < 60; seed++) {
        final (:task, :staff, :written) = _line(id, seed);
        final why = '$id, $seed: ${task.hands.right} / ${task.hands.left}';
        seen.add(task.lesson.practice.sequence!);
        expect(staff.beatsPerBar, written.beatsPerBar, reason: why);
        final shown = <(int, bool, double)>[];
        var at = 0.0;
        for (final bar in staff.bars) {
          for (final n in bar) {
            if (!n.isRest) shown.add((n.midi!, n.left, at));
            at += n.eighths / 2;
          }
        }
        expect(at, written.totalBeats, reason: why);
        final asked = [
          for (final n in written.notes) (n.midi, n.leftHand, n.startBeat),
        ]..sort((a, b) => a.$3.compareTo(b.$3));
        expect(shown, asked, reason: why);
        expect(asked.map((n) => n.$3).toSet(), hasLength(asked.length));
        expect(SingleKeyLine.of(task, written), isNotNull, reason: why);
      }
      expect(seen.length, greaterThan(50), reason: 'new at every try');
    });
  }

  test('the lines keep to the places, bars and values of their lessons', () {
    for (var seed = 0; seed < 60; seed++) {
      List<MadeNote> all(String id) => [
        for (final bar in _line(id, seed).staff.bars) ...bar,
      ];
      Set<int> keys(String id) => {for (final n in all(id)) ?n.midi};
      Set<int> values(String id) => {for (final n in all(id)) n.eighths};
      expect(_c, containsAll(keys('pno-s1-m04-09')));
      expect(const {2, 4, 8}, containsAll(values('pno-s1-m04-09')));
      expect(_c, containsAll(keys('pno-s2-m09-03')));
      expect(const {1, 2, 4, 6}, containsAll(values('pno-s2-m09-03')));
      expect(_g, containsAll(keys('pno-s2-m09-04')));
      expect(_c, containsAll(keys('pno-s2-m09-05')));
      expect({
        for (final n in all('pno-s2-m09-05').where((n) => !n.isRest)) n.left,
      }, hasLength(2));
      final three = _line('pno-s2-m09-08', seed);
      expect(three.staff.beatsPerBar, 3);
      expect(
        keys('pno-s2-m09-08').difference(_c).isEmpty ||
            keys('pno-s2-m09-08').difference(_g).isEmpty,
        isTrue,
      );
      final f = _line('pno-s2-m09-09', seed).staff;
      expect(f.fifths, -1);
      expect(keys('pno-s2-m09-09').any((k) => k % 12 == 10), isTrue);
      expect(keys('pno-s2-m09-09').any((k) => k % 12 == 11), isFalse);
      for (final id in _reading) {
        final lesson = pianoLesson(id);
        expect(
          _line(id, seed).staff.bars,
          hasLength(lesson.practice.line!.bars),
          reason: id,
        );
      }
      final sheet = _line('pno-s3-m13-11', seed).staff;
      expect(sheet.chords, hasLength(sheet.bars.length));
      for (final bar in sheet.bars) {
        expect(bar.first.left, isTrue, reason: 'the bass comes on beat 1');
      }
    }
  });

  test('played as written every line is right, a wrong key is not', () {
    for (final id in [..._reading, ..._checkpoints]) {
      for (var seed = 0; seed < 10; seed++) {
        final (:task, staff: _, :written) = _line(id, seed);
        List<KeyRunPress> presses({int wrong = -1}) => [
          for (final (i, n) in written.notes.indexed)
            KeyRunPress(
              midi: n.midi + (i == wrong ? 1 : 0),
              downMs: n.startBeat * 1000,
              upMs: (n.startBeat + n.holdBeats) * 1000,
            ),
        ];
        final right = _play(task, presses());
        expect(
          right.notes.every((n) => n.status == KeyNoteStatus.hit),
          isTrue,
          reason: '$id, $seed',
        );
        expect(right.extra, isEmpty);
        expect(right.notes.every((n) => n.onTime ?? true), isTrue);
        final wrong = _play(task, presses(wrong: 2));
        expect(wrong.notes[2].status, isNot(KeyNoteStatus.hit));
      }
    }
  });

  testWidgets('one line after another; a stopped try does not count', (
    t,
  ) async {
    t.view.physicalSize = const Size(420, 4000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final lesson = pianoLesson('pno-s1-m04-09');
    final rigs = <Key, PianoRig>{};
    await t.pumpWidget(
      MaterialApp(
        theme: ostinatoTheme(),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) => PianoReadingScreen(
                  lesson: lesson,
                  random: math.Random(1),
                  page: (key, task, reading) => (rigs[key] ??= PianoRig(
                    task.lesson,
                    keyboard: false,
                    task: task,
                    reading: reading,
                    key: key,
                  )).screen,
                ),
              ),
            ),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await _settle(t);
    await t.tap(find.text('go'));
    await _settle(t);
    await t.pump(const Duration(seconds: 1));

    String place() => t.widget<Text>(_key('piano-line-of')).data!;
    String line(int i) =>
        rigs.values.elementAt(i).task.lesson.practice.sequence!;
    Future<void> tap(String key) async {
      await t.tap(_key(key));
      await _settle(t);
    }

    Future<void> playThrough() async {
      final rig = rigs.values.last;
      await tap('piano-start');
      rig.phone.channel.pushRouteChange('ios:BuiltInMic');
      rig.listenTo(100000);
      await _settle(t);
      rig.phone.channel.pushMetronomeAnchor(PianoRig.anchorUs);
      await _settle(t);
      for (var us = 200000; us < rig.beatAt(19); us += 100000) {
        rig.listenTo(us);
        await t.pump(const Duration(milliseconds: 1));
        await t.pump(const Duration(milliseconds: 1));
      }
      await _settle(t);
    }

    final first = place();
    expect(first, contains('1'));
    expect(first, contains('3'));
    expect(_key('piano-staff'), findsOneWidget);
    expect(_key('piano-listen'), findsNothing, reason: 'not before the try');
    expect(_key('piano-next-line'), findsNothing);
    await tap('piano-start');
    await tap('piano-stop');
    expect(find.text(PianoCopy.readingNotCounted.$1), findsOneWidget);
    await tap('piano-next-line');
    expect(place(), first, reason: 'a new line, the same number');
    expect(line(1), isNot(line(0)));

    for (var n = 2; n <= 3; n++) {
      await playThrough();
      expect(_key('piano-result'), findsOneWidget);
      expect(_key('piano-test-verdict'), findsNothing, reason: 'no verdict');
      expect(_key('piano-listen'), findsOneWidget);
      await tap('piano-next-line');
      expect(place(), contains('$n'));
      expect(rigs.values.last.reading!.input, PianoInput.microphone);
    }
    await playThrough();
    await tap('piano-next-line');
    await t.pump(const Duration(seconds: 1));
    await _settle(t);
    expect(find.text('go'), findsOneWidget, reason: 'back in the lesson');
    expect(rigs, hasLength(4));
    for (final rig in rigs.values) {
      rig.phone.keyboard.dispose();
    }
  });
}
