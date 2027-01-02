// O2-092 (YENİ-24b / OST-017): the 745 course files of the four courses (731
// lessons + 14 level tests) say only what the engine can do. Rules: path and
// id, schema, a TRUE check label per lesson (measured by the microphone /
// answered on screen / self-check), the level tests' parts, the seven
// module-gate exceptions. Every rule is a function that returns one line per
// violation, and a "bites" test feeds it a broken example that must fail.
// Spec: roadmap §4.6 ("I practised", "I answered correctly" and "it measured
// my playing" are different events; passed parts are kept).
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/drill/drill_generator.dart';
import 'package:ostinato/app/drill/rust_drills.dart';
import 'package:ostinato/app/piano/piano_line_maker.dart';
import 'package:ostinato/app/piano/piano_task.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_practice_catalog.dart';
import 'package:ostinato/app/test_flow/test_flow_store.dart';

typedef Raw = Map<String, Object?>;

const _courses = ['gtr', 'ear', 'voc', 'pno'];

/// The level tests of the voice course. Their parts run on the voice screens
/// (`VoiceTestPart`, `test/voice_parts_test.dart`), not as `sections`.
const _voiceTests = {
  'voc-s1-test',
  'voc-s2-test',
  'voc-s3-test',
  'voc-s4-test',
};

/// The level tests of the piano course: played on the piano page like its
/// lessons (`test/o2_164_piano_task_test.dart`), no `sections` either.
const _pianoTests = {'pno-s1-test', 'pno-s2-test', 'pno-s3-test'};

/// The seven level tests with their own part flow (five guitar, two ear).
const _tests = {
  'gtr-s1-test',
  'gtr-s2-test',
  'gtr-s3-test',
  'gtr-s4-test-a',
  'gtr-s4-test-b',
  'ear-s1-test',
  'ear-s2-test',
};

/// The seven required gates that are not an `M!` checkpoint, each with why.
/// `hasCheckpoint`: the unit owns an `M!` lesson that is not its gate (true)
/// or none at all (false). Guard of the gate itself:
/// test/module_gate_checkpoint_test.dart.
const Map<String, ({String reason, bool hasCheckpoint})> _exceptions = {
  'gtr-s1-m01-08': (
    reason: 'guitar module 1: its only M! lesson (04) is mid-module',
    hasCheckpoint: true,
  ),
  'ear-s1-m04-08': (
    reason: 'ear module 1.4 has no M! lesson',
    hasCheckpoint: false,
  ),
  'ear-s2-m05-06': (
    reason: 'ear module 2.5 has no M! lesson',
    hasCheckpoint: false,
  ),
  'ear-s2-m07-05': (
    reason: 'ear module 2.7 has no M! lesson',
    hasCheckpoint: false,
  ),
  'voc-s1-m01-09': (
    reason: 'voice module 1: its only M! lesson (08) is before the warm-up',
    hasCheckpoint: true,
  ),
  'pno-s1-m01-08': (
    reason: 'piano module 1: its only M! lesson (06) is before loose fingers',
    hasCheckpoint: true,
  ),
  'pno-s3-m12-07': (
    reason: 'the pedal checkpoint: notes measured, the foot is a self-check',
    hasCheckpoint: false,
  ),
};

/// Tests whose parts are all the learner's own check (O2-116 P3): they run part
/// by part and keep what is done, but no part decides them and they never pass.
const Set<String> _ownCheckTests = {
  'gtr-s1-test',
  'gtr-s2-test',
  'gtr-s3-test',
  'gtr-s4-test-a',
  'gtr-s4-test-b',
};

/// declared (measurement code) → true (engine) label, per course, with the
/// number of files. A change in content or engine moves this table.
const Map<String, int> _labelTable = {
  'gtr mic->mic': 111,
  // O2-143: Rust asks five more lessons (one played, four screen-only).
  'gtr mic->screen': 8,
  'gtr mic->held': 18,
  'gtr mic->self': 109,
  'gtr screen->screen': 25,
  'gtr camera->self': 2,
  'gtr self->self': 1,
  'ear mic->mic': 14,
  'ear mic->screen': 14,
  'ear mic->flow': 3,
  'ear screen->screen': 40,
  // Here "mic" is the practice loop of guitar and ear. The voice lessons have
  // their own screens and judge, which compares only some notes
  // (`voiceProven`, `test/voice_not_measured_test.dart`), so none counts as measured.
  'voc mic->self': 193,
  'voc mic->held': 24,
  'voc mic->screen': 7,
  'voc screen->screen': 12,
  'voc camera->self': 1,
  'voc self->self': 3,
  // The same holds for the piano page: its judge takes a connected keyboard or,
  // for one key at a time, the microphone (`PianoTask`).
  'pno mic->self': 112,
  'pno mic->held': 11,
  'pno mic->screen': 10,
  'pno mic->flow': 5,
  'pno screen->screen': 4,
  'pno camera->self': 2,
  'pno self->self': 16,
};

const _pyIds = r'''
import importlib.util, json, pathlib
spec = importlib.util.spec_from_file_location('cp', 'tool/count_practicable.py')
cp = importlib.util.module_from_spec(spec)
spec.loader.exec_module(cp)
ids = []
for c in ('gtr', 'ear', 'voc', 'pno'):
    for f in sorted(pathlib.Path('content/v1', c).glob('*.json')):
        d = json.loads(f.read_text('utf-8'))
        if cp.is_practicable(d):
            ids.append(d['id'])
print(json.dumps(ids))
''';

Map<String, Raw> _readAll() => {
  for (final c in _courses)
    for (final f in Directory(
      'content/v1/$c',
    ).listSync()..sort((a, b) => a.path.compareTo(b.path)))
      if (f is File && f.path.endsWith('.json'))
        f.path: jsonDecode(f.readAsStringSync()) as Raw,
};

String _stem(String path) => path.split('/').last.replaceAll('.json', '');

bool _isTestId(String id) => RegExp(r'-test(-[ab])?$').hasMatch(id);

// ---------------------------------------------------------------- path, id

List<String> _pathViolations(Map<String, Raw> files, Set<String> testIds) {
  final out = <String>[];
  final seen = <String>{};
  for (final e in files.entries) {
    final id = e.value['id'];
    if (id is! String) {
      out.add('${e.key}: no string id');
      continue;
    }
    if (id != _stem(e.key)) {
      out.add('${e.key}: id $id differs from the file name');
    }
    if (!e.key.contains('/${id.split('-').first}/')) {
      out.add('${e.key}: id $id sits in the wrong course folder');
    }
    if (!V1Lesson.idPattern.hasMatch(id)) {
      out.add('${e.key}: id $id has no valid shape');
    }
    if (!seen.add(id)) out.add('${e.key}: duplicate id $id');
    if (e.value['expertPending'] != true) {
      out.add(
        '${e.key}: expertPending marker missing (E evidence comes later)',
      );
    }
  }
  final found = {
    for (final e in files.entries)
      if (_isTestId(_stem(e.key))) _stem(e.key),
  };
  if (found.length != testIds.length || !found.containsAll(testIds)) {
    out.add('tests are $found, expected $testIds');
  }
  return out;
}

List<String> _prerequisiteViolations(Map<String, Raw> files) {
  final prereq = {
    for (final j in files.values)
      j['id'] as String: [
        ...(j['prerequisites'] as List? ?? const []).cast<String>(),
      ],
  };
  final out = <String>[];
  for (final e in prereq.entries) {
    for (final p in e.value) {
      if (!prereq.containsKey(p)) {
        out.add('${e.key}: prerequisite $p does not exist');
      }
    }
  }
  bool cycle(String id, Set<String> path) {
    if (!path.add(id)) return true;
    for (final p in prereq[id] ?? const <String>[]) {
      if (cycle(p, {...path})) return true;
    }
    return false;
  }

  for (final id in prereq.keys) {
    if (cycle(id, {})) out.add('$id: prerequisites loop');
  }
  return out;
}

// ------------------------------------------------------------------ schema

List<String> _schemaViolations(Map<String, Raw> files) {
  final out = <String>[];
  for (final e in files.entries) {
    try {
      V1Lesson.fromJson(e.value);
    } on Object catch (x) {
      out.add('${e.key}: $x');
    }
  }
  return out;
}

// ------------------------------------------------------------------- labels

typedef Classify = (V1LessonAvailability, V1PendingReason) Function(V1Lesson l);

bool _mic(V1Lesson l) {
  final m = l.practice.measurement;
  return m.contains('M') || m.contains('M!');
}

/// What the lesson DECLARES in its measurement codes.
String _declared(V1Lesson l) {
  final m = l.practice.measurement;
  if (_mic(l)) return 'mic';
  if (m.contains('K')) return 'camera';
  if (m.contains('D')) return 'screen';
  return 'self';
}

/// What the engine can really do with it today.
String _truth(V1CourseLesson c) {
  final a = c.availability;
  if (a == V1LessonAvailability.measured || a == V1LessonAvailability.tuner) {
    return 'mic';
  }
  // A part-by-part test flow: clapping measured by the microphone, drills
  // answered on screen, singing self-checked; it records `test_pass`.
  // A test whose every part is the learner's own check measures nothing: held.
  if (c.hasTestFlow && !c.isOwnCheckTest) return 'flow';
  // The reader shows the drill only when `drillReady` (the camera lessons'
  // drill is closed by the release policy), so ask the catalog, not
  // `supportsDrill` alone.
  if (c.drillReady) return 'screen';
  // A held checkpoint nothing here can measure: no part and no drill can
  // pass it; what a self-report does there is the gate rule (O2-092-R1).
  if (a == V1LessonAvailability.held) return 'held';
  return 'self';
}

List<String> _labelViolations(
  List<V1Lesson> lessons,
  Set<String> pythonPracticable, {
  Classify classify = V1CourseCatalog.classify,
}) {
  final out = <String>[];
  for (final l in lessons) {
    final (a, _) = classify(l);
    final dart = V1PracticeCatalog.isPracticable(l);
    if (dart != pythonPracticable.contains(l.id)) {
      out.add(
        '${l.id}: Dart practicable=$dart, tool/count_practicable.py says '
        '${!dart}: the port drifted.',
      );
    }
    final measured = a == V1LessonAvailability.measured;
    if (measured && !dart) {
      out.add(
        '${l.id}: labelled measured but the practice loop cannot run it.',
      );
    }
    if (!measured && dart && a != V1LessonAvailability.tuner) {
      out.add('${l.id}: the loop can run it but it is labelled ${a.name}.');
    }
    if ((measured || a == V1LessonAvailability.tuner) && !_mic(l)) {
      out.add('${l.id}: labelled measured but its measurement has no M/M!.');
    }
    if (a == V1LessonAvailability.tuner &&
        !l.practice.engineSteps.every((s) => s == 'A1')) {
      out.add('${l.id}: labelled tuner but uses engines besides A1.');
    }
  }
  return out;
}

Map<String, int> _table(Iterable<V1CourseCatalog> catalogs) {
  final t = <String, int>{};
  for (final cat in catalogs) {
    for (final c in cat.lessons) {
      final key = '${c.lesson.course} ${_declared(c.lesson)}->${_truth(c)}';
      t[key] = (t[key] ?? 0) + 1;
    }
  }
  return t;
}

// -------------------------------------------------------------------- tests

/// Parts of a flow that can be passed one by one and kept once passed.
List<String> _flowViolations(
  V1Lesson test,
  List<V1TestSection> parts, {
  TestSectionResult Function(TestSectionResult?, TestSectionResult) merge =
      mergeSectionResult,
}) {
  final id = test.id;
  final out = <String>[];
  final required = [
    for (var i = 0; i < parts.length; i++)
      if (parts[i].required) i,
  ];
  final own = _ownCheckTests.contains(id);
  if (required.isEmpty && !own) {
    return ['$id: no required part, the test can never pass'];
  }
  if (own && parts.any((p) => p.kind != V1SectionKind.selfCheck)) {
    out.add('$id: a part the app judges in a test the learner checks');
  }
  for (final p in parts) {
    switch (p.kind) {
      case V1SectionKind.drill:
        if (!supportsDrill(p.drill!)) {
          out.add(
            '$id: drill ${p.drill!.type} is not in this build (${p.title.en})',
          );
        }
      case V1SectionKind.clap:
        // The lesson the flow really runs for a clapping part.
        final l = test.forSection(p);
        if (!V1PracticeCatalog.isPracticable(l)) {
          out.add('$id: clap part "${p.title.en}" is not runnable');
        }
      case V1SectionKind.keys:
        // The written line, or many of the lines the app makes for this part.
        final line = p.line;
        for (var seed = 0; seed < (line == null ? 1 : 25); seed++) {
          final made = line == null
              ? (hands: p.hands!, sequence: p.sequence!, notation: null)
              : makePianoLine(line, math.Random(seed));
          final l = test.forKeys(p, hands: made.hands, sequence: made.sequence);
          if (PianoTask.of(l) == null) {
            out.add('$id: piano part "${p.title.en}" is not runnable');
            break;
          }
        }
      case V1SectionKind.selfCheck:
        if (p.required) out.add('$id: a self-check decides the test');
        final drill = p.drill;
        if (drill != null && !supportsDrill(drill) && !isRustDrill(drill)) {
          out.add('$id: questions of "${p.title.en}" are not in this build');
        }
    }
  }
  // A pass is kept: a failed retry never takes it back (the real store
  // merge). The screen's own resume logic is covered by test_flow_test.dart.
  final base = DateTime.utc(2026);
  TestSectionResult res(int i, bool ok) =>
      TestSectionResult(index: i, passed: ok, at: base);
  for (final i in own ? List.generate(parts.length, (i) => i) : required) {
    if (!merge(res(i, true), res(i, false)).passed) {
      out.add('$id: part $i lost its pass on a failed retry');
    }
  }
  return out;
}

final _lessonId = RegExp(r'\b(?:gtr|ear)-s\d-m\d{2}-\d{2}\b');

/// Each part maps to existing lessons: lesson ids named in its source exist
/// (and a drill part matches that lesson's drill type); with no id named, the
/// drill type exists in a lesson of the same level.
List<String> _mappingViolations(V1Lesson test, Map<String, V1Lesson> byId) {
  final out = <String>[];
  for (final p in test.practice.sections) {
    final named = _lessonId.allMatches(p.source).map((m) => m[0]!).toList();
    for (final id in named) {
      final l = byId[id];
      if (l == null) {
        out.add(
          '${test.id}: part "${p.title.en}" names $id, which does not exist',
        );
      } else if (p.kind == V1SectionKind.drill &&
          l.practice.anyDrill?.type != p.drill!.type) {
        out.add(
          '${test.id}: part "${p.title.en}" is ${p.drill!.type} but $id '
          'teaches ${l.practice.anyDrill?.type}',
        );
      }
    }
    if (p.kind == V1SectionKind.clap && p.clap != null) {
      for (final m in _lessonId.allMatches(p.clap!.derivedFrom)) {
        if (!byId.containsKey(m[0])) {
          out.add(
            '${test.id}: clap part "${p.title.en}" derives from ${m[0]}, '
            'which does not exist',
          );
        }
      }
    }
    if (named.isEmpty && p.kind == V1SectionKind.drill) {
      final has = byId.values.any(
        (l) =>
            l.level == test.level &&
            l.id != test.id &&
            l.practice.anyDrill?.type == p.drill!.type,
      );
      if (!has) {
        out.add(
          '${test.id}: part "${p.title.en}" (${p.drill!.type}) has no lesson '
          'of level ${test.level} that teaches it',
        );
      }
    }
  }
  return out;
}

/// Part-by-part wording a lesson without `sections` must not carry (O2-092-T2):
/// the app keeps nothing per part and cannot retake one part. Rule name ->
/// pattern, run on the English and the Turkish text of every field.
final Map<String, RegExp> _partWording = {
  'kept': RegExp(r'\b(?:is|are) kept\b|saklanır'),
  'retake-part': RegExp(
    r'\bretake (?:only |just )?(?:that |the |this )?part\b|'
    r'\bretake part\b|yalnız o bölümü(?!nü)|\d\. bölümü yeniden dene',
  ),
  'separate-sessions': RegExp(r'separate sessions|ayrı oturum'),
  'passes-on-its-own': RegExp(
    r'\bEach part passes on its own\b|bölüm[^.]*kendi başına geçer',
  ),
};

void _collectText(Object? o, String at, void Function(String, String) f) {
  if (o is Map<String, Object?>) {
    final en = o['en'];
    if (en is String) {
      f(at, en);
      f(at, '${o['tr']}');
    } else {
      o.forEach((k, v) => _collectText(v, '$at/$k', f));
    }
  } else if (o is List<Object?>) {
    for (var i = 0; i < o.length; i++) {
      _collectText(o[i], '$at/$i', f);
    }
  }
}

/// One line per hit, for every guitar and ear lesson without `sections`.
List<String> _partWordingViolations(Map<String, Raw> files) {
  final out = <String>[];
  files.forEach((path, j) {
    final sections = (j['practice'] as Raw)['sections'];
    if (sections is List && sections.isNotEmpty) return;
    _collectText(j, '', (at, text) {
      _partWording.forEach((rule, re) {
        if (re.hasMatch(text)) out.add('${j['id']}$at: [$rule] $text');
      });
    });
  });
  return out;
}

List<String> _promiseViolations(Map<String, V1Lesson> tests) {
  final out = <String>[];
  for (final t in tests.values) {
    final promises = t.explanation.any(
      (e) =>
          e.en.contains('passed parts are kept') ||
          e.en.contains('is kept') ||
          e.tr.contains('saklanır'),
    );
    if (promises && t.practice.sections.isEmpty) {
      out.add('${t.id}: promises kept parts but has no sections (no flow)');
    }
  }
  return out;
}

/// A level test's own gates: only its level, and the two S4 tracks never
/// lock each other.
List<String> _independenceViolations(Iterable<V1CourseUnit> units) {
  final out = <String>[];
  for (final u in units.where((u) => u.isTest)) {
    if (u.requiredGateIds.isEmpty) out.add('${u.id}: no required gate');
    for (final g in u.requiredGateIds) {
      final unit = V1CourseCatalog.unitIdOf(g);
      final level = RegExp(r'-s(\d)-').firstMatch(unit)![1]!;
      if (int.parse(level) != u.level) {
        out.add('${u.id}: gate $g is of another level');
      }
      if (u.track != null && _trackOf(unit) != u.track) {
        out.add('${u.id}: gate $g belongs to track ${_trackOf(unit)}');
      }
    }
  }
  return out;
}

String _trackOf(String unitId) =>
    RegExp(r'-m\d{2}([ab])$').firstMatch(unitId)?[1] ?? '';

// --------------------------------------------------------------- exceptions

List<String> _exceptionViolations(
  V1CourseCatalog catalog,
  Map<String, ({String reason, bool hasCheckpoint})> allowed,
) {
  final out = <String>[];
  final found = <String>{};
  for (final level in catalog.levels) {
    for (final unit in level.units) {
      for (final id in unit.requiredGateIds) {
        final gate = catalog.lesson(id);
        if (gate != null && !gate.lesson.practice.measurement.contains('M!')) {
          found.add(id);
          final owner = catalog.unit(V1CourseCatalog.unitIdOf(id));
          final has =
              owner != null &&
              owner.lessons.any(
                (l) => l.lesson.practice.measurement.contains('M!'),
              );
          final want = allowed[id];
          if (want != null && want.hasCheckpoint != has) {
            out.add('$id: ${want.reason} (unit has an M! lesson: $has)');
          }
        }
      }
    }
  }
  final mine = {
    for (final k in allowed.keys)
      if (k.startsWith(catalog.course)) k,
  };
  for (final id in found.difference(mine)) {
    out.add('$id: required gate that is not M! and not an exception');
  }
  for (final id in mine.difference(found)) {
    out.add('$id: listed exception is no longer a non-M! gate');
  }
  return out;
}

// ------------------------------------------------------------------- main

void main() {
  final files = _readAll();
  final lessons = [for (final j in files.values) V1Lesson.fromJson(j)];
  final byId = {for (final l in lessons) l.id: l};
  // The Python port, run per file (tool/count_practicable.py stays as is).
  final py = Process.runSync('python3', ['-I', '-B', '-c', _pyIds]);
  if (py.exitCode != 0) {
    throw StateError('count_practicable.py port failed: ${py.stderr}');
  }
  final practicable = {
    for (final id in (jsonDecode(py.stdout as String) as List<dynamic>))
      id as String,
  };
  final catalogs = {
    for (final c in _courses)
      c: V1CourseCatalog([for (final l in lessons) l], course: c),
  };

  group('path and id', () {
    const allTests = {..._tests, ..._voiceTests, ..._pianoTests};
    test('745 files: file counts equal the generated lesson counts', () {
      final gen =
          (jsonDecode(
                    File(
                      'content/meta/lesson_counts.v1.json',
                    ).readAsStringSync(),
                  )
                  as Map<String, dynamic>)['courses']
              as Map<String, dynamic>;
      for (final c in _courses) {
        final mine = files.keys.where((p) => p.contains('/$c/')).length;
        expect(mine, gen[c]['lessons'] + gen[c]['tests'], reason: c);
      }
      expect(files.length, 745);
    });

    test('every id equals its path, shape, markers, the level tests', () {
      expect(_pathViolations(files, allTests), isEmpty);
    });

    test('prerequisites exist and never loop', () {
      expect(_prerequisiteViolations(files), isEmpty);
    });

    test('bites: wrong id, wrong folder, duplicate, missing marker, loop', () {
      Map<String, Raw> copy() => {
        for (final e in files.entries) e.key: Map<String, Object?>.of(e.value),
      };
      final a = copy()
        ..['content/v1/gtr/gtr-s1-m01-01.json']!['id'] = 'gtr-s1-m01-02';
      expect(
        _pathViolations(a, allTests).join('\n'),
        contains('differs from the file name'),
      );
      expect(_pathViolations(a, allTests).join('\n'), contains('duplicate id'));
      final b = copy();
      b['content/v1/ear/ear-s1-m01-01.json'] = {
        ...b['content/v1/gtr/gtr-s1-m01-01.json']!,
      };
      expect(
        _pathViolations(b, allTests).join('\n'),
        contains('wrong course folder'),
      );
      final c = copy()
        ..['content/v1/gtr/gtr-s1-m01-01.json']!['expertPending'] = false;
      expect(
        _pathViolations(c, allTests).join('\n'),
        contains('expertPending'),
      );
      expect(_pathViolations(files, {...allTests, 'gtr-s9-test'}), isNotEmpty);
      final d = copy()
        ..['content/v1/gtr/gtr-s1-m01-01.json']!['prerequisites'] = [
          'gtr-s1-m01-02',
        ]
        ..['content/v1/gtr/gtr-s1-m01-02.json']!['prerequisites'] = [
          'gtr-s1-m01-01',
        ];
      expect(_prerequisiteViolations(d).join('\n'), contains('loop'));
      final e = copy()
        ..['content/v1/gtr/gtr-s1-m01-01.json']!['prerequisites'] = [
          'gtr-s9-m99-99',
        ];
      expect(_prerequisiteViolations(e).join('\n'), contains('does not exist'));
    });
  });

  group('schema', () {
    test('all 745 files decode through the strict v1 rules', () {
      expect(_schemaViolations(files), isEmpty);
    });

    test('bites: a missing key, an unknown key, a bad fallback', () {
      final gone = <String, Raw>{
        'x': Map<String, Object?>.of(
          files['content/v1/gtr/gtr-s1-m01-01.json']!,
        )..remove('fallback'),
        'y': Map<String, Object?>.of(
          files['content/v1/gtr/gtr-s1-m01-01.json']!,
        )..['extra'] = 1,
        'z': Map<String, Object?>.of(
          files['content/v1/gtr/gtr-s1-m01-01.json']!,
        )..['fallback'] = 'held',
      };
      expect(_schemaViolations(gone), hasLength(3));
    });
  });

  group('true measurement label', () {
    test('124 of 745 are practicable; Dart and the Python port agree', () {
      expect(practicable, hasLength(124));
      expect(lessons.where(V1PracticeCatalog.isPracticable), hasLength(124));
      expect(_labelViolations(lessons, practicable), isEmpty);
    });

    test(
      'declared -> true label table (pinned; mismatches need a product call)',
      () {
        expect(_table(catalogs.values), _labelTable);
      },
    );

    test('evidence kinds stay apart: practised, answered, measured', () {
      final json = V1CheckEvidence.values.map((e) => e.json).toSet();
      expect(json, {'self_report', 'tuner_check', 'drill_pass', 'test_pass'});
      expect(json.contains('measured_practice'), isFalse);
    });

    test(
      'bites: a drifted port, a false "measured", a non-measured loop run',
      () {
        final some = lessons.firstWhere((l) => practicable.contains(l.id));
        final drifted = {...practicable}..remove(some.id);
        expect(
          _labelViolations(lessons, drifted).join('\n'),
          contains('port drifted'),
        );
        final tuner = lessons.firstWhere(
          (l) => _mic(l) && l.practice.engineSteps.contains('A2'),
        );
        (V1LessonAvailability, V1PendingReason) asTuner(V1Lesson l) =>
            (V1LessonAvailability.tuner, V1PendingReason.none);
        expect(
          _labelViolations([tuner], practicable, classify: asTuner).join('\n'),
          contains('besides A1'),
        );
        final drill = lessons.firstWhere(
          (l) => l.practice.measurement.every((m) => m == 'D'),
        );
        (V1LessonAvailability, V1PendingReason) allMeasured(V1Lesson l) =>
            (V1LessonAvailability.measured, V1PendingReason.none);
        final lies = _labelViolations(
          [drill],
          practicable,
          classify: allMeasured,
        );
        expect(lies.join('\n'), contains('labelled measured'));
        expect(lies.join('\n'), contains('no M/M!'));
        (V1LessonAvailability, V1PendingReason) neverMeasured(V1Lesson l) =>
            (V1LessonAvailability.selfCheck, V1PendingReason.none);
        expect(
          _labelViolations(
            [some],
            practicable,
            classify: neverMeasured,
          ).join('\n'),
          contains('the loop can run it'),
        );
      },
    );
  });

  group('the seven tests', () {
    final tests = {for (final id in _tests) id: byId[id]!};

    test('each is an M! held checkpoint of its own level', () {
      for (final t in tests.values) {
        final c = catalogs[t.course]!;
        expect(t.practice.measurement, ['M!'], reason: t.id);
        expect(t.fallback, V1Fallback.held, reason: t.id);
        expect(c.unitOf(t.id).isTest, isTrue, reason: t.id);
        expect(t.level, int.parse(RegExp(r'-s(\d)-').firstMatch(t.id)![1]!));
        // Every test has a part flow. The five guitar tests are the learner's
        // own check in every part and end as a self-report. What a self-report
        // on a held gate does is the founder's rule of
        // 2026-12-22 01:00 (opens the next unit as "not measured", never
        // measured or passed); it is guarded by O2-092-R1's reachability
        // test, not here, so this guard neither approves nor denies it.
        expect(t.practice.sections, isNotEmpty, reason: '${t.id}: no flow');
        expect(
          V1CourseLesson.ownCheckTest(t.practice.sections),
          _ownCheckTests.contains(t.id),
          reason: '${t.id}: flow and pin disagree',
        );
        expect(
          c.lesson(t.id)!.passable,
          !_ownCheckTests.contains(t.id),
          reason: '${t.id}: only a test the app judges can be passed',
        );
      }
    });

    test('parts: runnable, supported, kept when passed, mapped to lessons', () {
      // Also the one non-test lesson that runs the same flow.
      for (final t in [...tests.values, byId['ear-s2-m08-06']!]) {
        expect(_flowViolations(t, t.practice.sections), isEmpty);
        expect(_mappingViolations(t, byId), isEmpty);
      }
    });

    test('a test without parts never promises kept parts', () {
      expect(_promiseViolations(tests), isEmpty);
    });

    test('no lesson without sections describes part-by-part behaviour', () {
      // The voice lessons do run part by part, on the voice screens.
      final here = {
        for (final e in files.entries)
          if (!e.key.contains('/voc/')) e.key: e.value,
      };
      expect(here, hasLength(505));
      expect(_partWordingViolations(here), isEmpty);
    });

    test('the two S4 tracks do not lock each other', () {
      expect(_independenceViolations(catalogs['gtr']!.units), isEmpty);
      expect(_independenceViolations(catalogs['ear']!.units), isEmpty);
    });

    test(
      'bites: stuck test, unsupported drill, missing lesson, no flow, cross lock',
      () {
        final ear =
            (jsonDecode(
                  File('content/v1/ear/ear-s1-test.json').readAsStringSync(),
                )
                as Raw);
        Raw withSections(List<Object?> s) => {
          ...ear,
          'practice': {...(ear['practice'] as Raw), 'sections': s},
        };
        final earTest = V1Lesson.fromJson(ear);
        final sections = (ear['practice'] as Raw)['sections'] as List<dynamic>;
        // Only a self-check: the test can never pass.
        final onlySelf = [
          V1TestSection.fromJson(
            sections.firstWhere((s) => s['kind'] == 'selfCheck'),
          ),
        ];
        expect(
          _flowViolations(earTest, onlySelf).join('\n'),
          contains('can never pass'),
        );
        // A drill this build cannot make.
        final drill =
            sections.firstWhere((s) => s['kind'] == 'drill')
                as Map<String, Object?>;
        final probe = V1TestSection.fromJson({
          ...drill,
          'drill': {
            'type': 'interval_name',
            'count': 6,
            'params': {
              'intervals': ['M2'],
              'context': 'harmonic',
            },
          },
        });
        expect(supportsDrill(probe.drill!), isFalse);
        expect(
          _flowViolations(earTest, [probe, ...onlySelf]).join('\n'),
          contains('not in this build'),
        );
        // A part that names a lesson that does not exist, and a wrong type.
        final otherDrill = lessons.firstWhere(
          (l) =>
              l.course == 'ear' &&
              l.practice.anyDrill != null &&
              l.practice.anyDrill!.type != (drill['drill'] as Map)['type'],
        );
        final named = V1Lesson.fromJson(
          withSections([
            {...drill, 'source': 'Görev metni; ayarlar ear-s1-m09-99\'dan.'},
            {...drill, 'source': 'ayarlar ${otherDrill.id}\'den.'},
          ]),
        );
        final found = _mappingViolations(named, byId).join('\n');
        expect(found, contains('does not exist'));
        expect(found, contains('but ${otherDrill.id} teaches'));
        // The promise without parts: an ear test with its sections removed.
        final stripped = V1Lesson.fromJson({
          ...ear,
          'practice': Map<String, Object?>.of(ear['practice'] as Raw)
            ..remove('sections'),
        });
        expect(
          _promiseViolations({'ear-s1-test': stripped}).join('\n'),
          contains('no flow'),
        );
        // A clap part whose line is not a rhythm-only line cannot run.
        final clap =
            sections.firstWhere((s) => s['kind'] == 'clap')
                as Map<String, Object?>;
        final pitched = V1TestSection.fromJson({
          'title': clap['title'],
          'kind': 'clap',
          'source': clap['source'],
          'sequence': 'C4 D4',
        });
        expect(
          _flowViolations(earTest, [pitched, ...onlySelf]).join('\n'),
          contains('is not runnable'),
        );
        // A clap part derived from a lesson that does not exist.
        final generated =
            sections.firstWhere((s) => s['clap'] != null)
                as Map<String, Object?>;
        expect(
          _mappingViolations(
            V1Lesson.fromJson(
              withSections([
                {
                  ...generated,
                  'clap': {
                    ...(generated['clap'] as Map<String, Object?>),
                    'derivedFrom': 'ear-s1-m09-99 `4/4: q q q q`',
                  },
                },
              ]),
            ),
            byId,
          ).join('\n'),
          contains('derives from ear-s1-m09-99'),
        );
        // A store that drops a pass on a failed retry.
        final sound = V1TestSection.fromJson(drill);
        expect(
          _flowViolations(earTest, [
            sound,
          ], merge: (old, next) => next).join('\n'),
          contains('lost its pass'),
        );
        // A drill type that no lesson of the test's level teaches.
        final taught = {
          for (final l in lessons)
            if (l.course == 'ear' &&
                l.level == 1 &&
                l.practice.anyDrill != null)
              l.practice.anyDrill!.type,
        };
        final untaught = V1Drill.types.firstWhere((t) => !taught.contains(t));
        final orphan = V1Lesson.fromJson(
          withSections([
            {
              ...drill,
              'source': 'Görev metni, bölüm 9.',
              'drill': {
                'type': untaught,
                'count': 1,
                'params': <String, Object?>{},
              },
            },
          ]),
        );
        expect(
          _mappingViolations(orphan, byId).join('\n'),
          contains('has no lesson of level 1'),
        );
        // A guitar test given the old promise text (O2-092-T1) must fail.
        final gtrFile =
            (jsonDecode(
                  File('content/v1/gtr/gtr-s1-test.json').readAsStringSync(),
                )
                as Raw);
        // A part the app judges does not belong into a test the learner checks,
        // and such a test keeps every part, not only the ones that decide it.
        final gtrTest = byId['gtr-s1-test']!;
        expect(
          _flowViolations(gtrTest, [
            ...gtrTest.practice.sections,
            earTest.practice.sections.first,
          ]).join('\n'),
          contains('a part the app judges'),
        );
        expect(
          _flowViolations(
            gtrTest,
            gtrTest.practice.sections,
            merge: (old, next) => next,
          ).join('\n'),
          contains('part 4 lost its pass'),
        );
        final gtrRaw = <String, Object?>{
          ...gtrFile,
          'practice': {...(gtrFile['practice'] as Raw)}..remove('sections'),
        };
        final oldPromise = V1Lesson.fromJson({
          ...gtrRaw,
          'explanation': [
            {
              'en': 'Each part must pass on its own; passed parts are kept.',
              'tr': 'Geçtiğin bölümler saklanır.',
            },
            ...(gtrRaw['explanation'] as List<dynamic>).skip(1),
          ],
        });
        expect(
          _promiseViolations({'gtr-s1-test': oldPromise}).join('\n'),
          contains('no flow'),
        );
        // A part-less test that promises nothing is clean.
        expect(
          _promiseViolations({'gtr-s1-test': V1Lesson.fromJson(gtrRaw)}),
          isEmpty,
        );
        // Part-by-part wording (O2-092-T2): one broken example per rule, on a
        // module gate and on a level test, plus the exemption of a lesson
        // that does have sections.
        Raw withText(Raw base, String field, String en, String tr) => {
          ...base,
          field: [
            {'en': en, 'tr': tr},
          ],
        };
        final gate =
            (jsonDecode(
                  File('content/v1/gtr/gtr-s2-m09-13.json').readAsStringSync(),
                )
                as Raw);
        const broken = {
          'kept': ('A passed part is kept.', 'Geçen bölüm saklanır.'),
          'retake-part': (
            'Then retake only that part.',
            'Sonra yalnız o bölümü dene.',
          ),
          'separate-sessions': (
            'Do the parts in separate sessions.',
            'Bölümleri ayrı oturumlarda yap.',
          ),
          'passes-on-its-own': (
            'Each part passes on its own.',
            'Her bölüm kendi başına geçer.',
          ),
        };
        expect(_partWordingViolations({'g': gate}), isEmpty);
        for (final e in broken.entries) {
          for (final base in [gate, gtrRaw]) {
            expect(
              _partWordingViolations({
                'x': withText(base, 'commonErrors', e.value.$1, e.value.$2),
              }).join('\n'),
              contains('[${e.key}]'),
              reason: '${e.key} on ${base['id']}',
            );
          }
        }
        // The Turkish half alone is enough.
        expect(
          _partWordingViolations({
            'x': withText(
              gate,
              'commonErrors',
              'Fine.',
              'Geçen bölüm saklanır.',
            ),
          }).join('\n'),
          contains('[kept]'),
        );
        // A lesson with sections keeps its right to the wording.
        expect(
          _partWordingViolations({
            'x': withText(ear, 'commonErrors', 'A passed part is kept.', 'x'),
          }),
          isEmpty,
        );
        // The independence rule: a track test given the other track's gate.
        final b = catalogs['gtr']!.unit('gtr-s4-test-b')!;
        final crossed = V1CourseUnit(
          id: 'gtr-s4-test-a',
          level: 4,
          module: null,
          track: 'a',
          lessons: b.lessons,
          requiredGateIds: b.requiredGateIds,
        );
        expect(
          _independenceViolations([crossed]).join('\n'),
          contains('belongs to track'),
        );
      },
    );
  });

  group('the seven module-gate exceptions', () {
    test('exactly gtr-s1-m01-08, ear-s1-m04-08, ear-s2-m05-06, ear-s2-m07-05, '
        'voc-s1-m01-09, pno-s1-m01-08, pno-s3-m12-07', () {
      expect(_exceptions.keys.toSet(), {
        'gtr-s1-m01-08',
        'ear-s1-m04-08',
        'ear-s2-m05-06',
        'ear-s2-m07-05',
        'voc-s1-m01-09',
        'pno-s1-m01-08',
        'pno-s3-m12-07',
      });
      for (final c in _courses) {
        expect(
          _exceptionViolations(catalogs[c]!, _exceptions),
          isEmpty,
          reason: c,
        );
      }
    });

    test('bites: a sixth, a missing one, a wrong reason', () {
      final ear = catalogs['ear']!;
      final fewer = {..._exceptions}..remove('ear-s2-m07-05');
      expect(
        _exceptionViolations(ear, fewer).join('\n'),
        contains('ear-s2-m07-05'),
      );
      final more = {
        ..._exceptions,
        'ear-s1-m01-06': (reason: 'invented', hasCheckpoint: false),
      };
      expect(
        _exceptionViolations(ear, more).join('\n'),
        contains('no longer a non-M! gate'),
      );
      final wrong = {
        ..._exceptions,
        'ear-s1-m04-08': (reason: 'claims a checkpoint', hasCheckpoint: true),
      };
      expect(
        _exceptionViolations(ear, wrong).join('\n'),
        contains('claims a checkpoint'),
      );
    });
  });
}
