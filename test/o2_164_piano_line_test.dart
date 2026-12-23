// O2-164: which lines of the piano course the microphone may be asked for. The
// microphone does not tell two keys apart (O2-163: 1 to 4 of 303 pairs), so no
// path may lead keys that sound together to it.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/piano/piano_task.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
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
    expect(tasks, hasLength(135));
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
    expect(together, greaterThan(40));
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
    expect(
      [
        for (final e in code.entries)
          if (e.key.startsWith('lib/app/piano/'))
            for (final m in RegExp(
              r'PracticeSessionController\(\s*score: ([\w.]+)',
            ).allMatches(e.value))
              m[1],
      ],
      ['line.score'],
    );
  });
}
