// O2-164: which lines of the piano course the microphone may be asked for. The
// microphone does not tell two keys apart (O2-163: 1 to 4 of 303 pairs), so no
// path may lead keys that sound together to it.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/ostinato_release_policy.dart';
import 'package:ostinato/app/piano/piano_task.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/tuner/tunings.dart' show midiNoteName;
import 'package:ostinato/src/rust/api.dart';
import 'package:ostinato/src/rust/frb_generated.dart';

import 'support/piano_rig.dart';

SingleKeyLine? _single(V1Lesson lesson) {
  final task = PianoTask.of(lesson)!;
  return SingleKeyLine.of(task, task.schedule(judgeKeyRun));
}

void main() {
  setUpAll(loadHostKeyJudge);
  tearDownAll(RustLib.dispose);

  final course = [
    for (final f in Directory('content/v1/pno').listSync())
      if (f is File && f.path.endsWith('.json'))
        V1Lesson.fromJson(jsonDecode(f.readAsStringSync())),
  ]..sort((a, b) => a.id.compareTo(b.id));

  test('every written line of the course is read by the judge', () {
    expect(course, hasLength(160));
    final tasks = [for (final l in course) ?PianoTask.of(l)];
    expect(tasks, hasLength(136));
    for (final task in tasks) {
      final line = task.schedule(judgeKeyRun);
      expect(line.notes, isNotEmpty, reason: task.lesson.id);
      expect(pianoLineSound(line, 60).sound.notes, isNotEmpty);
    }
  });

  test('no lesson with keys that sound together reaches the microphone', () {
    var microphone = 0, together = 0;
    for (final lesson in course) {
      final task = PianoTask.of(lesson);
      if (task == null) continue;
      final line = task.schedule(judgeKeyRun);
      // Counted here on its own: any two notes whose times overlap.
      var overlap = false;
      for (final (i, a) in line.notes.indexed) {
        for (final b in line.notes.skip(i + 1)) {
          if (a.startBeat < b.startBeat + b.holdBeats - 1e-6 &&
              b.startBeat < a.startBeat + a.holdBeats - 1e-6) {
            overlap = true;
          }
        }
      }
      final single = SingleKeyLine.of(task, line);
      if (overlap) {
        together++;
        expect(single, isNull, reason: lesson.id);
      }
      if (single == null) continue;
      microphone++;
      // One event, one key: the order and the keys of the keyboard line.
      expect(
        [for (final e in single.score.events) e.midi],
        [for (final n in line.notes) n.midi],
        reason: lesson.id,
      );
    }
    // Counted over the whole course; a new lesson changes it on purpose.
    // O2-166 wrote the line of pno-s3-m11-11: 33 + 1.
    expect(together, 34);
    expect(microphone, greaterThan(20));
  });

  test('a chord, two hands, a held key or the pedal: no microphone', () {
    expect(
      _single(pianoLessonWith(right: 'C4 D4 E4', sequence: 'C4 D4 E4')),
      isNotNull,
    );
    for (final (why, lesson) in [
      ('chord', pianoLessonWith(right: 'C4/E4:h', sequence: 'C4/E4:h')),
      (
        'a chord the ear is told to ignore',
        pianoLessonWith(right: 'C4/E4:h', sequence: 'C4:h'),
      ),
      (
        'two hands',
        pianoLessonWith(right: 'C4 D4', left: 'C3 D3', sequence: 'C4 D4'),
      ),
      (
        'a bass held under a melody',
        pianoLessonWith(
          right: 'C4 D4 E4 F4',
          left: 'C3:w',
          sequence: 'C4 D4 E4 F4',
        ),
      ),
      (
        'another line for the ear than for the keys',
        pianoLessonWith(right: 'C4 D4 E4', sequence: 'C4 D4 F4'),
      ),
      (
        'fewer notes for the ear than for the keys',
        pianoLessonWith(right: 'C4 D4 E4', sequence: 'C4 D4'),
      ),
      (
        'a lesson for the keyboard only',
        pianoLessonWith(
          right: 'C4 D4',
          sequence: 'C4 D4',
          steps: const ['A6p'],
        ),
      ),
    ]) {
      expect(_single(lesson), isNull, reason: why);
    }
  });

  test('the notes are named as the lesson writes them', () {
    List<String> names(V1Lesson lesson) {
      final task = PianoTask.of(lesson)!;
      return task.names(task.schedule(judgeKeyRun));
    }

    expect(names(pianoLesson('pno-s1-m01-07')), [
      'C♯4',
      'E♭4',
      'F♯4',
      'A♭4',
      'B♭4',
    ]);
    expect(
      names(pianoLessonWith(right: '4/4: C4 C#4 D4 Db4 | ×2', sequence: 'C4')),
      ['C4', 'C♯4', 'D4', 'D♭4', 'C4', 'D♭4', 'D4', 'D♭4'],
    );
    // Every key of the course: the name is the key.
    for (final lesson in course) {
      final task = PianoTask.of(lesson);
      if (task == null) continue;
      final line = task.schedule(judgeKeyRun);
      for (final (i, name) in task.names(line).indexed) {
        final midi = line.notes[i].midi;
        expect(
          {
                midiNoteName(midi),
                midiNoteName(midi, flats: true),
              }.contains(name) ||
              // E♯, C♭ and the like.
              RegExp('^([EB]♯|[CF]♭)').hasMatch(name),
          isTrue,
          reason: '${lesson.id} $name $midi',
        );
      }
    }
  });

  test('a bar shows keys together, lengths and rests', () {
    final task = PianoTask.of(
      pianoLessonWith(
        right: '4/4: C4/E4:h D4:e E4:e qr | F4:w',
        left: '4/4: C3:h. qr | wr',
        sequence: 'C4/E4:h D4:e E4:e F4:w',
      ),
    )!;
    final line = task.schedule(judgeKeyRun);
    final names = task.names(line);
    List<String> of(int bar, bool left) => [
      for (final s in pianoSteps(line, bar, left: left))
        '${s.notes.map((i) => names[i]).join('+')}:${beatsText(s.beats)}',
    ];
    expect(of(0, false), ['C4+E4:2', 'D4:½', 'E4:½', ':1']);
    expect(of(0, true), ['C3:3', ':1']);
    expect(of(1, false), ['F4:4']);
    expect(of(1, true), [':4']);
    expect(
      [
        for (final b in [.25, .75, 1.5, 1 / 3, 2 / 3, 4, .4]) beatsText(b + .0),
      ],
      ['¼', '¾', '1½', '⅓', '⅔', '4', '0.40'],
    );
    // Over the course a hand is never busier than the bar is long.
    for (final lesson in course) {
      final task = PianoTask.of(lesson);
      if (task == null) continue;
      final line = task.schedule(judgeKeyRun);
      final shown = <int>[];
      for (var bar = 0; bar < barCountOf(line); bar++) {
        for (final left in [false, true]) {
          for (final s in pianoSteps(line, bar, left: left)) {
            expect(s.beats, greaterThan(0), reason: lesson.id);
            shown.addAll(s.notes);
          }
        }
      }
      expect(shown.toSet(), hasLength(line.notes.length), reason: lesson.id);
      expect(shown, hasLength(line.notes.length), reason: lesson.id);
    }
  });

  test('piano is closed, and one switch cannot open it alone', () {
    expect(ostinatoOpenInstruments.contains('piano'), ostinatoPianoAvailable);
    // Its pages stay in the builds that test them.
    expect(ostinatoPianoInBuild, isTrue);
  });

  test('every way into the piano pages asks the switch first', () {
    final way = RegExp(
      r'\b(PianoTaskScreen|PianoReadingLines|makePianoLine)\(',
    );
    final method = RegExp(r'^  (?:void|Future<\S+) \w+\(', multiLine: true);
    // A list, not a set: also a second way in the same file has to be read by
    // somebody and written down here.
    final ways = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      // The pages themselves are only reached through the ways found here.
      if (f.path.startsWith('lib/app/piano/')) continue;
      final code = f.readAsStringSync();
      for (final m in way.allMatches(code)) {
        final before = code.substring(0, m.start);
        final name = '${f.path} ${m[1]}';
        ways.add(name);
        expect(
          before.substring(method.allMatches(before).last.start),
          contains('if (!ostinatoPianoInBuild) return'),
          reason: name,
        );
      }
    }
    expect(ways..sort(), [
      'lib/app/practice/loop/v1_lesson_reader_screen.dart PianoReadingLines',
      'lib/app/practice/loop/v1_lesson_reader_screen.dart PianoTaskScreen',
      'lib/app/test_flow/test_flow_screen.dart PianoTaskScreen',
      'lib/app/test_flow/test_flow_screen.dart makePianoLine',
    ]);
  });

  test('the page says "synthesizer" while it plays the synthesizer', () {
    for (final lesson in course) {
      final task = PianoTask.of(lesson);
      if (task == null) continue;
      expect(task.sound, PianoSound.synthesized, reason: lesson.id);
    }
    // Whoever brings recordings changes the sound and the label together.
    final page = File(
      'lib/app/piano/piano_task_screen.dart',
    ).readAsStringSync();
    expect('playClip('.allMatches(page), hasLength(1));
    expect(page, contains('() => renderDrillSound(sound,'));
  });

  test('no other door leads a piano lesson to the microphone', () {
    // The practice loop runs measured lessons; the piano has none there.
    for (final l in V1CourseCatalog(course, course: 'pno').lessons) {
      expect(
        l.availability,
        isNot(V1LessonAvailability.measured),
        reason: l.id,
      );
    }
    // In the piano's own code the only session with a microphone judge is made
    // from a SingleKeyLine, and only `SingleKeyLine.of` makes one.
    final code = {
      for (final f in Directory('lib/app').listSync(recursive: true))
        if (f is File && f.path.endsWith('.dart')) f.path: f.readAsStringSync(),
    };
    expect(
      [
        for (final e in code.entries)
          for (final _ in 'SingleKeyLine._('.allMatches(e.value)) e.key,
      ],
      ['lib/app/piano/piano_task.dart', 'lib/app/piano/piano_task.dart'],
      reason: 'the constructor and its one use',
    );
    final sessions = [
      for (final e in code.entries)
        if (e.key.startsWith('lib/app/piano/'))
          for (final m in RegExp(
            // The class itself, not the type of a field or a function.
            r'PracticeSessionController\((?!\s*SingleKeyLine)[^;]*',
          ).allMatches(e.value))
            m[0]!,
    ];
    expect(sessions, hasLength(1));
    expect(sessions.single, contains('score: line.score'));
  });
}
