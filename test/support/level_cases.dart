// O2-142: the level engine (catalogue, unlock state, test parts) on the frozen
// lesson snapshots of `rust/parity/fixtures/level_content.v1.json`; answers for
// the vector file that the Rust port is tested against.
import 'dart:convert';
import 'dart:io';

import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/drill/rust_drills.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/test_flow/test_flow_store.dart';

import 'listening_vectors.dart';

const levelContentPath = 'rust/parity/fixtures/level_content.v1.json';

/// Snapshot names: the last release and the day the vectors were written.
const release = '1.0.2', today = '2026-12-23';

final Json _content =
    jsonDecode(File(levelContentPath).readAsStringSync()) as Json;

List<V1Lesson> snapshot(String name) => [
  for (final l in (_content['content'] as Json)[name] as List)
    V1Lesson.fromJson({..._content['base'] as Json, ...l as Json}),
];

final _catalogs = <String, V1CourseCatalog>{};
V1CourseCatalog snapshotCatalog(String name, String course) =>
    _catalogs['$name $course'] ??= V1CourseCatalog(
      snapshot(name),
      course: course,
    );

final _day = DateTime.utc(2026, 11);

/// `{id: [runs, passed, completed]}`.
Map<String, V1PracticeRecord> recordsOf(Json records) => {
  for (final MapEntry(key: id, value: r as List) in records.entries)
    id: V1PracticeRecord(
      lessonId: id,
      runs: r[0] as int,
      passedAt: r[1] as bool ? _day : null,
      completedAt: r[2] as bool ? _day : null,
    ),
};

/// `[evidence, milliseconds, criteria]`.
V1LessonCheck checkOf(String id, List<dynamic> c) => V1LessonCheck(
  lessonId: id,
  evidence: V1CheckEvidence.parse(c[0]),
  at: DateTime.fromMillisecondsSinceEpoch(c[1] as int, isUtc: true),
  criteria: c[2] as int?,
);

Map<String, V1LessonCheck> checksOf(Json checks) => {
  for (final MapEntry(key: id, value: c as List) in checks.entries)
    id: checkOf(id, c),
};

/// `[index, passed, milliseconds, criteria]`.
TestSectionResult partOf(List<dynamic> p) => TestSectionResult(
  index: p[0] as int,
  passed: p[1] as bool,
  at: DateTime.fromMillisecondsSinceEpoch(p[2] as int, isUtc: true),
  criteria: p[3] as int?,
);

/// One letter per item: the place of its value in the Dart enum (`a` first).
String _letters(Iterable<Enum> values) =>
    String.fromCharCodes([for (final v in values) 97 + v.index]);

V1CourseCatalog _catalogOf(Json input) =>
    snapshotCatalog(input['content'] as String, input['course'] as String);

Object? evaluateLevel(String kind, Json input) {
  switch (kind) {
    case 'catalog':
      return [
        for (final u in _catalogOf(input).units)
          {
            'id': u.id,
            'level': u.level,
            'module': u.module,
            'track': u.track,
            'needs': u.requiredGateIds,
            'gate': u.gate.id,
            'lessons': [
              for (final l in u.lessons)
                [
                  l.id,
                  l.availability.name,
                  l.reason.name,
                  l.hasTestFlow && !l.isOwnCheckTest,
                  l.drillReady,
                ],
            ],
          },
      ];
    case 'state':
      final c = _catalogOf(input);
      final s = V1CourseState(
        c,
        recordsOf(input['records'] as Json),
        checksOf(input['checks'] as Json),
        startedTests: {...(input['started'] as List).cast<String>()},
      );
      return {
        'units': _letters([for (final u in c.units) s.units[u.id]!]),
        'clear': _letters(c.lessons.map(s.gateClear)),
        'unlock': _letters(c.lessons.map(s.readerUnlock)),
        'status': _letters(c.lessons.map(s.status)),
        'done': [for (final u in c.units) s.unitProgress(u).$1],
        'heldSelf': [for (final u in c.units) s.hasHeldSelfReport(u)],
        'next': s.next?.id,
        'startNext': s.startNext?.id,
      };
    case 'classify':
      final lesson = V1Lesson.fromJson({
        ..._content['base'] as Json,
        ...input['lesson'] as Json,
      });
      final (availability, reason) = V1CourseCatalog.classify(lesson);
      return [availability.name, reason.name];
    case 'check':
      final old = input['old'] as List?;
      final next = checkOf('x', input['next'] as List);
      final kept = mergeLessonCheck(
        old == null ? null : checkOf('x', old),
        next,
      );
      return identical(kept, next) ? 'next' : 'old';
    case 'parts':
      final parts = <int, TestSectionResult>{};
      for (final p in (input['results'] as List).cast<List<dynamic>>()) {
        final next = partOf(p);
        parts[next.index] = mergeSectionResult(parts[next.index], next);
      }
      final pass = testPassOf(parts, (input['required'] as List).cast<int>());
      return {
        'passed': [
          for (final i in parts.keys.toList()..sort())
            if (parts[i]!.passed) i,
        ],
        'pass': pass == null
            ? null
            : [pass.at.millisecondsSinceEpoch, pass.criteria],
      };
  }
  throw ArgumentError(kind);
}

List<Json> buildLevelCases() {
  final cases = <Json>[];
  void add(String kind, String id, Json input) => cases.add({
    'id': '$kind $id',
    'kind': kind,
    'input': input,
    'expect': evaluateLevel(kind, input),
  });

  const courses = ['ear', 'gtr'];
  for (final content in [release, today]) {
    for (final course in courses) {
      add('catalog', '$content $course', {
        'content': content,
        'course': course,
        'drills': {
          for (final l in snapshot(content))
            if (l.course == course && l.practice.anyDrill != null)
              l.id: [
                for (final d in [
                  l.practice.drill,
                  l.practice.alternative?.drill,
                ])
                  d != null && canRunDrill(d),
              ],
        },
      });
    }
  }
  // What neither snapshot has: piano, voice, chords in part and MIDI.
  for (final (id, codes, steps, line) in [
    ('pno-s1-m01-01', ['M'], ['A6'], '4/4: C4:q D4:q E4:q F4:q'),
    ('pno-s1-m01-02', ['M'], ['A6p'], null),
    ('pno-s1-m01-03', ['M!'], ['A6'], null),
    ('pno-s1-m01-04', ['MIDI'], ['A6'], null),
    ('pno-s1-m01-05', ['M'], ['A3'], '4/4: q q q q'),
    ('gtr-s1-m01-01', ['M~'], ['A4'], null),
    ('gtr-s1-m01-02', ['M~'], ['A2'], null),
    ('voc-s1-m01-01', ['M'], ['A5'], null),
    ('voc-s1-m01-02', ['Ö'], ['A0'], null),
    ('voc-s1-m01-03', ['K'], ['A7'], null),
  ]) {
    add('classify', '$id $codes $steps', {
      'lesson': {
        'id': id,
        'practice': {
          'measurement': codes,
          'engineSteps': steps,
          'task': {'en': 'x', 'tr': 'x'},
          'sequence': ?line,
          if (line != null) 'tempo': {'open': 60, 'target': 80},
          'pass': {'levelDefault': true},
        },
        'fallback': V1Fallback.forMeasurement(codes).name,
        'prerequisites': <String>[],
      },
    });
  }

  void state(
    String id,
    String course,
    Json records,
    Json checks, [
    List<String> started = const [],
  ]) {
    for (final content in [release, today]) {
      add('state', '$course $id ($content)', {
        'content': content,
        'course': course,
        'records': records,
        'checks': checks,
        'started': started,
      });
    }
  }

  const passed = [2, true, false], played = [3, false, false];
  List<Object?> check(String evidence, [int? criteria]) => [
    evidence,
    0,
    criteria,
  ];
  for (final course in courses) {
    state('nothing yet', course, {}, {});
    final c = snapshotCatalog(today, course);
    // Every seventh lesson, by each kind of evidence.
    final some = [
      for (var i = 0; i < c.lessons.length; i += 7) c.lessons[i].id,
    ];
    // Only the gates: opens unit after unit.
    final gates = [for (final u in c.units) u.gate.id];
    for (final (name, ids) in [('some', some), ('gates', gates)]) {
      state('$name measured', course, {for (final id in ids) id: passed}, {});
      for (final e in V1CheckEvidence.values) {
        state('$name ${e.json}', course, {}, {
          for (final id in ids) id: check(e.json),
        });
      }
    }
    // Mixed states from a fixed number row.
    var x = course.codeUnitAt(0) * 7919;
    int draw(int n) {
      x = (x * 1103515245 + 12345) & 0x7fffffff;
      return (x >> 8) % n;
    }

    for (var k = 1; k <= 16; k++) {
      final records = <String, Object>{}, checks = <String, Object>{};
      for (final l in c.lessons) {
        if (draw(16) >= k) continue;
        if (draw(2) == 0) {
          records[l.id] = [draw(3), draw(2) == 0, draw(3) == 0];
        }
        if (draw(2) == 0) {
          checks[l.id] = check(
            V1CheckEvidence.values[draw(4)].json,
            draw(2) == 0 ? null : 2,
          );
        }
      }
      state('mixed $k', course, records, checks);
    }
  }
  // The test of ear level 1: its former and its present gate.
  for (final gate in ['ear-s1-m04-05', 'ear-s1-m04-08']) {
    for (final (e, criteria) in [
      ('drill_pass', null),
      ('drill_pass', 2),
      ('self_report', null),
    ]) {
      state('test gate $gate $e $criteria', 'ear', {}, {
        gate: check(e, criteria),
      });
    }
  }
  // Half done tests, whatever their gates became.
  state('tests half done', 'ear', {}, {}, ['ear-s1-test', 'ear-s2-test']);
  state('checkpoint half done', 'ear', {}, {}, ['ear-s2-m08-06', 'gone']);
  // Two arms: they open together and neither waits for the other.
  const arms = {'gtr-s4-m15-11': passed, 'gtr-s4-m17-10': passed};
  state('arms: one of two gates', 'gtr', {'gtr-s4-m15-11': passed}, {});
  state('arms: both gates', 'gtr', arms, {});
  for (final arm in ['a', 'b']) {
    state('arms: arm $arm', 'gtr', {
      ...arms,
      for (final u in snapshotCatalog(today, 'gtr').units)
        if (u.track == arm && !u.isTest) u.gate.id: passed,
    }, {});
  }
  state('played, not passed', 'gtr', {'gtr-s1-m02-02': played}, {});
  state(
    'a lesson nobody knows',
    'gtr',
    {'gtr-s9-m01-01': passed},
    {'old-lesson': check('self_report')},
  );

  for (final old in <V1CheckEvidence?>[null, ...V1CheckEvidence.values]) {
    for (final next in V1CheckEvidence.values) {
      add('check', '${old?.json} then ${next.json}', {
        'old': old == null ? null : [old.json, 5, null],
        'next': [next.json, 9, 2],
      });
    }
  }

  void parts(String id, List<int> required, List<List<Object?>> results) =>
      add('parts', id, {'required': required, 'results': results});
  const twoOld = [
    [0, true, 1, null],
    [1, true, 2, null],
  ];
  parts('nothing', [0, 1], []);
  parts('nothing needed', [], twoOld);
  parts(
    'half',
    [0, 1, 3],
    [
      [0, true, 1, 2],
      [1, false, 2, 2],
    ],
  );
  parts(
    'a pass is kept',
    [0],
    [
      [0, true, 1, 1],
      [0, false, 2, 2],
      [0, true, 3, 2],
    ],
  );
  parts(
    'all: the last needed pass counts',
    [0, 2],
    [
      [2, true, 7, 2],
      [0, true, 5, 1],
      [1, true, 9, 1],
    ],
  );
  parts(
    'one pass without a version',
    [0, 1],
    [
      [0, true, 5, null],
      [1, true, 5, 2],
    ],
  );
  parts('a part was added at the end', [0, 1, 2], twoOld);
  parts('the last part was taken out', [0], twoOld);
  return cases;
}
