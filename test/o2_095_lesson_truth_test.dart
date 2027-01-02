// O2-095: a lesson the app does not measure must not say it does, and the
// ways back that a checkpoint names (O2-096) lead to real lessons.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_practice_catalog.dart';

Map<String, dynamic> _raw(String id) =>
    jsonDecode(
          File('content/v1/${id.split('-').first}/$id.json').readAsStringSync(),
        )
        as Map<String, dynamic>;

V1CourseCatalog _course(String course) => V1CourseCatalog([
  for (final f in Directory('content/v1/$course').listSync())
    if (f is File && f.path.endsWith('.json'))
      V1Lesson.fromJson(jsonDecode(f.readAsStringSync())),
], course: course);

/// "the app hears/measures/checks you" in the two source languages.
final _claims = [
  RegExp(
    r'\b(the )?(app|microphone|phone|we) (also )?'
    r'(hears?|listens?|measures?|checks?|judges?|grades?|scores?|marks?|counts?)\b',
    caseSensitive: false,
  ),
  RegExp(
    r'(uygulama|mikrofon|telefon)[^.;:]{0,40}'
    r'(duyar|dinler|ölçer|denetler|puanlar|değerlendirir|işaretler|sayar)\b',
    caseSensitive: false,
  ),
];

void main() {
  test('unmeasured lessons never say the app hears or measures the play', () {
    final bad = <String>[];
    // The voice screen does compare notes; what its lessons may claim is held
    // by `voice_claims_test.dart`.
    for (final course in ['gtr', 'ear']) {
      for (final l in _course(course).lessons) {
        if (const {
          V1LessonAvailability.measured,
          V1LessonAvailability.tuner,
        }.contains(l.availability)) {
          continue;
        }
        // A drill is answered on screen and a clapped part is measured: only
        // the lessons with neither make no claim at all.
        if (l.hasTestFlow || l.drillReady) continue;
        final raw = _raw(l.id);
        final practice = raw['practice'] as Map<String, dynamic>;
        void walk(Object? v) {
          if (v is Map) {
            for (final e in ['en', 'tr']) {
              final s = v[e];
              if (s is! String) continue;
              for (final r in _claims) {
                if (r.hasMatch(s)) bad.add('${l.id} $e: $s');
              }
            }
            v.values.forEach(walk);
          } else if (v is List) {
            v.forEach(walk);
          }
        }

        for (final shown in [
          raw['title'],
          raw['goal'],
          raw['explanation'],
          raw['selfCheck'],
          raw['safety'],
          practice['task'],
        ]) {
          walk(shown);
        }
      }
    }
    expect(bad, isEmpty, reason: bad.join('\n'));
  });

  test('every way back names lessons of the course', () {
    var lists = 0;
    for (final course in ['gtr', 'ear', 'voc', 'pno']) {
      final catalog = _course(course);
      for (final l in catalog.lessons) {
        final practice = l.lesson.practice;
        for (final ids in [
          practice.goBack,
          for (final s in practice.sections) s.goBack,
        ]) {
          if (ids.isEmpty) continue;
          lists++;
          expect(ids.length, lessThanOrEqualTo(6), reason: l.id);
          expect(ids.toSet(), hasLength(ids.length), reason: l.id);
          for (final id in ids) {
            expect(catalog.lesson(id), isNotNull, reason: '${l.id} → $id');
            // Never a lesson of a later module than the checkpoint itself.
            expect(
              V1CourseCatalog.unitIdOf(id).compareTo(l.unitId),
              lessThanOrEqualTo(l.id.contains('-test') ? 1 : 0),
              reason: '${l.id} → $id',
            );
            expect(
              l.lesson.level,
              greaterThanOrEqualTo(catalog.lesson(id)!.lesson.level),
            );
          }
        }
      }
    }
    expect(lists, greaterThan(35));
  });

  test('every part of a test in parts names its way back', () {
    for (final id in ['ear-s1-test', 'ear-s2-m08-06', 'ear-s2-test']) {
      for (final s in V1Lesson.fromJson(_raw(id)).practice.sections) {
        expect(s.goBack, isNotEmpty, reason: '$id ${s.title.en}');
      }
    }
  });

  test('a way back is refused when it is not a lesson of the course', () {
    for (final bad in <Object>[
      'gtr-s1-m02-02',
      <Object>[],
      ['nowhere'],
      ['ear-s1-m01-01'],
      ['gtr-s1-m03-10'],
      [4],
    ]) {
      final body = _raw('gtr-s1-m03-10');
      (body['practice'] as Map<String, dynamic>)['goBack'] = bad;
      expect(
        () => V1Lesson.fromJson(body),
        throwsFormatException,
        reason: '$bad',
      );
    }
  });

  test(
    'the sound example of a power chord lesson plays the notes it names',
    () {
      // `E5 E5 E5 E5` was read as the single high note E5, not as the chord.
      const midi = {
        'gtr-s3-m10-01': [40, 47, 40, 47, 43, 50, 43, 50, 45, 52, 45, 52],
        'gtr-s3-m10-02': [45, 52, 45, 52, 48, 55, 48, 55, 50, 57, 50, 57],
        'gtr-s3-m10-07': [40, 47, 52, 45, 52, 57, 50, 57, 62],
      };
      for (final e in midi.entries) {
        final l = V1Lesson.fromJson(_raw(e.key));
        final events = V1PracticeCatalog.scoreOf(l)!.events;
        expect(events.map((n) => n.midi), e.value, reason: e.key);
        // Every bar starts on the root that the lesson names first.
        expect(events.where((n) => n.startBeat % 4 == 0).length, 3);
      }
    },
  );
}
