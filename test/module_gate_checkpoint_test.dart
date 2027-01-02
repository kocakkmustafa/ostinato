// Guard: a module opens on its checkpoint (contract
// 00-ders-format-sozlesmesi §6.4, §9.1). The next unit opens when the previous
// unit's gate clears, and the gate is the unit's last lesson that is not
// drill-only. A measured (`M`) lesson appended after the checkpoint (`M!`)
// silently becomes the gate; this test makes that loud for every open course.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';

List<Map<String, Object?>> _bundledJson(String course) => [
  for (final f in Directory('content/v1/$course').listSync())
    if (f is File && f.path.endsWith('.json'))
      jsonDecode(f.readAsStringSync()) as Map<String, Object?>,
];

V1CourseCatalog _catalog(String course, List<Map<String, Object?>> json) =>
    V1CourseCatalog([
      for (final j in json) V1Lesson.fromJson(j),
    ], course: course);

/// Today's known exceptions: gates that are not an `M!` lesson. Each needs a
/// one-line reason. An entry that is no longer a required gate goes red.
const Map<String, String> _allowedNonCheckpointGates = {
  // Module 1 has no closing checkpoint: its only M! lesson is 04, in the
  // middle of the module, and the last measured lesson (08) gates.
  'gtr-s1-m01-08': 'guitar module 1 has no closing M! checkpoint',
};

const Map<String, Map<String, String>> _allowedByCourse = {
  'gtr': _allowedNonCheckpointGates,
  'ear': {
    // Ear modules with no M! lesson at all: the last measured lesson gates.
    'ear-s1-m04-08': 'ear module 1.4 has no M! lesson',
    'ear-s2-m05-06': 'ear module 2.5 has no M! lesson',
    'ear-s2-m07-05': 'ear module 2.7 has no M! lesson',
  },
  'voc': {
    // Its only M! lesson (08, the microphone check) comes before the warm-up.
    'voc-s1-m01-09': 'voice module 1 closes on the warm-up',
  },
  'pno': {
    // Its only M! lesson (06) comes before the hand-relaxing one, a self-check.
    'pno-s1-m01-08': 'piano module 1 closes on loose fingers',
    // The app cannot see or hear the foot: `M` for the notes, `Ö` for the pedal.
    'pno-s3-m12-07': 'the pedal checkpoint is partly a self-check',
  },
};

/// One line per violation; empty when the catalog is fine.
List<String> _violations(V1CourseCatalog catalog, Map<String, String> allowed) {
  final out = <String>[];
  for (final level in catalog.levels) {
    for (final unit in level.units) {
      for (final id in unit.requiredGateIds) {
        final lesson = catalog.lesson(id);
        if (lesson == null) {
          out.add(
            '${unit.id} requires $id, which is not in the catalog: fix the '
            'lesson id in the content or the prerequisites.',
          );
        } else if (!lesson.lesson.practice.measurement.contains('M!') &&
            !allowed.containsKey(id)) {
          out.add(
            '${unit.id} opens on $id, which is not an M! checkpoint '
            '(contract §6.4): a lesson appended after a module\'s checkpoint '
            'took the gate; give the next unit\'s first lesson explicit '
            '`prerequisites` with the checkpoint id (as gtr-s4-m19b-01 does).',
          );
        }
      }
    }
  }
  return out;
}

Set<String> _requiredGates(V1CourseCatalog catalog) => {
  for (final level in catalog.levels)
    for (final unit in level.units) ...unit.requiredGateIds,
};

void main() {
  for (final course in ['gtr', 'ear', 'voc', 'pno']) {
    group('$course module gates', () {
      final json = _bundledJson(course);
      final catalog = _catalog(course, json);
      final allowed = _allowedByCourse[course]!;

      test('every required gate is an M! checkpoint (or allowlisted)', () {
        expect(_violations(catalog, allowed), isEmpty);
      });

      test('every allowlisted exception is still a required gate', () {
        final gates = _requiredGates(catalog);
        final stale = allowed.keys.where((id) => !gates.contains(id)).toList();
        expect(
          stale,
          isEmpty,
          reason:
              'Remove these ids from the allowlist: they are no longer a '
              'required gate of any unit.',
        );
      });
    });
  }

  test('bites: a measured lesson appended after the checkpoint is caught', () {
    final json = _bundledJson('gtr');
    final source = json.firstWhere((j) => j['id'] == 'gtr-s1-m02-01');
    expect((source['practice'] as Map)['measurement'], [
      'M',
    ], reason: 'probe source must be a plain measured lesson');
    // A 13th measured lesson in module 2, after its checkpoint.
    final appended = Map<String, Object?>.from(source)
      ..['id'] = 'gtr-s1-m02-99';
    final catalog = _catalog('gtr', [...json, appended]);
    final found = _violations(catalog, _allowedByCourse['gtr']!);
    expect(found, isNotEmpty);
    expect(found.join('\n'), contains('gtr-s1-m02-99'));
    expect(found.join('\n'), contains('not an M! checkpoint'));
  });
}
