// O2-116 (P2): four of the ten content rules of roadmap §4.6 had no broken
// example. Each rule here is a function that returns one line per violation;
// it is empty for the bundled lessons and names the broken example.
// The list of all rules with their tests: docs/gates/LESSON-RULES.md.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/course_access.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_practice_catalog.dart';

typedef Raw = Map<String, dynamic>;

Map<String, Raw> _read(String course) => {
  for (final f in Directory('content/v1/$course').listSync())
    if (f is File && f.path.endsWith('.json'))
      f.uri.pathSegments.last.replaceFirst('.json', ''):
          jsonDecode(f.readAsStringSync()) as Raw,
};

/// A copy of [files] with [edit] done on lesson [id].
Map<String, Raw> _broken(
  Map<String, Raw> files,
  String id,
  void Function(Raw lesson) edit,
) {
  final copy = jsonDecode(jsonEncode(files[id])) as Raw;
  edit(copy);
  return {...files, id: copy};
}

V1CourseCatalog _catalog(String course, Map<String, Raw> files) =>
    V1CourseCatalog([
      for (final j in files.values) V1Lesson.fromJson(j),
    ], course: course);

/// A unit nobody can open: one of its gates is missing, or needs the unit
/// itself, directly or over other units.
List<String> _unreachable(V1CourseCatalog catalog) {
  final open = <String>{};
  var grew = true;
  while (grew) {
    grew = false;
    for (final unit in catalog.units) {
      if (open.contains(unit.id)) continue;
      final ready = unit.requiredGateIds.every(
        (id) =>
            catalog.lesson(id) != null && open.contains(catalog.unitOf(id).id),
      );
      if (ready) grew = open.add(unit.id);
    }
  }
  return [
    for (final unit in catalog.units)
      if (!open.contains(unit.id)) '${unit.id}: nobody can open it',
  ];
}

/// A free lesson whose way leads over a paid one.
List<String> _paidOnTheFreeWay(V1CourseCatalog catalog) => [
  for (final unit in catalog.units)
    for (final lesson in unit.lessons)
      if (isFreeV1Lesson(lesson.id))
        for (final gate in {
          ...unit.requiredGateIds,
          ...lesson.lesson.prerequisites,
        })
          if (!isFreeV1Lesson(gate)) '${lesson.id}: needs the paid $gate',
];

double _length(String token) {
  const beats = {'w': 4.0, 'h': 2.0, 'q': 1.0, 'e': 0.5, 's': 0.25, 't': 1 / 3};
  if (token == 'ee') return 1;
  var out = 0.0;
  for (final part in token.split('~')) {
    if (part.isEmpty) continue; // `q~`: tied into the next bar
    final value = beats[part.replaceAll('r', '')[0]]!;
    out += part.contains('.') ? value * 1.5 : value;
  }
  return out;
}

final _rhythm = RegExp(r'^[whqest](?:[whqest.~]*)r?$');
final _pitch = RegExp(r'^[A-G][#b♯♭]?-?\d(?::([whqest.~r]+))?$');

/// A bar that is longer or shorter than the time signature says, in a line
/// the microphone judges. The parser moves on to the next bar line in silence,
/// so such a bar would be played with a hole nobody wrote. A line without a
/// time signature counts as 4/4, as the parser reads it; a pause that is meant
/// is written as a rest (`E2 qr hr`).
List<String> _barFaults(V1CourseCatalog catalog) {
  final out = <String>[];
  for (final l in catalog.lessons) {
    final line = l.lesson.practice.sequence;
    if (l.availability != V1LessonAvailability.measured || line == null) {
      continue;
    }
    final meter = RegExp(r'^\s*(\d+)/(\d+)\s*:\s*').firstMatch(line);
    final perBar = meter == null
        ? 4.0
        : int.parse(meter[1]!) * 4 / int.parse(meter[2]!);
    final bars = line.substring(meter?.end ?? 0).split('|');
    for (final bar in bars) {
      final tokens = bar.trim().split(RegExp(r'\s+'))
        ..removeWhere((t) => t.isEmpty || RegExp(r'^[×x]\d+$').hasMatch(t));
      if (tokens.isEmpty) continue;
      var sum = 0.0;
      for (final (i, t) in tokens.indexed) {
        final pitch = _pitch.firstMatch(t);
        // `Am h h`, `E5 ee`: a chord name, not a note (as the parser reads it).
        final named = i + 1 < tokens.length && _rhythm.hasMatch(tokens[i + 1]);
        if (named && (pitch == null ? !_rhythm.hasMatch(t) : t.endsWith('5'))) {
          continue;
        }
        if (pitch != null) {
          sum += pitch[1] == null ? 1 : _length(pitch[1]!);
        } else if (_rhythm.hasMatch(t)) {
          sum += _length(t);
        } else {
          out.add('${l.id}: cannot count "$t"');
        }
      }
      if ((sum - perBar).abs() > 1e-6) {
        out.add('${l.id}: "${bar.trim()}" has $sum beats of $perBar');
      }
    }
  }
  return out;
}

/// Notes the fingers do not fret in standard tuning, each with why.
const _special = {
  'gtr-s4-m19a-09': {'E6'}, // natural harmonic at fret 5 of string 1
  'gtr-s4-m19a-14': {'D2'}, // drop D: the lesson tunes string 6 down first
};

/// A note outside the strings: below the open low E or above fret 19.
List<String> _unplayable(V1CourseCatalog guitar) => [
  for (final l in guitar.lessons)
    if (l.availability == V1LessonAvailability.measured)
      for (final e in V1PracticeCatalog.scoreOf(l.lesson)?.events ?? const [])
        if (e.midi != null &&
            (e.midi! < 40 || e.midi! > 83) &&
            !(_special[l.id]?.contains(e.pitchName) ?? false))
          '${l.id}: ${e.pitchName} is not on the guitar',
];

void main() {
  final files = {for (final c in ostinatoV1FreeStages.keys) c: _read(c)};
  final catalogs = {
    for (final e in files.entries) e.key: _catalog(e.key, e.value),
  };

  for (final course in files.keys) {
    test('$course: the bundled lessons keep all four rules', () {
      final catalog = catalogs[course]!;
      expect(_unreachable(catalog), isEmpty);
      expect(_paidOnTheFreeWay(catalog), isEmpty);
      expect(_barFaults(catalog), isEmpty);
      if (course == 'gtr') expect(_unplayable(catalog), isEmpty);
    });
  }

  test('bites: a lesson nobody can reach', () {
    final broken = _broken(
      files['gtr']!,
      'gtr-s1-m03-01',
      (l) => l['prerequisites'] = ['gtr-s1-m04-01'],
    );
    expect(
      _unreachable(_catalog('gtr', broken)).join('\n'),
      contains('nobody can open it'),
    );
  });

  test('bites: a free lesson behind a paid one', () {
    final broken = _broken(
      files['gtr']!,
      'gtr-s1-m03-01',
      (l) => l['prerequisites'] = ['gtr-s2-m05-01'],
    );
    expect(
      _paidOnTheFreeWay(_catalog('gtr', broken)),
      contains('gtr-s1-m03-01: needs the paid gtr-s2-m05-01'),
    );
  });

  test('bites: a bar that is too short or too long', () {
    for (final line in [
      '4/4: q q q | q q q q',
      '3/4: q q q | h h',
      'E2 F2 G2 F2 E2 | E2 F2 G2 F2 E2',
      'E4 E5 hr', // E5 before a rhythm is a chord name, not a note
    ]) {
      final broken = _broken(
        files['gtr']!,
        'gtr-s1-m02-02',
        (l) => (l['practice'] as Raw)['sequence'] = line,
      );
      expect(
        _barFaults(_catalog('gtr', broken)),
        contains(startsWith('gtr-s1-m02-02: "')),
        reason: line,
      );
    }
  });

  test('bites: a note that is not on the guitar', () {
    for (final note in ['D2', 'C6']) {
      final broken = _broken(
        files['gtr']!,
        'gtr-s1-m02-02',
        (l) => (l['practice'] as Raw)['sequence'] = 'E2 $note E2 E2',
      );
      expect(
        _unplayable(_catalog('gtr', broken)),
        contains('gtr-s1-m02-02: $note is not on the guitar'),
      );
    }
  });
}
