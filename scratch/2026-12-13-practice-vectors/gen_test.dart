// Vektör üretici (yalnız scratch): girdiler elle seçilir, beklenen çıktı Dart'tan.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../test/support/practice_pure_eval.dart';

Json run(
  String marks, {
  int bpm = 50,
  int open = 50,
  int target = 60,
  bool completed = true,
  bool loop = false,
  bool wait = false,
  bool targetOnly = false,
  int? minCorrect,
  double? minAccuracy,
}) => {
  'marks': marks,
  'bpm': bpm,
  'open': open,
  'target': target,
  'completed': completed,
  'loop': loop,
  'wait': wait,
  'target_only': targetOnly,
  'min_correct': minCorrect,
  'min_accuracy': minAccuracy,
};

void main() {
  test('gen', () {
    final cases = <Json>[];
    void add(String id, String kind, Json input) {
      cases.add({'id': id, 'kind': kind, 'input': input});
    }

    var n = 0;
    void sc(String seq, {bool p = false}) => add(
      'score-${(++n).toString().padLeft(2, '0')}',
      'score_parse',
      {'sequence': seq, 'power_chord_labels': p},
    );

    for (final s in [
      'E2 F2 G2 F2 | E2 F2 G2 F2',
      'E2:h C4:e. D4:s',
      'Bb3 F#3 A♭2 C♯4',
      '4/4: q q ee q | h h',
      '3/4: q q q | h q',
      '6/8: q. q.',
      '5/8: q q',
      '7/8: q q',
      '12/8: q. q. q. q.',
      '13/4: q',
      '0/4: q',
      '4/3: q',
      '2/2: w',
      ' 3/4 : q q q',
      '3/4:q',
      '3/4: 3/4: q',
      '123/4: q',
      'Am h hr',
      'A7 q',
      'Dsus4 h',
      'Cmaj7/E q',
      'G/B q',
      'Bb q',
      'Em7 q',
      'F#m q',
      'X q',
      'C',
      '1-2-3-2-1',
      "b3 #4 5' 5, 3:e b7,:h",
      '♭3 ♯4',
      '1:q-2:e-3:s',
      "5,, 5''",
      '10 2',
      '99999999999999999999',
      '1- 2',
      '-1',
      'q~ | q',
      'h~q',
      'q qr q',
      'q~ q q',
      'q~ qr q',
      'q.r h.',
      'q~r',
      'ee',
      'ee~',
      'ee ee q',
      'C4:s C4:t C4:t C4:t',
      'E2 F2 ×3',
      'E2 F2 | G2 x2',
      'q ×0',
      'q ×100',
      'q ×99',
      'C4:w | D4:w',
      '',
      '   ',
      '4/4:',
      '|||',
      'foo',
      'H2',
      'E10',
      'C4:x',
      'C4:',
      'C4:.',
      'E2:r',
      'q..',
      'q~~q',
      'E-1',
      'C-1',
      'G9',
      'G#9',
      'Ab-1',
      'Cb-1',
      'E2 q',
      ' E2   F2 ',
      'E2\tF2',
      'E2 F2',
      'E2 | | F2',
    ]) {
      sc(s);
    }
    sc('E5 ee ee', p: true);
    sc('E5 ee ee');
    sc('E5 h.', p: true);
    sc('E5:h q', p: true);
    sc('A5', p: true);
    sc('E5 F2', p: true);
    sc('Bb5 e e', p: true);

    var m = 0;
    for (final (seq, f, t) in [
      ('E2 F2 G2 F2 | E2 F2 G2 F2', 0.0, 4.0),
      ('E2 F2 G2 F2 | E2 F2 G2 F2', 2.5, 5.0),
      ('E2 F2 G2 F2 | E2 F2 G2 F2', 8.0, 9.0),
      ('q q ee q | h h', 0.0, 0.0),
      ('3/4: q q q | q q q', 3.0, 6.0),
    ]) {
      add('startingin-${++m}', 'score_starting_in', {
        'sequence': seq,
        'from': f,
        'to': t,
      });
    }

    var g = 0;
    for (final (midi, tuning, mf) in <(int, List<int>?, int?)>[
      (64, null, null),
      (40, null, null),
      (45, null, null),
      (59, null, null),
      (60, null, null),
      (72, null, null),
      (83, null, null),
      (84, null, null),
      (39, null, null),
      (50, null, null),
      (44, <int>[62, 57, 52, 47, 42, 38], null),
      (70, null, 12),
      (64, null, 0),
    ]) {
      add('tab-${++g}', 'guitar_tab_position', {
        'midi': midi,
        'tuning': tuning,
        'max_fret': mf,
      });
    }
    var mn = 0;
    for (final midi in [0, 12, 40, 61, 69, 127, -1]) {
      add('midiname-${++mn}', 'midi_name', {'midi': midi});
    }
    var br = 0;
    for (final (a, b) in [(0, 0), (1, 1), (0, 5), (-3, 0), (1, 0), (2, 9)]) {
      add('barrange-${++br}', 'bar_range', {
        'sequence': 'E2 F2 G2 F2 | E2 F2 G2 F2',
        'first_bar': a,
        'last_bar': b,
      });
    }

    var t = 0;
    for (final (o, tg, b, d) in <(int, int, int?, int?)>[
      (50, 60, null, null),
      (50, 60, 55, 5),
      (50, 60, 10, 5),
      (50, 60, 500, 5),
      (50, 60, 72, 5),
      (50, 60, 24, -100),
      (60, 60, null, 5),
      (70, 60, null, null),
      (10, 10, null, null),
      (20, 20, null, null),
      (100, 100, 40, 1),
      (80, 100, 120, null),
      (50, 800, null, null),
      (100, 250, 301, 3),
      (30, 45, 18, null),
      (45, 45, 45, 0),
    ]) {
      add('tempo-${++t}', 'tempo', {
        'open': o,
        'target': tg,
        'bpm': b,
        'delta': d,
      });
    }

    var l = 0;
    void ld(Json extra, Json r) {
      final input = {'open': 50, 'target': 60, 'free_tempo': false, ...extra};
      input['run'] = r;
      add('ladder-${++l}', 'ladder', input);
    }

    ld({}, run('cccccccc'));
    ld({}, run('ccdcdccc'));
    ld({}, run('cccccccc', bpm: 55));
    ld({}, run('cccccccc', bpm: 58));
    ld({}, run('cccccccc', bpm: 60));
    ld({}, run('cccccccc', bpm: 66));
    ld({}, run('ccddddcc', bpm: 60));
    ld({}, run('cccccccc', loop: true));
    ld({}, run('cccccccc', wait: true));
    ld({}, run('cccccccc', completed: false));
    ld({}, run('ccccuuuu'));
    ld({}, run('uuuuuuuu'));
    ld({}, run('cccccccc', minCorrect: 9));
    ld({}, run('cccccccc', targetOnly: true));
    ld({'free_tempo': true}, run('cccccccc'));
    ld({'open': 60, 'target': 60}, run('cccccccc', open: 60, bpm: 60));
    ld(
      {'direct': true, 'available': true, 'enabled': false},
      run('cccccccc'),
    );
    ld({'direct': true, 'available': false, 'enabled': true}, run('cccccccc'));
    ld({'direct': true, 'available': true, 'step': 10}, run('cccccccc'));
    ld({
      'direct': true,
      'available': true,
      'step': 10,
    }, run('cccccccc', bpm: 55));
    ld({'direct': true, 'available': true, 'enabled': null}, run('cccdcccc'));

    add('rhythm-tables', 'rhythm_tables', {});
    var r = 0;
    for (final (cal, w, offs, probes) in <(bool, int, List<double>, List<double>)>[
      (true, 90, [0, 50, -89, 91, -91, 90], [90, -90, 90.5]),
      (false, 75, [10, 20, 30], [0, 25, 85, -65]),
      (false, 60, [-30, 100, 40, 41], [0]),
      (false, 50, [], [0, 50, 51]),
      (true, 50, [], [-50, 50.0000001]),
      (false, 90, [200, 100], [150, 250]),
    ]) {
      add('session-${++r}', 'rhythm_session', {
        'calibrated': cal,
        'window_ms': w,
        'offsets': offs,
        'probes': probes,
      });
    }
    Json oc(int i, String mark, {String? reason, double? tm, double? off}) => {
      'event_index': i,
      'bar': i ~/ 4,
      'pass': 0,
      'mark': mark,
      'reason': reason,
      'timing_ms': tm,
      'offset_ms': off,
    };
    add('remark-1', 'rhythm_remark', {
      'calibrated': false,
      'window_ms': 75,
      'offsets_pre': [10.0, 20.0, 30.0, 120.0],
      'outcomes': [
        oc(0, 'correct', off: 10, tm: 0),
        oc(1, 'differentNote', off: 120, tm: 100),
        oc(2, 'couldNotHear', reason: 'noAttack'),
        oc(3, 'correct', off: 95, tm: 5),
      ],
    });
    add('remark-2', 'rhythm_remark', {
      'calibrated': true,
      'window_ms': 60,
      'offsets_pre': [999.0],
      'outcomes': [
        oc(0, 'differentNote', off: 61, tm: 61),
        oc(1, 'correct', off: -60, tm: -60),
        oc(2, 'couldNotHear', reason: 'skipped', tm: 3),
      ],
    });
    add('remark-3', 'rhythm_remark', {
      'calibrated': false,
      'window_ms': 90,
      'offsets_pre': <double>[],
      'outcomes': [oc(0, 'correct', off: 5)],
    });
    add('remark-4', 'rhythm_remark', {
      'calibrated': false,
      'window_ms': 50,
      'offsets_pre': [1.0, 2.0],
      'outcomes': <Json>[],
    });
    for (final (i, v) in [
      [5.0],
      [3.0, 1.0, 2.0],
      [4.0, 1.0, 3.0, 2.0],
      [-1.5, 2.25],
      [0.1, 0.2, 0.3, 0.7],
    ].indexed) {
      add('median-${i + 1}', 'median_of', {'values': v});
    }
    add('marks', 'marks', {});

    final out = <Json>[];
    for (final c in cases) {
      final input = Map<String, dynamic>.of(c['input'] as Json);
      if (c['kind'] == 'ladder') input['gate'] = ladderGate(input);
      out.add({
        'id': c['id'],
        'kind': c['kind'],
        'input': input,
        'expect': evaluate(c['kind'] as String, input),
      });
    }
    final doc = {
      'version': 1,
      'note':
          'OST-068 R6 dilim 2: Dart <-> Rust pratik saf kume vektorleri. '
          'Beklenen cikti Dart uygulamasindan uretilmistir.',
      'cases': out,
    };
    File(
      'rust/parity/fixtures/practice_pure.v1.json',
    ).writeAsStringSync('${const JsonEncoder.withIndent(' ').convert(doc)}\n');
    // ignore: avoid_print
    print('cases: ${out.length}');
  });
}
