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
import 'package:ostinato/app/piano/piano_staff.dart';
import 'package:ostinato/app/piano/piano_task.dart';
import 'package:ostinato/app/piano/piano_task_screen.dart';
import 'package:ostinato/app/practice/loop/practice_judge.dart';
import 'package:ostinato/app/practice/loop/practice_marks.dart';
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

/// Numbers that can start again.
class _Restarting implements math.Random {
  var inner = math.Random(3);

  @override
  int nextInt(int max) => inner.nextInt(max);
  @override
  double nextDouble() => inner.nextDouble();
  @override
  bool nextBool() => inner.nextBool();
}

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

  // The words of the two checkpoints and of the lead sheets, counted here and
  // not with the maker's own check.
  test('the reading checkpoint has what its text names', () {
    final positions = <int>{}, beats = <int>{};
    for (var seed = 0; seed < 200; seed++) {
      final staff = _line('pno-s2-m09-11', seed).staff;
      final notes = [
        for (final bar in staff.bars)
          for (final n in bar)
            if (!n.isRest) n,
      ];
      expect(staff.bars, hasLength(8));
      expect({for (final n in notes) n.left}, hasLength(2), reason: '$seed');
      expect(notes.any((n) => n.staccato), isTrue, reason: '$seed');
      expect(notes.any((n) => n.accent), isTrue, reason: '$seed');
      final letters = {for (final n in notes) n.name[0]};
      expect(notes.any((n) => n.name.contains('♯')), isFalse);
      if (staff.fifths == 0) {
        expect(notes.any((n) => n.name.contains('♭')), isFalse);
      } else {
        expect(staff.fifths, -1, reason: 'no lesson names a sharp signature');
        expect(notes.any((n) => n.name.startsWith('B♭')), isTrue);
        expect(notes.any((n) => n.midi! % 12 == 11), isFalse);
      }
      expect(letters.length, lessThanOrEqualTo(7));
      positions.add(staff.fifths);
      beats.add(staff.beatsPerBar);
    }
    expect(positions, {0, -1});
    expect(beats, {3, 4});
  });

  test('a lead sheet: the bass is the letter, G7 goes home, V to I ends', () {
    const letter = {'C': 0, 'D': 2, 'E': 4, 'F': 5, 'G': 7, 'A': 9, 'B': 11};
    int root(String chord) => letter[chord[0]]!;
    var pickups = 0;
    for (final id in ['pno-s3-m13-11', 'pno-s3-m13-12']) {
      for (var seed = 0; seed < 200; seed++) {
        final staff = _line(id, seed).staff;
        final why = '$id, $seed: ${staff.chords}';
        final from = staff.hasPickup ? 1 : 0;
        pickups += from;
        final bars = staff.bars.sublist(from);
        final chords = staff.chords.sublist(from);
        expect(bars, hasLength(id == 'pno-s3-m13-12' ? 16 : 8), reason: why);
        for (final (i, chord) in chords.indexed) {
          final bass = bars[i].where((n) => n.left).toList();
          expect(bass, hasLength(1), reason: why);
          expect(bars[i].first, bass.single, reason: why);
          expect(
            bass.single.midi! % 12,
            letter[chord.split('/').last[0]],
            reason: '$why, bar ${i + 1}',
          );
          expect(bass.single.midi, inInclusiveRange(43, 53), reason: why);
          if (chord.endsWith('7') && !chord.contains('m')) {
            expect(
              root(chords[i + 1]),
              (root(chord) + 5) % 12,
              reason: '$why: $chord goes home',
            );
          }
        }
        expect(
          root(chords[chords.length - 2]),
          (root(chords.last) + 7) % 12,
          reason: why,
        );
        if (from == 1) {
          final first = staff.bars.first;
          expect(first.last.eighths, 2, reason: 'one beat');
          expect(first.where((n) => !n.isRest), hasLength(1), reason: why);
        }
      }
    }
    expect(pickups, greaterThan(20));
  });

  test('each staff of every bar is as long as the bar', () {
    for (final id in [..._reading, ..._checkpoints]) {
      for (var seed = 0; seed < 40; seed++) {
        final staff = _line(id, seed).staff;
        for (var bar = 0; bar < staff.bars.length; bar++) {
          for (final left in [false, true]) {
            var at = 0;
            for (final n in staff.staff(bar, left: left)) {
              expect(n.at, at, reason: '$id, $seed, bar $bar');
              at += n.note.eighths;
            }
            expect(at, staff.beatsPerBar * 2, reason: '$id, $seed, bar $bar');
          }
        }
      }
    }
  });

  testWidgets('the staff is drawn and spoken in words; a hidden hand is not', (
    t,
  ) async {
    final handle = t.ensureSemantics();
    t.view.physicalSize = const Size(420, 4000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    Future<String> spoken(PianoNotation staff, {bool hidden = false}) async {
      await t.pumpWidget(
        MaterialApp(
          theme: ostinatoTheme(),
          home: SingleChildScrollView(
            child: PianoStaff(notation: staff, leftHidden: hidden),
          ),
        ),
      );
      expect(t.takeException(), isNull);
      return [
        for (final e in t.widgetList<Semantics>(
          find.descendant(
            of: find.byType(PianoStaff),
            matching: find.byType(Semantics),
          ),
        ))
          ?e.properties.label,
      ].join(' ');
    }

    var pickup = false;
    for (final id in [..._reading, ..._checkpoints]) {
      for (var seed = 0; seed < 8; seed++) {
        final staff = _line(id, seed).staff;
        final label = await spoken(staff);
        final all = [for (final bar in staff.bars) ...bar];
        expect(label, isNot(matches('[–·>]')), reason: label);
        expect(label.contains('rest'), all.any((n) => n.isRest));
        expect(label.contains('staccato'), all.any((n) => n.staccato));
        expect(label.contains('accent'), all.any((n) => n.accent));
        expect(label.contains('beats: 2'), all.any((n) => n.eighths == 4));
        expect(label.contains('Pickup'), staff.hasPickup);
        final bars = staff.bars.length - (staff.hasPickup ? 1 : 0);
        expect(label, contains('Bar $bars.'));
        expect(label, isNot(contains('Bar ${bars + 1}.')));
        pickup |= staff.hasPickup;
        if (staff.chords.isNotEmpty) {
          final question = await spoken(staff, hidden: true);
          expect(label, contains('Left hand'));
          expect(question, isNot(contains('Left hand')));
          expect(question, contains(staff.chords.last));
          expect(find.byKey(const Key('piano-staff-left-0')), findsNothing);
        }
      }
    }
    expect(pickup, isTrue);
    handle.dispose();
  });

  testWidgets('the same line is never given twice in a row', (t) async {
    final random = _Restarting();
    final lines = <String>[];
    late PianoReading page;
    await t.pumpWidget(
      MaterialApp(
        home: PianoReadingScreen(
          lesson: pianoLesson('pno-s1-m04-09'),
          random: random,
          page: (key, task, reading) {
            page = reading;
            lines.add(task.lesson.practice.sequence!);
            return PianoRig(
              task.lesson,
              keyboard: false,
              task: task,
              reading: reading,
              key: key,
            ).screen;
          },
        ),
      ),
    );
    random.inner = math.Random(3);
    page.onNext(played: false, input: null, bpm: 60);
    await t.pump();
    expect(lines.toSet(), hasLength(2));
    await t.pumpWidget(const SizedBox());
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

    Future<void> playThrough({bool silent = false}) async {
      final rig = rigs.values.last;
      if (silent) {
        rig.answers.addAll([
          for (var i = 0; i < 40; i++)
            const NoteJudgement(PracticeMark.couldNotHear),
        ]);
      }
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
    expect(
      t.widget<ChoiceChip>(_key('piano-tempo-60')).selected,
      isTrue,
      reason: 'a line is read at the tempo the lesson names',
    );
    expect(_key('piano-listen'), findsNothing, reason: 'not before the try');
    expect(_key('piano-next-line'), findsNothing);
    await tap('piano-start');
    await tap('piano-stop');
    expect(find.text(PianoCopy.readingNotCounted.$1), findsOneWidget);
    await tap('piano-next-line');
    expect(place(), first, reason: 'a new line, the same number');
    expect(line(1), isNot(line(0)));

    await playThrough(silent: true);
    expect(_key('piano-result'), findsOneWidget);
    expect(find.text(PianoCopy.readingNotCounted.$1), findsOneWidget);
    await tap('piano-next-line');
    expect(place(), first, reason: 'nothing heard is no line read');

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
    expect(rigs, hasLength(5));
    for (final rig in rigs.values) {
      rig.phone.keyboard.dispose();
    }
  });
}
