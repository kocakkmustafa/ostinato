// O2-095: the page asks for several rounds with a rest or a breath between
// them; the line to sing has to hold them all, each with silence after it.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';

void main() {
  for (final (id, rounds, notes) in [
    ('voc-s3-m10-03', 3, 5),
    ('voc-s3-m10-04', 3, 5),
    ('voc-s3-m11-05', 4, 5),
    ('voc-s3-m11-06', 4, 4),
    ('voc-s3-m11-07', 4, 3),
  ]) {
    test('$id: $rounds rounds with a rest after each', () {
      final lesson = V1Lesson.decode(
        File('content/v1/voc/$id.json').readAsBytesSync(),
      );
      final score = PracticeScore.parse(lesson.practice.sequence!);
      expect(score.events.length, notes * rounds);
      for (var r = 0; r < rounds; r++) {
        final last = score.events[(r + 1) * notes - 1];
        final next = r + 1 < rounds
            ? score.events[(r + 1) * notes].startBeat
            : score.totalBeats;
        expect(
          next - last.startBeat - last.durationBeats,
          greaterThanOrEqualTo(2),
        );
      }
    });
  }
}
