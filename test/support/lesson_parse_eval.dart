// OST-068 R6 (O2-140): cases for the v1 lesson reader and the answer of the
// Dart code. The Rust half is `rust/parity/tests/r6_lesson.rs`.
import 'dart:convert';
import 'dart:typed_data';

import 'package:motion_content/motion_content.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/guitar_journey.dart' show GuitarText;

import 'listening_vectors.dart' show Json, jsonCopy;

/// Reads [bytes] with one of the three readers: `flat` (a lesson file as it is
/// today), `envelope` (a file already in the Core envelope form) or `old` (the
/// v1 rules without the envelope).
V1Lesson readLesson(String reader, Uint8List bytes) => switch (reader) {
  'flat' => V1Lesson.decode(bytes),
  'envelope' => V1Lesson.fromEnvelope(MotionLessonEnvelope.decode(bytes)),
  _ => V1Lesson.fromJson(jsonDecode(utf8.decode(bytes))),
};

/// `ok`, or the class of the error and its reason.
String outcome(String reader, Uint8List bytes) {
  try {
    readLesson(reader, bytes);
    return 'ok';
  } on ContentException catch (e) {
    return 'content ${e.error.code.name}';
  } on FormatException catch (e) {
    return 'format ${e.message}';
  } on ArgumentError catch (e) {
    return 'argument ${e.invalidValue}';
  } on TypeError {
    return 'type';
  }
}

/// The input of a case: raw `bytes`, `text` as `[piece, count]` pairs, or a
/// base with `edits` (`[path, value]` sets, `[path]` deletes).
Uint8List caseBytes(Json bases, Json c) {
  if (c['bytes'] case final List<dynamic> raw) {
    return Uint8List.fromList(raw.cast<int>());
  }
  if (c['text'] case final List<dynamic> pieces) {
    return utf8.encode(
      [
        for (final p in pieces.cast<List<dynamic>>())
          (p[0] as String) * (p[1] as int),
      ].join(),
    );
  }
  return utf8.encode(jsonEncode(editedBase(bases, c)));
}

Object? editedBase(Json bases, Json c) {
  final root = <String, dynamic>{'': jsonCopy(bases[c['base']])};
  for (final edit in (c['edits'] as List).cast<List<dynamic>>()) {
    final path = ['', ...edit[0] as List];
    dynamic at = root;
    for (final key in path.take(path.length - 1)) {
      at = at[key];
    }
    if (edit.length == 1) {
      (at as Map).remove(path.last);
    } else {
      at[path.last] = edit[1];
    }
  }
  return root[''];
}

/// A lesson written back as a flat file, optional fields only when present.
Json lessonJson(V1Lesson l) {
  final p = l.practice;
  return {
    'id': l.id,
    'title': _text(l.title),
    'goal': _text(l.goal),
    'explanation': _texts(l.explanation),
    'referenceAudio': {
      'kinds': l.referenceAudio.kinds,
      'brief': ?_text(l.referenceAudio.brief),
    },
    'practice': {
      'measurement': p.measurement,
      'engineSteps': p.engineSteps,
      'task': _text(p.task),
      'sequence': ?p.sequence,
      'tempo': ?_tempo(p.tempo),
      'pass': {
        'levelDefault': p.pass.levelDefault,
        'text': ?_text(p.pass.text),
        'minCorrect': ?p.pass.minCorrect,
      },
      'drill': ?_drill(p.drill),
      if (p.alternative case final a?)
        'alternative': {'drill': _drill(a.drill), 'source': a.source},
      'clap': ?_clap(p.clap),
      if (p.sections.isNotEmpty)
        'sections': [
          for (final s in p.sections)
            {
              'title': _text(s.title),
              'kind': s.kind.name,
              'required': s.required,
              'source': s.source,
              'drill': ?_drill(s.drill),
              'clap': ?_clap(s.clap),
              'sequence': ?s.sequence,
              if (s.hands case final h?)
                'hands': {'right': ?h.right, 'left': ?h.left},
              'line': ?_line(s.line),
              'tempo': ?_tempo(s.tempo),
              if (s.items.isNotEmpty) 'items': _texts(s.items),
              if (s.goBack.isNotEmpty) 'goBack': s.goBack,
            },
        ],
      if (p.hands case final h?) 'hands': {'right': ?h.right, 'left': ?h.left},
      'line': ?_line(p.line),
      if (p.goBack.isNotEmpty) 'goBack': p.goBack,
      if (p.withoutCamera case final w?)
        'withoutCamera': {
          'hide': w.hide,
          'task': _text(w.task),
          'goal': ?_text(w.goal),
        },
      if (l.programme case final p?)
        'programme': {
          'stage': p.stage,
          'week': p.week,
          'session': p.session,
          'sessionsPerWeek': p.sessionsPerWeek,
          if (p.sessionMinutes case (final low, final high))
            'sessionMinutes': [low, high],
          'block': ?p.block,
        },
    },
    'fallback': l.fallback.name,
    'safety': l.safety,
    'prerequisites': l.prerequisites,
    'selfCheck': _texts(l.selfCheck),
    'commonErrors': [
      for (final e in l.commonErrors)
        {'error': _text(e.error), 'fix': _text(e.fix)},
    ],
    'adaptation': _text(l.adaptation),
    'repertoire': ?l.repertoire,
    'legacy': ?l.legacy,
    'minutes': l.minutes,
    'expertPending': l.expertPending,
  };
}

Json? _text(GuitarText? t) => t == null ? null : {'en': t.en, 'tr': t.tr};
List<Json?> _texts(List<GuitarText> all) => [for (final t in all) _text(t)];
Json? _line(V1KeyLine? l) => l == null
    ? null
    : {
        'form': l.form.name,
        'bars': l.bars,
        'lines': l.lines,
        'derivedFrom': l.derivedFrom,
      };
Json? _tempo(V1Tempo? t) =>
    t == null ? null : {'open': t.open, 'target': t.target};
Json? _drill(V1Drill? d) =>
    d == null ? null : {'type': d.type, 'count': d.count, 'params': d.params};
Json? _clap(V1ClapLines? c) => c == null
    ? null
    : {
        'values': c.values,
        'bars': c.bars,
        'lines': c.lines,
        'tempo': _tempo(c.tempo),
        'ties': c.ties,
        'derivedFrom': c.derivedFrom,
      };

/// An envelope lesson in the flat form of today.
Json toFlat(Json envelope) => {
  ...envelope,
  ...(envelope['extensions'] as Json)['music'] as Json,
}..removeWhere((k, _) => const {'extensions', 'course', 'level'}.contains(k));

/// The flat [source] with its defaults written out, as [lessonJson] gives it.
/// Today's reader drops a field `extensions` of a flat file.
Json withDefaults(Json source) {
  final all = jsonCopy(source)
    ..remove('extensions')
    ..removeWhere((_, v) => v == null);
  void tidy(Json m) {
    m.removeWhere((k, v) => v == null || (k != 'values' && _isEmptyList(v)));
    if (m['clap'] case final Map<dynamic, dynamic> clap) clap['ties'] ??= false;
    if (m['line'] case final Map<dynamic, dynamic> line) {
      line.putIfAbsent('lines', () => 1);
    }
  }

  (all['referenceAudio'] as Json).removeWhere((_, v) => v == null);
  final practice = all['practice'] as Json;
  tidy(practice);
  (practice['pass'] as Json).removeWhere((_, v) => v == null);
  (practice['withoutCamera'] as Json?)?.removeWhere((_, v) => v == null);
  for (final s in (practice['sections'] as List? ?? const []).cast<Json>()) {
    tidy(s);
    s['required'] ??= s['kind'] != 'selfCheck';
  }
  return all;
}

bool _isEmptyList(Object? v) => v is List && v.isEmpty;

// ---------------------------------------------------------------------------
// The cases.

Json _t(String s) => {'en': s, 'tr': '$s ğ'};
List<Json> _many(int n) => [for (var i = 0; i < n; i++) _t('t$i')];
List<Json> _errors(int n) => [
  for (var i = 0; i < n; i++) {'error': _t('e$i'), 'fix': _t('f$i')},
];

const _tempo90 = {'open': 60, 'target': 90};
const _drill8 = {
  'type': 'note_name',
  'count': 8,
  'params': {
    'range': ['C4', 'G4'],
    'deep': {'on': true, 'none': null},
  },
};
const _keyLine = {
  'form': 'rightHand',
  'bars': 8,
  'derivedFrom': 'five fingers',
};
final _ownPart = <String, Object?>{
  'title': _t('part'),
  'kind': 'selfCheck',
  'required': false,
  'source': 'task',
  'items': _many(1),
};
const _clapBlock = {
  'values': ['quarter', 'eighthPair'],
  'bars': 2,
  'lines': 4,
  'tempo': _tempo90,
  'derivedFrom': 'task',
};

Json _flat(String id, Json practice, String fallback) => {
  'id': id,
  'title': _t('title'),
  'goal': _t('goal'),
  'explanation': _many(3),
  'referenceAudio': {
    'kinds': ['S'],
  },
  'practice': {
    'task': _t('task'),
    'pass': {'levelDefault': true},
    ...practice,
  },
  'fallback': fallback,
  'safety': ['Ç'],
  'prerequisites': <String>[],
  'selfCheck': _many(3),
  'commonErrors': _errors(1),
  'adaptation': _t('adaptation'),
  'minutes': 8,
  'expertPending': true,
};

/// A flat lesson in the form of the Core envelope.
Json toEnvelope(Json flat) {
  const music = {
    'referenceAudio', 'practice', 'fallback', 'repertoire', 'legacy', //
  };
  final id = flat['id'] as String;
  return {
    for (final e in flat.entries)
      if (!music.contains(e.key)) e.key: e.value,
    'extensions': {
      'music': {
        'course': id.substring(0, 3),
        'level': int.parse(id[5]),
        for (final e in flat.entries)
          if (music.contains(e.key)) e.key: e.value,
      },
    },
  };
}

Json lessonBases() {
  final plain = _flat('gtr-s1-m01-01', {
    'measurement': ['M'],
    'engineSteps': ['A1'],
    'sequence': 'E4 F4',
    'tempo': _tempo90,
  }, 'selfCheck');
  final section = {'title': _t('part'), 'source': 'task'};
  return {
    'plain': plain,
    // A lesson of a new course: its programme place inside `practice`.
    'course': _flat('uke-s1-m01-01', {
      'measurement': ['M'],
      'engineSteps': ['A2', 'A3'],
      'sequence': 'C4 D4',
      'tempo': _tempo90,
      'programme': {
        'stage': 1,
        'week': 1,
        'session': 2,
        'sessionsPerWeek': 3,
        'sessionMinutes': [10, 15],
        'block': 'technique',
      },
    }, 'selfCheck'),
    'drill': _flat('ear-s2-m03b-04', {
      'measurement': ['D', 'Ö'],
      'engineSteps': ['A0'],
      'drill': _drill8,
    }, 'noEngine'),
    'sing': _flat('ear-s1-m02-05', {
      'measurement': ['M'],
      'engineSteps': ['A5'],
      'alternative': {'drill': _drill8, 'source': 'task'},
    }, 'selfCheck'),
    'clap': _flat('ear-s1-m01-06', {
      'measurement': ['M'],
      'engineSteps': ['A3'],
      'clap': _clapBlock,
    }, 'selfCheck'),
    'test': _flat('ear-s1-test', {
      'measurement': ['M!'],
      'engineSteps': ['A3', 'A5'],
      'sections': [
        {...section, 'kind': 'drill', 'drill': _drill8},
        {...section, 'kind': 'clap', 'clap': _clapBlock},
        {...section, 'kind': 'clap', 'sequence': 'q q', 'tempo': _tempo90},
        {...section, 'kind': 'selfCheck', 'items': _many(1)},
        {
          ...section,
          'kind': 'keys',
          'hands': {'right': 'C4 D4', 'left': 'hr'},
          'sequence': 'C4 D4',
          'tempo': _tempo90,
        },
        {...section, 'kind': 'keys', 'line': _keyLine, 'tempo': _tempo90},
      ],
    }, 'held'),
    'camera': _flat('gtr-s1-m01-07', {
      'measurement': ['K'],
      'engineSteps': ['A7'],
    }, 'camera'),
    'envelope': toEnvelope(plain),
  };
}

/// Every case with the answers of the Dart code.
List<Json> buildLessonCases(Json bases) {
  final cases = <Json>[];
  void add(Json c, List<String> readers) {
    final bytes = caseBytes(bases, c);
    final answers = {for (final r in readers) r: outcome(r, bytes)};
    // The old path starts after the JSON text: it has no answer of its own
    // for text the strict reader refuses.
    const text = {'content parse', 'content duplicateJsonKey'};
    if (text.contains(answers['flat'])) answers.remove('old');
    cases.add({...c, 'expect': answers});
  }

  void edit(String base, String id, List<List<Object?>> edits) => add({
    'id': '$base: $id',
    'base': base,
    'edits': edits,
  }, base == 'envelope' ? ['envelope'] : ['flat', 'old']);

  /// One case for each value at [path].
  void values(String base, List<Object> path, List<Object?> all) {
    for (final (i, v) in all.indexed) {
      edit(base, '${path.join('.')} #$i', [
        [path, v],
      ]);
    }
  }

  edit('course', 'no programme', [
    [
      ['practice', 'programme'],
    ],
  ]);
  edit('course', 'one explanation point', [
    [
      ['explanation'],
      [_t('only')],
    ],
  ]);
  edit('course', 'no common error', [
    [
      ['commonErrors'],
      <Object>[],
    ],
  ]);
  edit('course', 'stage 0 as module m00', [
    [
      ['id'],
      'uke-s1-m00-01',
    ],
    [
      ['practice', 'programme', 'stage'],
      0,
    ],
  ]);
  for (final (field, all) in <(String, List<Object?>)>[
    ('stage', [null, 0, 2, 5, '1']),
    ('week', [null, 0, 52, 53]),
    ('session', [null, 0, 3, 4]),
    ('sessionsPerWeek', [null, 0, 8]),
    (
      'sessionMinutes',
      [
        10,
        [10],
        [15, 10],
        [0, 10],
        [10, 91],
      ],
    ),
    ('block', ['', 3]),
    ('extra', [1]),
  ]) {
    values('course', ['practice', 'programme', field], all);
  }

  void missing(String base, List<Object> at, Iterable<String> keys) {
    for (final k in keys) {
      edit(base, 'no ${[...at, k].join('.')}', [
        [
          [...at, k],
        ],
      ]);
    }
  }

  void text(String id, List<List<Object>> pieces) =>
      add({'id': 'text: $id', 'text': pieces}, ['flat']);

  for (final base in bases.keys) {
    edit(base, 'as it is', []);
    edit(base, 'unknown field', [
      [
        ['extra'],
        1,
      ],
    ]);
  }
  final plain = bases['plain'] as Json;
  missing('plain', [], plain.keys);
  missing('plain', ['practice'], (plain['practice'] as Json).keys);

  const notText = [null, 5, '', ' \t\n', '  ﻿', <Object>[]];
  values('plain', [], [null, 1, 'x', <Object>[], <String, Object>{}]);
  values(
    'plain',
    ['id'],
    [
      ...notText,
      for (final id in [
        'gtr-s1-m01-02', 'voc-s4-m10a-99', 'pno-s3-m02b-00', 'ear-s2-test',
        'gtr-s2-test-a', 'gtr-s2-test-b', 'gtr-s2-test-c', 'gtr-s2-tests',
        'gtr-s0-m01-01', 'gtr-s5-m01-01', 'gtr-s9-m01-01', 'gtr-s12-m01-01',
        'gtr-s1-m1-01', 'gtr-s1-m001-01', 'gtr-s1-m01c-01', 'gtr-s1-m01ab-01',
        'gtr-s1-m01-1', 'gtr-s1-m01-001', 'gtr-s1-m01', 'gtr-s1-', 'gtr-s1',
        'GTR-s1-m01-01', 'dru-s1-m01-01', ' gtr-s1-m01-01', 'gtr-s1-m01-01 ',
        'gtr-s1-m01-01\n', 'gtr-s1-m٠١-01', '-s1-m01-01', 'gtr-s-s1-m01-01', //
      ])
        id,
    ],
  );
  values(
    'plain',
    ['practice', 'hands'],
    [
      null, 'x', <Object>[], <String, Object>{}, {'both': 'E4'}, //
      {'right': 'E4 F4'}, {'left': 'C3:h'}, {'right': 'E4 F4', 'left': 'C3:h'},
      {'right': ' '}, {'right': 5}, {'right': 'E4 F4', 'left': null},
    ],
  );
  edit('plain', 'hands without a sequence', [
    [
      ['practice', 'sequence'],
    ],
    [
      ['practice', 'hands'],
      {'right': 'E4 F4'},
    ],
  ]);
  for (final key in ['title', 'goal', 'adaptation']) {
    values(
      'plain',
      [key],
      [
        null, 'x', <String, Object>{}, {'en': 'a'}, {'tr': 'a'}, //
        {'en': 'a', 'tr': 'b', 'de': 'c'}, {'en': 'a', 'tr': ' '},
        {'en': 1, 'tr': 'b'},
      ],
    );
  }
  values(
    'plain',
    ['explanation'],
    [
      null, 'x', [for (var i = 0; i < 3; i++) 'x'], //
      for (final n in [0, 2, 3, 6, 7]) _many(n),
    ],
  );
  values(
    'plain',
    ['minutes'],
    [
      null, '8', true, 8.0, -1, 0, 1, 2, 30, 31, //
    ],
  );
  values('plain', ['expertPending'], [null, 0, 'true', false]);
  values(
    'plain',
    ['prerequisites'],
    [
      null, 'gtr-s1-m01-01', [1], [''], ['x'], ['gtr-s1-m01-01'], //
      ['gtr-s1-m01-01', 'gtr-s5-m01-01'],
    ],
  );
  values(
    'plain',
    ['safety'],
    [
      null, 'Ç', <String>[], ['G1'], ['Ç', 'X9'], ['Ç', 5], ['Ç', ''], //
      ['Ç', 'G1', 'G2', 'G3', 'V1', 'V2', 'V3', 'V4', 'V5', 'P1', 'P2', 'E1'],
    ],
  );
  values(
    'plain',
    ['selfCheck'],
    [
      null,
      'x',
      ['x'],
      _many(0),
      _many(6),
    ],
  );
  values(
    'drill',
    ['selfCheck'],
    [
      for (final n in [2, 5, 6]) _many(n),
    ],
  );
  values(
    'plain',
    ['commonErrors'],
    [
      null, 'x', <String, Object>{}, [1], //
      [
        {'error': _t('e')},
      ],
      [
        {'error': _t('e'), 'fix': _t('f'), 'more': 1},
      ],
      [
        {'error': _t('e'), 'fix': 'f'},
      ],
      for (final n in [0, 3, 4]) _errors(n),
    ],
  );
  for (final key in ['repertoire', 'legacy']) {
    values('plain', [key], [...notText, 'piece']);
  }
  values(
    'plain',
    ['extensions'],
    [
      null,
      1,
      {'music': <String, Object>{}},
    ],
  );

  values(
    'plain',
    ['referenceAudio'],
    [
      null, 'S', <String, Object>{}, //
      {'kinds': 'S'},
      {'kinds': <String>[]},
      {
        'kinds': ['S', 'SE', 'DR', 'KL'],
        'brief': _t('b'),
      },
      {
        'kinds': ['MP3'],
      },
      {
        'kinds': [1],
      },
      {
        'kinds': ['S'],
        'brief': null,
      },
      {
        'kinds': ['S'],
        'brief': {'en': 'a'},
      },
      {
        'kinds': ['S'],
        'url': 'x',
      },
    ],
  );

  // Measurement, engine steps and fallback belong together.
  void practice(
    String base,
    List<Object?> measurement,
    List<Object?> steps, [
    Object? fallback,
  ]) => edit(base, '$measurement $steps $fallback', [
    [
      ['practice', 'measurement'],
      measurement,
    ],
    [
      ['practice', 'engineSteps'],
      steps,
    ],
    if (fallback != null)
      [
        ['fallback'],
        fallback,
      ],
  ]);
  practice('plain', [], ['A1']);
  practice('plain', ['M'], []);
  practice('plain', ['M', 'X'], ['A1']);
  practice('plain', ['M'], ['A1', 'A8']);
  practice('plain', ['M', 1], ['A1']);
  practice('plain', ['M'], ['A0']);
  practice('plain', ['M'], ['A0', 'A1']);
  practice('plain', ['Ö'], ['A1'], 'noEngine');
  practice('plain', ['Ö'], ['A0', 'A1'], 'noEngine');
  practice('plain', ['Ö'], ['A0'], 'noEngine');
  practice('plain', ['Ö'], ['A0'], 'camera');
  practice('plain', ['D'], ['A0'], 'noEngine');
  practice('plain', ['MIDI'], ['A6'], 'noEngine');
  practice('plain', ['K'], ['A7'], 'camera');
  practice('plain', ['K', 'M'], ['A7', 'A2'], 'selfCheck');
  practice('plain', ['M', 'M~'], ['A6p', 'A4'], 'experimental');
  practice('plain', ['M', 'M~', 'M!'], ['A1'], 'held');
  practice('plain', ['M', 'M~', 'M!'], ['A1'], 'experimental');
  practice('drill', ['M'], ['A1'], 'selfCheck');
  practice('drill', ['M!'], ['A1'], 'held');
  practice('drill', ['D', 'M'], ['A1'], 'selfCheck');
  practice('sing', ['M'], ['A1']);
  practice('sing', ['M'], ['A1', 'A5']);
  practice('clap', ['M'], ['A3', 'A1']);
  practice('clap', ['M!'], ['A3'], 'held');
  practice('clap', ['M~'], ['A3'], 'experimental');
  practice('test', ['M'], ['A3', 'A5'], 'selfCheck');
  values(
    'plain',
    ['fallback'],
    [
      ...notText, 'held', 'SelfCheck', 'selfcheck', 'nothing', //
    ],
  );

  values('plain', ['practice'], [null, 'x', <String, Object>{}]);
  values(
    'plain',
    ['practice', 'task'],
    [
      null,
      'x',
      {'en': 'a'},
    ],
  );
  values('plain', ['practice', 'sequence'], notText);
  for (final at in <(String, List<Object>)>[
    ('plain', ['practice', 'tempo']),
    ('clap', ['practice', 'clap', 'tempo']),
    ('test', ['practice', 'sections', 2, 'tempo']),
  ]) {
    values(at.$1, at.$2, [
      null, 90, {'open': 60}, //
      for (final (open, target) in [
        (30, 240), (29, 240), (30, 241), (90, 90), (90, 89), //
      ])
        {'open': open, 'target': target},
      {'open': '60', 'target': 90},
      {'open': 60, 'target': 90, 'step': 1},
    ]);
  }
  values(
    'plain',
    ['practice', 'pass'],
    [
      null, true, <String, Object>{}, {'levelDefault': 1}, //
      {'levelDefault': false},
      {'levelDefault': false, 'text': null},
      {'levelDefault': false, 'text': _t('rule')},
      {'levelDefault': false, 'text': 'rule'},
      {'levelDefault': true, 'minCorrect': null},
      {'levelDefault': true, 'minCorrect': 0},
      {'levelDefault': true, 'minCorrect': 1},
      {'levelDefault': true, 'minCorrect': '1'},
      {'levelDefault': true, 'minCorrect': 0, 'text': 'rule'},
      {'levelDefault': true, 'max': 1},
    ],
  );
  for (final at in <(String, List<Object>)>[
    ('drill', ['practice', 'drill']),
    ('sing', ['practice', 'alternative', 'drill']),
    ('test', ['practice', 'sections', 0, 'drill']),
  ]) {
    values(at.$1, at.$2, [
      null, 'x', <String, Object>{}, {..._drill8, 'seed': 1}, //
      for (final n in [null, '8', 0, 1, 40, 41]) {..._drill8, 'count': n},
      for (final p in [null, 1, <Object>[], <String, Object>{}])
        {..._drill8, 'params': p},
      for (final n in [null, '', 'guess']) {..._drill8, 'type': n},
    ]);
  }
  values('drill', ['practice', 'drill', 'type'], V1Drill.types.toList());
  values(
    'sing',
    ['practice', 'alternative'],
    [
      null, 'x', {'drill': _drill8}, {'drill': _drill8, 'source': ' '}, //
    ],
  );
  for (final at in <(String, List<Object>)>[
    ('clap', ['practice', 'clap']),
    ('test', ['practice', 'sections', 1, 'clap']),
  ]) {
    values(at.$1, at.$2, [
      null, 'x', <String, Object>{}, {..._clapBlock, 'swing': 1}, //
      for (final v in [
        null, 'quarter', <String>[], ['half', 'triplet'], [1], //
        V1ClapLines.valueNames.toList(),
      ])
        {..._clapBlock, 'values': v},
      for (final n in [null, '2', 0, 1, 4, 5]) {..._clapBlock, 'bars': n},
      for (final n in [null, '2', 0, 1, 8, 9]) {..._clapBlock, 'lines': n},
      for (final b in [null, 1, true, false]) {..._clapBlock, 'ties': b},
      {..._clapBlock, 'derivedFrom': ''},
    ]);
  }
  edit('clap', 'with a sequence', [
    [
      ['practice', 'sequence'],
      'q q',
    ],
  ]);
  edit('clap', 'with an empty sequence', [
    [
      ['practice', 'sequence'],
      '',
    ],
  ]);

  for (final base in ['plain', 'clap', 'test']) {
    values(
      base,
      ['practice', 'line'],
      [
        null, 'x', <String, Object>{}, _keyLine, //
        for (final f in V1KeyForm.values) {..._keyLine, 'form': f.name},
        for (final n in [null, '2', 0, 1, 8, 9]) {..._keyLine, 'lines': n},
      ],
    );
  }
  for (final (name, tempo, sequence) in [
    ('without a tempo', null, null),
    ('with a tempo', _tempo90, null),
    ('with a written line', _tempo90, 'q'),
  ]) {
    edit('plain', 'a made line $name', [
      [
        ['practice', 'line'],
        _keyLine,
      ],
      [
        ['practice', 'tempo'],
        tempo,
      ],
      [
        ['practice', 'sequence'],
        sequence,
      ],
    ]);
  }

  const sections = ['practice', 'sections'];
  values('test', sections, [
    null,
    'x',
    <String, Object>{},
    <Object>[],
    [1],
    // O2-116 P3: every part the learner's own check, also with questions; a
    // part somebody judges among them needs to be required.
    [_ownPart, _ownPart],
    [
      _ownPart,
      {..._ownPart, 'drill': _drill8},
    ],
    for (final required in [false, true])
      [
        _ownPart,
        {..._ownPart, 'kind': 'drill', 'drill': _drill8, 'required': required}
          ..remove('items'),
      ],
    [
      _ownPart,
      {..._ownPart, 'clap': _clapBlock},
    ],
  ]);
  values('plain', sections, ['x', <Object>[]]);
  for (var i = 0; i < 6; i++) {
    final at = [...sections, i];
    missing('test', at, ['title', 'kind', 'source']);
    values(
      'test',
      [...at, 'kind'],
      [null, 'song', 'drill', 'clap', 'keys', 'selfCheck'],
    );
    values('test', [...at, 'required'], [null, 1, true, false]);
    values('test', [...at, 'sequence'], [null, '', 'q']);
    values(
      'test',
      [...at, 'items'],
      [
        null,
        'x',
        <Object>[],
        ['x'],
        _many(2),
      ],
    );
    values(
      'test',
      [...at, 'hands'],
      [
        null, 'x', <String, Object>{}, {'right': 'C4'}, {'left': ''}, //
        {'right': 'C4', 'left': 'C3', 'feet': 'C2'},
      ],
    );
    values(
      'test',
      [...at, 'line'],
      [
        null, 'x', <String, Object>{}, _keyLine, {..._keyLine, 'seed': 1}, //
        for (final f in [null, '', 'waltz', 'namedKeys', 'leadSheet'])
          {..._keyLine, 'form': f},
        for (final n in [null, '8', 0, 2, 4, 6, 16, 20])
          {..._keyLine, 'bars': n},
        for (final n in [null, '2', 0, 1, 2, 8, 9]) {..._keyLine, 'lines': n},
        {..._keyLine, 'derivedFrom': ' '},
      ],
    );
    // The third part has its tempo cases above.
    if (i != 2) values('test', [...at, 'tempo'], [null, _tempo90]);
    values('test', [...at, 'title'], ['x']);
    values('test', [...at, 'source'], [' ']);
  }
  edit('test', 'named keys without a tempo', [
    [
      [...sections, 5, 'line', 'form'],
      'namedKeys',
    ],
    [
      [...sections, 5, 'tempo'],
      null,
    ],
  ]);
  edit('test', 'nothing required', [
    for (final i in const [0, 1, 2, 4, 5])
      [
        [...sections, i, 'required'],
        false,
      ],
  ]);

  // O2-096: the way back to a lesson, and the page without the camera.
  values(
    'plain',
    ['practice', 'goBack'],
    [
      null,
      'gtr-s1-m01-02',
      <Object>[],
      [1],
      [''],
      ['x'],
      ['gtr-s1-m01-01'],
      ['voc-s1-m01-02'],
      ['gtr-s1-m01-02', 'gtr-s1-m01-02'],
      ['gtr-s1-m01-02', 'gtr-s2-m01-01'],
    ],
  );
  values(
    'test',
    [...sections, 0, 'goBack'],
    [
      null,
      <Object>[],
      ['ear-s1-m01-01'],
      ['ear-s1-test'],
      ['gtr-s1-m01-01'],
    ],
  );
  final task = _t('without');
  values(
    'camera',
    ['practice', 'withoutCamera'],
    [
      null,
      'x',
      <String, Object>{},
      {
        'hide': [0],
      },
      {'task': task},
      for (final hide in [
        null,
        '0',
        <Object>[],
        [-1],
        ['0'],
        [1.0],
        [0, 0],
        [0],
        [0, 1],
        [3],
        [0, 1, 2],
      ])
        {'hide': hide, 'task': task},
      {
        'hide': [0],
        'task': task,
        'goal': _t('aim'),
      },
      {
        'hide': [0],
        'task': task,
        'goal': null,
      },
      {
        'hide': [0],
        'task': 'x',
      },
      {
        'hide': [0],
        'task': task,
        'goal': 'x',
      },
      {
        'hide': [0],
        'task': task,
        'more': 1,
      },
    ],
  );
  edit('plain', 'without camera on a microphone lesson', [
    [
      ['practice', 'withoutCamera'],
      {
        'hide': [0],
        'task': task,
      },
    ],
  ]);
  edit('plain', 'way back before task', [
    [
      ['practice', 'task'],
      {'en': 'a'},
    ],
    [
      ['practice', 'goBack'],
      <Object>[],
    ],
  ]);
  edit('camera', 'way back before the camera page', [
    [
      ['practice', 'goBack'],
      ['voc-s1-m01-02'],
    ],
    [
      ['practice', 'withoutCamera'],
      {
        'hide': [9],
        'task': task,
      },
    ],
  ]);

  // Two faults at once: the first rule in order gives the reason.
  edit('plain', 'practice before explanation', [
    [
      ['practice', 'engineSteps'],
      ['A9'],
    ],
    [
      ['explanation'],
      _many(1),
    ],
  ]);
  edit('plain', 'explanation before safety', [
    [
      ['explanation'],
      _many(1),
    ],
    [
      ['safety'],
      ['G1'],
    ],
  ]);
  edit('plain', 'safety before errors before prerequisites', [
    [
      ['prerequisites'],
      ['x'],
    ],
    [
      ['commonErrors'],
      _errors(0),
    ],
    [
      ['safety'],
      ['G1'],
    ],
  ]);
  edit('plain', 'kinds before title', [
    [
      ['title'],
      {'en': 'a'},
    ],
    [
      ['referenceAudio', 'kinds'],
      ['X'],
    ],
  ]);
  edit('plain', 'task before pass', [
    [
      ['practice', 'task'],
      {'en': 'a'},
    ],
    [
      ['practice', 'pass'],
      {'levelDefault': false},
    ],
  ]);
  edit('drill', 'drill before task', [
    [
      ['practice', 'task'],
      {'en': 'a'},
    ],
    [
      ['practice', 'drill', 'count'],
      99,
    ],
  ]);

  const music = ['extensions', 'music'];
  final envelope = bases['envelope'] as Json;
  missing('envelope', [], envelope.keys);
  missing('envelope', ['extensions'], ['music']);
  missing('envelope', music, (envelope['extensions']['music'] as Json).keys);
  values('envelope', ['extensions'], [null, 1, <String, Object>{}]);
  values('envelope', music, [null, 1, <String, Object>{}]);
  values('envelope', [...music, 'course'], [null, '', 'voc', 1]);
  values('envelope', [...music, 'level'], [null, '1', 0, 2, 9]);
  values('envelope', [...music, 'extra'], [1]);
  values('envelope', ['practice'], [plain['practice']]);
  values('envelope', ['minutes'], [0, 1, 2, 30, 31]);
  values('envelope', ['id'], ['x', 'voc-s1-m01-01', 'gtr-s2-m01-01']);
  for (final key in ['repertoire', 'legacy']) {
    values('envelope', [...music, key], [null, '', 'piece']);
  }
  for (final other in [1, <String, Object>{}]) {
    edit('envelope', 'another extension $other', [
      [
        ['extensions', 'dance'],
        other,
      ],
    ]);
  }
  edit('envelope', 'only another extension', [
    [
      ['extensions'],
      {'dance': <String, Object>{}},
    ],
  ]);

  // The text itself.
  final whole = jsonEncode(plain);
  text('byte order mark', [
    ['﻿', 1],
    [whole, 1],
  ]);
  text('two byte order marks', [
    ['﻿', 2],
    [whole, 1],
  ]);
  text('text after the lesson', [
    [whole, 1],
    [' x', 1],
  ]);
  text('cut off', [
    [whole.substring(0, whole.length - 1), 1],
  ]);
  text('duplicate field', [
    [whole.replaceFirst('{', '{"minutes":5,'), 1],
  ]);
  text('duplicate field by escape', [
    [whole.replaceFirst('{', r'{"min\u0075tes":5,'), 1],
  ]);
  for (final escaped in [
    r'a\b\f\n\r\t', r'\/\"\\', r'\u0041\u011F\u011f\u0000', //
    r'\ud83d\ude00', '😀',
  ]) {
    text('goal $escaped', [
      [whole.replaceFirst('"en":"goal"', '"en":"$escaped"'), 1],
    ]);
  }
  for (final s in [
    '', ' ', '[', '[1,]', '{"a":1,}', '{a:1}', '{"a" 1}', '[1 2]', 'nul', //
    'nulll', 'True', '[01]', '[-]', '[-0]', '[1.5]', '[1e3]', '[+1]', '[.5]',
    '[9223372036854775807]', '[9223372036854775808]',
    '[-9223372036854775808]', '[-9223372036854775809]', '// x\n{}', "{'a':1}",
    '"a\nb"', '"a\tb"', r'"\x"', r'"\u12"', r'"\u12g4"', r'"\u+123"',
    r'"😀"',
    r'"\ud83d\ude00"',
    r'"\ud83d"',
    r'"\ud83dx"',
    r'"\ud83dA"',
    r'"\ud83d\u0041"',
    r'"\ud83d\n"',
    r'"\ud83d\ud83d"',
    r'"\ude00"', r'"\u0000"', '"abc', ' {}', '\u000b{}', '{}\u0000',
    '{"":1,"":2}', '{"a":{"b":1,"b":2}}', //
  ]) {
    text(jsonEncode(s), [
      [s, 1],
    ]);
  }
  for (final n in [16, 17]) {
    text('$n lists deep', [
      ['[', n],
      [']', n],
    ]);
    text('$n objects deep', [
      ['{"a":', n - 1],
      ['{}', 1],
      ['}', n - 1],
    ]);
  }
  for (final n in [16384, 16385]) {
    text('$n characters', [
      ['"', 1],
      ['ğ', n],
      ['"', 1],
    ]);
  }
  for (final n in [8192, 8193]) {
    text('$n pairs of units', [
      ['"', 1],
      ['😀', n],
      ['"', 1],
    ]);
    text('$n entries', [
      ['[', 1],
      ['1,', n - 1],
      ['1]', 1],
    ]);
  }
  for (final n in [128, 129]) {
    text('$n fields', [
      [
        jsonEncode({for (var i = 0; i < n; i++) '$i': i}),
        1,
      ],
    ]);
  }
  for (final n in [1048574, 1048575]) {
    text('${n + 2} bytes', [
      [' ', n],
      ['{}', 1],
    ]);
  }
  for (final (id, bytes) in <(String, List<int>)>[
    ('lone continuation', [34, 0x80, 34]),
    ('cut sequence', [34, 0xc4]),
    ('overlong', [34, 0xc0, 0xaf, 34]),
    ('surrogate', [34, 0xed, 0xa0, 0x80, 34]),
    ('beyond Unicode', [34, 0xf4, 0x90, 0x80, 0x80, 34]),
    ('UTF-16', [0xff, 0xfe, 123, 0, 125, 0]),
    ('half byte order mark', [0xef, 0xbb, 123, 125]),
  ]) {
    add({'id': 'bytes: $id', 'bytes': bytes}, ['flat']);
  }
  return cases;
}
