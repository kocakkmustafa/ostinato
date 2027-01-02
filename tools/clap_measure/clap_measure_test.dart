// Measures how well claps and taps are heard. See README.md.
//
//   CLAP_DATA=/some/dir CLAP_OUT=docs/research/clap-measure/numbers.md \
//     flutter test tools/clap_measure/clap_measure_test.dart
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/practice/loop/practice_marks.dart';

import 'rig.dart';
import 'sounds.dart';

const quarters = '4/4: q q q q | q q q q';
const eighths = '4/4: ee ee ee ee | ee ee ee ee';
const withRests = '4/4: q qr q qr | q qr q qr';

/// A steady lag, as an unmeasured phone would add, and the hand's own scatter.
const lagMs = 80.0, scatterMs = 20.0;

final class Score {
  int asked = 0, heard = 0;
  final List<double> errorsMs = [];

  String get heardShare => share(heard, asked);
  double get bias => percentile(errorsMs, .5);
  double get spread =>
      percentile([for (final e in errorsMs) (e - bias).abs()], .9);
  String get timing =>
      errorsMs.isEmpty ? '- | -' : '${bias.round()} | ${spread.round()}';
}

String share(int part, int whole) =>
    whole == 0 ? '-' : '${(100 * part / whole).round()} % ($part/$whole)';

double percentile(List<double> values, double p) {
  if (values.isEmpty) return double.nan;
  final s = List.of(values)..sort();
  return s[((s.length - 1) * p).round()];
}

/// Runs of [sequence]; every event gets one hit, the next of [hits]. Without
/// [lines] there are enough runs for 48 events and for every hit.
Future<Score> hearing(
  List<Hit> hits, {
  String sequence = quarters,
  int bpm = 60,
  int? lines,
  Room room = const Room(),
}) async {
  final score = Score();
  final rng = math.Random(11);
  var next = 0;
  final events = beatsOf(sequence).length;
  final runs = lines ?? (math.max(48, hits.length) / events).ceil();
  for (var line = 0; line < runs; line++) {
    final beats = beatsOf(sequence);
    final offsets = [
      for (final _ in beats) lagMs + (rng.nextDouble() * 2 - 1) * scatterMs,
    ];
    final r = await run(
      sequence,
      [
        for (var i = 0; i < beats.length; i++)
          (
            beat: beats[i],
            offsetMs: offsets[i],
            hit: hits[next++ % hits.length],
          ),
      ],
      bpm: bpm,
      room: room,
    );
    for (final o in r.outcomes) {
      score.asked++;
      if (!r.heard(o)) continue;
      score.heard++;
      score.errorsMs.add(o.offsetMs! - offsets[o.eventIndex]);
    }
  }
  return score;
}

List<double> beatsOf(String sequence) => sequence == eighths
    ? [for (var i = 0; i < 16; i++) i * .5]
    : [for (var i = 0; i < 8; i++) i * 1.0];

/// Runs where two of eight hits are off by the level's window plus 60 ms.
Future<List<Object>> verdicts(List<Hit> hits, int level, num noiseDb) async {
  const window = {1: 90, 2: 75, 3: 60, 4: 50};
  var on = 0, onRight = 0, off = 0, offRight = 0, passed = 0;
  const lines = 6;
  final rng = math.Random(23);
  var next = 0;
  for (var line = 0; line < lines; line++) {
    final late = {2, 5};
    final offsets = [
      for (var i = 0; i < 8; i++)
        lagMs +
            (rng.nextDouble() * 2 - 1) * scatterMs +
            (late.contains(i)
                ? (line.isEven ? 1 : -1) * (window[level]! + 60)
                : 0),
    ];
    final r = await run(
      quarters,
      [
        for (var i = 0; i < 8; i++)
          (
            beat: i * 1.0,
            offsetMs: offsets[i],
            hit: hits[next++ % hits.length],
          ),
      ],
      level: level,
      room: Room(noiseDb: noiseDb),
    );
    for (final o in r.outcomes) {
      if (!r.heard(o)) continue;
      if (late.contains(o.eventIndex)) {
        off++;
        if (o.mark == PracticeMark.differentNote) offRight++;
      } else {
        on++;
        if (o.mark == PracticeMark.correct) onRight++;
      }
    }
    if (r.summary.gate.passed) passed++;
  }
  return [share(onRight, on), share(offRight, off), '$passed/$lines'];
}

Future<String> measure(Map<String, List<Hit>> sets) async {
  final out = StringBuffer(
    '# Clap and tap measurement: numbers\n\n'
    'Written by `tools/clap_measure/clap_measure_test.dart`; do not edit by '
    'hand. Delay and scatter are in ms: delay = median of (time the app took) '
    'minus (true start), scatter = 90th percentile of the distance from that '
    'median. Unless a table says otherwise: 60 BPM, quarter notes, room noise '
    '-50 dBFS, click -20 dBFS and hit peak -12 dBFS at the microphone.\n',
  );
  void table(String title, String head) => out.write(
    '\n## $title\n\n$head\n${'|---' * (head.split('|').length - 2)}|\n',
  );

  table('Room noise', '| Sound | Noise dBFS | Heard | Delay | Scatter |');
  for (final e in sets.entries) {
    for (final db in const [-70, -50, -40, -30, -20]) {
      final s = await hearing(e.value, room: Room(noiseDb: db));
      out.writeln('| ${e.key} | $db | ${s.heardShare} | ${s.timing} |');
    }
  }

  table(
    'Quiet hits',
    '| Sound | Hit peak dBFS | Noise dBFS | Heard | Delay | Scatter |',
  );
  for (final e in sets.entries) {
    for (final db in const [-24, -30, -36, -42]) {
      for (final noise in const [-70, -50]) {
        final s = await hearing(
          e.value,
          room: Room(hitDb: db, noiseDb: noise),
        );
        out.writeln(
          '| ${e.key} | $db | $noise | ${s.heardShare} | ${s.timing} |',
        );
      }
    }
  }

  table('Tempo and eighth notes', '| Sound | Line | Heard | Delay | Scatter |');
  for (final e in sets.entries) {
    for (final (label, line, bpm) in const [
      ('quarters 100', quarters, 100),
      ('eighths 60', eighths, 60),
      ('eighths 80', eighths, 80),
      ('eighths 100', eighths, 100),
    ]) {
      final s = await hearing(e.value, sequence: line, bpm: bpm);
      out.writeln('| ${e.key} | $label | ${s.heardShare} | ${s.timing} |');
    }
  }

  table(
    'Click level with hits',
    '| Sound | Noise dBFS | Click at microphone | Heard | Delay | Scatter |',
  );
  for (final e in sets.entries) {
    for (final db in const [-50, -30]) {
      for (final click in const <num?>[null, -20, -6, 0]) {
        final s = await hearing(
          e.value,
          room: Room(noiseDb: db, clickDb: click),
        );
        out.writeln(
          '| ${e.key} | $db | ${click == null ? 'none' : '$click dBFS'} '
          '| ${s.heardShare} | ${s.timing} |',
        );
      }
    }
  }

  table(
    'Nobody claps',
    '| Noise dBFS | Click at microphone | Beats taken as heard |',
  );
  for (final db in const [-70, -50, -30, -20]) {
    for (final click in const <num?>[null, -20, -6, 0]) {
      var asked = 0, heard = 0;
      for (var i = 0; i < 4; i++) {
        final r = await run(
          quarters,
          const [],
          room: Room(noiseDb: db, clickDb: click),
        );
        asked += r.outcomes.length;
        heard += r.outcomes.where(r.heard).length;
      }
      out.writeln(
        '| $db | ${click == null ? 'none' : '$click dBFS'} '
        '| ${share(heard, asked)} |',
      );
    }
  }

  table(
    'Verdicts (2 of 8 hits off by the window plus 60 ms; 6 runs)',
    '| Sound | Noise dBFS | Level | On-time hits counted on time '
        '| Off hits counted off | Runs passed (6 of 8 on time) |',
  );
  for (final e in sets.entries) {
    for (final db in const [-50, -30]) {
      for (final level in const [1, 2, 3, 4]) {
        final v = await verdicts(e.value, level, db);
        out.writeln(
          '| ${e.key} | $db | $level | ${v[0]} | ${v[1]} | ${v[2]} |',
        );
      }
    }
  }

  table(
    'Clapping without listening to the beat (hits at an even pace, 6 runs)',
    '| Sound | One hit every | Level | Runs passed | On time, share of beats |',
  );
  for (final e in sets.entries) {
    for (final everyMs in const [170, 330, 730]) {
      for (final level in const [1, 2, 3, 4]) {
        var passed = 0, asked = 0, right = 0, next = 0;
        for (var line = 0; line < 6; line++) {
          final r = await run(quarters, [
            for (var t = line * 47; t < 8500; t += everyMs)
              (
                beat: -.5,
                offsetMs: t.toDouble(),
                hit: e.value[next++ % e.value.length],
              ),
          ], level: level);
          asked += r.outcomes.length;
          right += r.outcomes
              .where((o) => o.mark == PracticeMark.correct)
              .length;
          if (r.summary.gate.passed) passed++;
        }
        out.writeln(
          '| ${e.key} | $everyMs ms | $level | $passed/6 '
          '| ${share(right, asked)} |',
        );
      }
    }
  }
  table(
    'A line with rests (a hit on every beat, the rests too; 6 runs)',
    '| Sound | Level | Runs passed | Written notes on time |',
  );
  for (final e in sets.entries) {
    for (final level in const [1, 2, 3, 4]) {
      var passed = 0, asked = 0, right = 0, next = 0;
      for (var line = 0; line < 6; line++) {
        final r = await run(withRests, [
          for (var beat = 0; beat < 8; beat++)
            (
              beat: beat * 1.0,
              offsetMs: lagMs,
              hit: e.value[next++ % e.value.length],
            ),
        ], level: level);
        asked += r.outcomes.length;
        right += r.outcomes.where((o) => o.mark == PracticeMark.correct).length;
        if (r.summary.gate.passed) passed++;
      }
      out.writeln('| ${e.key} | $level | $passed/6 | ${share(right, asked)} |');
    }
  }
  return out.toString();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('licence record', () {
    test('every sound has a licence that allows commercial use', () {
      final sounds = soundRecord();
      expect(sounds, isNotEmpty);
      expect({for (final s in sounds) s['id']}.length, sounds.length);
      for (final s in sounds) {
        for (final key in const ['id', 'kind', 'name', 'author', 'url']) {
          expect(s[key], isNotEmpty, reason: '${s['id']}: $key');
        }
        expect(
          s['licence'],
          anyOf(contains('publicdomain/zero/1.0'), contains('/by/3.0')),
          reason: '${s['id']}',
        );
      }
    });
  });

  test('a clean run is heard where it was played', () async {
    final s = await hearing(madeUp('clap'), lines: 1);
    expect(s.heard, 8);
    expect(s.bias.abs(), lessThan(30));
  });

  test('silence is not heard', () async {
    final r = await run(quarters, const []);
    expect(r.outcomes.where(r.heard), isEmpty);
  });

  final data = Platform.environment['CLAP_DATA'];
  final target = Platform.environment['CLAP_OUT'];
  test(
    'measurement',
    () async {
      final sets = <String, List<Hit>>{
        for (final (kind, label) in const [
          ('clap', 'hand clap'),
          ('table', 'knock on wood or table'),
          ('drum', 'hand drum'),
        ]) ...{
          '$label, recorded': recorded(data!, kind),
          '$label, made up': madeUp(kind),
        },
      };
      File(target!).writeAsStringSync(await measure(sets));
    },
    skip: data == null || target == null ? 'set CLAP_DATA and CLAP_OUT' : false,
    timeout: const Timeout(Duration(minutes: 90)),
  );
}
