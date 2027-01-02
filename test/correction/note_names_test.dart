import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/correction/correction_advice.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/practice/loop/practice_marks.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';
import 'package:ostinato/app/practice/loop/v1_practice_catalog.dart';

import 'take_builder.dart';

/// The advice for a take of [score] where only note [at] differed.
CorrectionAdvice adviceAt(PracticeScore score, int at, {int? played}) {
  final summary = take(
    [
      for (var i = 0; i < score.events.length; i++)
        i == at ? PracticeMark.differentNote : PracticeMark.correct,
    ],
    score: score,
    played: {at: ?played},
  );
  return adviceFor(summary, score: score, lesson: lesson, freeTempo: false)!;
}

String spelled(String pitchName) => pitchName
    .replaceFirst(RegExp(r'\d$'), '')
    .replaceAll('#', '♯')
    .replaceAll(RegExp(r'(?<=[A-G])b'), '♭');

void main() {
  test('flats and sharps are named as the lesson writes them', () {
    final score = PracticeScore.parse('Bb2 Eb3 Db4 F#3 C#4 G2 A2 E2');
    for (final (at, name) in [
      (0, 'B♭'),
      (1, 'E♭'),
      (2, 'D♭'),
      (3, 'F♯'),
      (4, 'C♯'),
    ]) {
      expect(adviceAt(score, at).values['expected'], name);
    }
  });

  test('a heard note follows the spelling of the line', () {
    final flat = PracticeScore.parse('Bb2 Eb3 G2 G2 G2 G2 G2 G2');
    // In the line, not in the line, and in a line without flats.
    expect(adviceAt(flat, 2, played: 46).values['heard'], 'B♭');
    expect(adviceAt(flat, 2, played: 44).values['heard'], 'A♭');
    final sharp = PracticeScore.parse('F#2 G2 G2 G2 G2 G2 G2 G2');
    expect(adviceAt(sharp, 1, played: 44).values['heard'], 'G♯');
  });

  // The courses the measured loop serves; ear lessons are clapped.
  for (final course in ['gtr', 'ear']) {
    test('every written note of $course keeps its name', () {
      final seen = <String>{};
      for (final file in Directory('content/v1/$course').listSync()) {
        if (file is! File || !file.path.endsWith('.json')) continue;
        final score = V1PracticeCatalog.scoreOf(
          V1Lesson.fromJson(
            jsonDecode(file.readAsStringSync()) as Map<String, dynamic>,
          ),
        );
        if (score == null || !score.hasPitches) continue;
        final names = <String>{};
        for (final event in score.events) {
          if (event.pitchName == null || !names.add(event.pitchName!)) {
            continue;
          }
          expect(
            adviceAt(score, event.index).values['expected'],
            spelled(event.pitchName!),
            reason: '${file.path} ${event.pitchName}',
          );
          seen.add(spelled(event.pitchName!));
        }
      }
      if (course == 'gtr') expect(seen, containsAll(['B♭', 'E♭', 'F♯']));
    });
  }
}
