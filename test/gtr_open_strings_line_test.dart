// OS-42: "One clear sound" has a written line, so the app hears it. The line
// is the task as written (12 open strings in mixed order, each one twice), and
// the real judge hears it on synthetic strings (no recording of these takes).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/practice/loop/practice_judge.dart';
import 'package:ostinato/app/practice/loop/practice_marks.dart';
import 'package:ostinato/app/practice/loop/v1_practice_catalog.dart';

import 'practice_judge_test.dart' show request, take;

const _openStrings = [40, 45, 50, 55, 59, 64]; // E2 A2 D3 G3 B3 E4

void main() {
  final lesson = V1Lesson.fromJson(
    jsonDecode(File('content/v1/gtr/gtr-s1-m01-06.json').readAsStringSync()),
  );
  final notes = [
    for (final e in V1PracticeCatalog.scoreOf(lesson)!.events) e.midi!,
  ];

  test('the line is each open string twice, never the same one in a row', () {
    expect(V1PracticeCatalog.isPracticable(lesson), isTrue);
    expect(notes, hasLength(12));
    for (final midi in _openStrings) {
      expect(notes.where((n) => n == midi), hasLength(2), reason: '$midi');
    }
    for (var i = 1; i < notes.length; i++) {
      expect(notes[i], isNot(notes[i - 1]), reason: 'note ${i + 1}');
    }
  });

  test('each note of the line is heard; another open string is not it', () {
    for (final midi in notes) {
      final heard = judgeNote(request(take(midi: midi), midi: midi));
      expect(heard.mark, PracticeMark.correct, reason: '$midi');
    }
    for (final midi in _openStrings) {
      final other = midi == 64
          ? 59
          : _openStrings[_openStrings.indexOf(midi) + 1];
      final heard = judgeNote(request(take(midi: other), midi: midi));
      expect(heard.mark, isNot(PracticeMark.correct), reason: '$midi/$other');
    }
  });
}
