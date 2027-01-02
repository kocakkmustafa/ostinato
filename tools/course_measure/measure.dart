// Measures note, beginning and rhythm recognition for the instruments of the
// coming courses. See README.md.
//
//   dart run tools/course_measure/measure.dart [--data DIR] [--out FILE]
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'recordings.dart';
import 'sounds.dart';
import 'trials.dart';

Map<String, Object> _notes(Iterable<Clip> Function() clips, Instrument i) => {
  for (final which in Judge.values)
    which.name: () {
      final score = NoteScore();
      for (final clip in clips()) {
        score.add(clip, which, i);
      }
      return score.toJson();
    }(),
};

/// Three lines of eight notes picked from [pool].
Map<String, Object?> _timing(List<List<double>> pool, Condition c) {
  final score = TimingScore();
  final rng = math.Random(5);
  for (var line = 0; line < 3; line++) {
    final picked = [for (var n = 0; n < 8; n++) pool[rng.nextInt(pool.length)]];
    final l = lineOf(picked, seed: 3 + line);
    score.add(hear(l.samples, c, seed: line + 1), l.attacks, l.beats);
  }
  return score.toJson();
}

Map<String, Object?> _slurred(Instrument i, Condition c) {
  final score = TimingScore();
  final rng = math.Random(9);
  const each = .5;
  final step = (each * sampleRate).round();
  final pre = (preRollSeconds * sampleRate).round();
  for (var line = 0; line < 3; line++) {
    final midis = <int>[];
    while (midis.length < 8) {
      final m = i.lowMidi + rng.nextInt(i.highMidi - i.lowMidi + 1);
      if (midis.isEmpty || m != midis.last) midis.add(m);
    }
    score.add(
      hear(
        [...List<double>.filled(pre, 0), ...slurred(i, midis, each)],
        c,
        seed: line + 1,
      ),
      [for (var n = 0; n < 8; n++) pre + n * step],
    );
  }
  return score.toJson();
}

Map<String, Object> measureMadeUp(Instrument i) => {
  'instrument': i.label,
  'source': 'made-up sound',
  'midi': [i.lowMidi, i.highMidi],
  for (final c in Condition.values)
    c.name: {
      'notes': _notes(() => [for (final m in i.notes) madeUpClip(i, m, c)], i),
      'timing': _timing([for (final m in i.notes) madeUpNote(i, m, .5)], c),
      if (!i.plucked) 'slurred': _slurred(i, c),
    },
};

Map<String, Object>? measureRecorded(
  Directory folder,
  Instrument i,
  String source,
) {
  final set = load(folder, i.lowMidi, i.highMidi);
  if (set.isEmpty) return null;
  return {
    'instrument': i.label,
    'source': source,
    'files': set.length,
    'midi': [
      set.map((r) => r.midi).reduce(math.min),
      set.map((r) => r.midi).reduce(math.max),
    ],
    for (final c in Condition.values)
      c.name: {
        'notes': _notes(() => set.map((r) => recordedClip(r, c)), i),
        'timing': _timing([for (final r in set) r.note], c),
      },
  };
}

String _share(num part, num whole) =>
    whole == 0 ? '-' : '${(100 * part / whole).round()} % ($part/$whole)';

/// The numbers as two Markdown tables.
String tables(List<Map<String, Object>> results) {
  final notes = StringBuffer(
    '| Instrument | Sound | Path | Judge | Right note accepted | '
    'Called different | Could not hear | of those, no beginning found '
    '| Wrong note accepted | Pitch right when told the beginning |\n'
    '|---|---|---|---|---|---|---|---|---|---|\n',
  );
  final timing = StringBuffer(
    '| Instrument | Sound | Path | Line | Beginnings found | Extra | '
    'Delay, median ms | Rhythm error, median / p90 ms |\n'
    '|---|---|---|---|---|---|---|---|\n',
  );
  for (final r in results) {
    for (final c in Condition.values) {
      final block = r[c.name]! as Map;
      final head = '| ${r['instrument']} | ${r['source']} | ${c.name} |';
      for (final which in Judge.values) {
        final s = (block['notes'] as Map)[which.name] as Map;
        notes.writeln(
          '$head ${which.name} | ${_share(s['correct'], s['notes'])} '
          '| ${s['calledDifferent']} | ${s['couldNotHear']} '
          '| ${s['noBeginning']} '
          '| ${_share(s['wrongAccepted'], s['wrongAsked'])} '
          '| ${_share(s['correctFromTruth'], s['notes'])} |',
        );
      }
      for (final kind in const ['timing', 'slurred']) {
        final t = block[kind] as Map?;
        if (t == null) continue;
        final error = t['rhythmErrorMedianMs'];
        timing.writeln(
          '$head ${kind == 'timing' ? 'separate' : 'slurred'} '
          '| ${_share(t['hit'], t['beginnings'])} '
          '| ${(t['found'] as int) - (t['hit'] as int)} '
          '| ${t['onsetBiasMs'] ?? '-'} '
          '| ${error == null ? '-' : '$error / ${t['rhythmErrorP90Ms']}'} |',
        );
      }
    }
  }
  return '## Notes\n\n$notes\n## Beginnings and rhythm\n\n$timing';
}

void main(List<String> args) {
  String? data, out;
  for (var a = 0; a < args.length; a += 2) {
    if (a + 1 >= args.length || !const ['--data', '--out'].contains(args[a])) {
      stderr.writeln('usage: measure.dart [--data DIR] [--out FILE.md]');
      exitCode = 64;
      return;
    }
    args[a] == '--data' ? data = args[a + 1] : out = args[a + 1];
  }
  final results = <Map<String, Object>>[
    for (final i in Instrument.values) measureMadeUp(i),
  ];
  if (data != null) {
    final recorded = [
      measureRecorded(
        Directory('$data/flute'),
        Instrument.flute,
        'TinySOL flute',
      ),
      // Bowed double bass: only the low pitches carry over to electric bass.
      measureRecorded(
        Directory('$data/contrabass'),
        Instrument.bass,
        'TinySOL contrabass, bowed',
      ),
    ];
    if (recorded.contains(null)) {
      stderr.writeln('no recordings in $data: run fetch_tinysol.py first');
      exitCode = 66;
      return;
    }
    results.addAll(recorded.nonNulls);
  }
  final text = tables(results);
  if (out == null) {
    stdout.writeln(text);
    return;
  }
  File(out).writeAsStringSync(
    '# Course measurement: numbers\n\n'
    'Written by `tools/course_measure/measure.dart`; do not edit by hand.\n\n'
    '$text',
  );
  File(out.replaceAll(RegExp(r'\.md$'), '.json')).writeAsStringSync(
    '${const JsonEncoder.withIndent(' ').convert(results)}\n',
  );
}
