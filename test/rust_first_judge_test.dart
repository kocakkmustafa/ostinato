// O2-168: the Rust judge first, the Dart judge behind it. Closed today; a
// failing bridge never costs the learner an answer; the decision script says
// yes only to whole and good measurements.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart'
    show ExternalLibrary;
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/ostinato_release_policy.dart';
import 'package:ostinato/app/practice/loop/practice_judge.dart';
import 'package:ostinato/app/practice/loop/practice_marks.dart';
import 'package:ostinato/app/practice/loop/rust_first_judge.dart';
import 'package:ostinato/app/practice/loop/rust_note_judge.dart';
import 'package:ostinato/src/rust/frb_generated.dart';
import 'package:ostinato_audio/ostinato_audio.dart';

import '../tool/judge_compare/bench.dart';
import 'practice_session_test.dart' show Rig, chunk, hz, performance, rate;
import 'support/rust_host_library.dart';

const _define = 'OSTINATO_RUST_JUDGE';
const _rustSays = NoteJudgement(PracticeMark.correct, attackIndex: 1);
const _dartSays = NoteJudgement(PracticeMark.correct, attackIndex: 2);

Future<void> _loadHost() => RustLib.init(
  externalLibrary: ExternalLibrary.open(rustHostLibraryPath('ostinato_native')),
);

Future<TimedRustJudgement> _good(NoteJudgeRequest _) async =>
    (answer: _rustSays, loadUs: 0, callUs: 0);

Future<NoteJudgement> _dart(NoteJudgeRequest _) async => _dartSays;

void main() {
  final request = benchCases().first.request;

  group('closed today', () {
    test('the live controller keeps its own Dart judge', () {
      expect(ostinatoRustNoteJudge, isFalse);
      expect(kRustJudgeTrial, isFalse);
      expect(rustFirstAnalyzer(), isNull);
      final open = rustFirstAnalyzer(open: true);
      expect(open, isNotNull);
      expect(rustFirstAnalyzer(open: true), open, reason: 'one for the app');
    });

    test('a release build ignores the define and nothing sets it', () {
      expect(
        File('lib/app/practice/loop/rust_first_judge.dart').readAsStringSync(),
        contains(
          'const bool kRustJudgeTrial =\n'
          "    !kReleaseMode && bool.fromEnvironment('$_define');",
        ),
      );
      final r = Process.runSync('git', ['grep', '--untracked', '-lF', _define]);
      expect(const LineSplitter().convert(r.stdout as String).toSet(), {
        'docs/release/FEATURE-INVENTORY-2.0.md',
        'lib/app/practice/loop/rust_first_judge.dart',
        'test/rust_first_judge_test.dart',
        'tool/desk/desk.py',
        'tool/judge_compare/README.md',
      });
    });
  });

  group('when it is open', () {
    test('the Rust answer counts and Dart is not asked', () async {
      final j = RustFirstJudge(
        rust: _good,
        dart: (_) => fail('Dart was asked'),
      );
      expect(await j.analyze(request), same(_rustSays));
      expect((j.fallbacks, j.closed), (0, false));
    });

    for (final (name, broken)
        in <(String, Future<TimedRustJudgement> Function(NoteJudgeRequest))>[
          ('throws at once', (_) => throw StateError('no library')),
          ('fails later', (_) => Future.error(const FormatException('x'))),
        ]) {
      test('a bridge that $name: Dart answers, asked three times', () async {
        var asked = 0;
        final j = RustFirstJudge(
          rust: (r) {
            asked++;
            return broken(r);
          },
          dart: _dart,
        );
        for (var i = 0; i < 6; i++) {
          expect(await j.analyze(request), same(_dartSays));
        }
        expect((asked, j.fallbacks, j.closed), (3, 6, true));
      });
    }

    test('blown and lowest bass notes are Dart\'s, and no failure', () async {
      final j = RustFirstJudge(
        rust: (_) => fail('the bridge was asked'),
        dart: _dart,
      );
      for (final r in [
        NoteJudgeRequest(
          samples: request.samples,
          sampleRate: request.sampleRate,
          kind: request.kind,
          expectedMidi: 72,
          expectedIndex: request.expectedIndex,
          searchFrom: request.searchFrom,
          searchTo: request.searchTo,
          analysisMs: request.analysisMs,
          config: const JudgeConfig(sustainedTone: true),
        ),
        NoteJudgeRequest(
          samples: request.samples,
          sampleRate: request.sampleRate,
          kind: request.kind,
          expectedMidi: 28,
          expectedIndex: request.expectedIndex,
          searchFrom: request.searchFrom,
          searchTo: request.searchTo,
          analysisMs: request.analysisMs,
        ),
      ]) {
        expect(await j.analyze(r), same(_dartSays));
      }
      expect((j.fallbacks, j.closed), (0, false));
    });

    test('single failures between good answers do not close it', () async {
      var asked = 0;
      final j = RustFirstJudge(
        rust: (r) => (++asked).isOdd ? _good(r) : throw StateError('one note'),
        dart: _dart,
      );
      for (var i = 0; i < 12; i++) {
        expect(
          await j.analyze(request),
          same(i.isEven ? _rustSays : _dartSays),
        );
      }
      expect((asked, j.fallbacks, j.closed), (12, 6, false));
    });

    test('a bridge that never answers costs one wait only', () async {
      var asked = 0;
      final j = RustFirstJudge(
        rust: (_) {
          asked++;
          return Completer<TimedRustJudgement>().future;
        },
        dart: _dart,
        answerLimit: const Duration(milliseconds: 20),
      );
      for (var i = 0; i < 4; i++) {
        expect(await j.analyze(request), same(_dartSays));
      }
      expect((asked, j.fallbacks, j.closed), (1, 4, true));
    });

    test('"wait for me" hears a note played while the bridge hangs', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final limitUs = RustFirstJudge().answerLimit.inMicroseconds;
      final audio = performance(12, {});
      var t = 0;
      int? answerAt;
      void Function()? answer;
      final rig = Rig(
        'E2 F2',
        sound: false,
        // The first question hangs for the whole limit, then Dart answers it.
        analyzer: (r) {
          if (answerAt != null) return Future.value(judgeNote(r));
          answerAt = t + limitUs;
          final note = SyntheticString.pluck(
            f0Hz: hz(40),
            sampleRate: rate,
            seconds: .95,
            seed: 1,
          );
          final at = (t + 100000) * rate ~/ 1000000;
          for (var i = 0; i < note.length; i++) {
            audio[at + i] += note[i];
          }
          final late = Completer<NoteJudgement>();
          answer = () => late.complete(judgeNote(r));
          return late.future;
        },
      )..controller.waitMode = true;
      final c = rig.controller;
      await c.start();
      for (var i = 0; c.outcomes.isEmpty && t < 11000000; i++) {
        rig.channel.pushChunk(
          audio.sublist(i * chunk, (i + 1) * chunk),
          sampleRate: rate,
          tNativeUs: t,
        );
        t += 100000;
        rig.localUs = t;
        await pumpEventQueue();
        if (answerAt != null && t >= answerAt!) {
          answer?.call();
          answer = null;
          await pumpEventQueue();
        }
        c.tick();
        await pumpEventQueue();
      }
      expect(answerAt, isNotNull);
      expect(c.outcomes.single.mark, PracticeMark.correct);
      expect(t, lessThan(answerAt! + 1000000), reason: 'without a second try');
      await c.stop();
      await rig.close();
    });

    test('an error of the Dart judge is not hidden', () {
      final j = RustFirstJudge(
        rust: (_) => throw StateError('rust'),
        dart: (_) => throw const FormatException('dart'),
      );
      expect(j.analyze(request), throwsFormatException);
    });

    test('the real Rust judge gives the Dart answer on every bench case, '
        'and so does the way without a library', () async {
      final real = RustFirstJudge(
        rust: (r) => judgeNoteInRustOffMain(r, loader: _loadHost),
        dart: (_) => fail('the bridge failed'),
        answerLimit: const Duration(minutes: 1),
      );
      final broken = RustFirstJudge(
        rust: (r) => judgeNoteInRustOffMain(
          r,
          loader: () => throw StateError('no library'),
        ),
      );
      for (final c in benchCases()) {
        final want = judgeNote(c.request);
        for (final j in [real, broken]) {
          expect(
            judgementDifference(want, await j.analyze(c.request)),
            isEmpty,
            reason: c.name,
          );
        }
      }
      expect((real.fallbacks, broken.fallbacks), (0, benchCases().length));
    });
  });

  group('the decision script', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('judge_decide'));
    tearDown(() => dir.deleteSync(recursive: true));

    (int, String) decide(List<String> android, List<String> ios) {
      final args = <String>[];
      for (final (name, texts) in [('android', android), ('ios', ios)]) {
        if (texts.isEmpty) continue;
        args.add('--$name');
        for (final (i, text) in texts.indexed) {
          final f = File('${dir.path}/$name$i.txt')..writeAsStringSync(text);
          args.add(f.path);
        }
      }
      final r = Process.runSync('python3', [
        '-B',
        'tool/judge_compare/decide.py',
        ...args,
      ]);
      return (r.exitCode, '${r.stdout}${r.stderr}');
    }

    final android = _log('android');
    final ios = _log('ios');

    test('says yes only when everything was measured and is good', () {
      final (code, out) = decide([android], [ios]);
      expect(code, 0, reason: out);
      expect(out, contains('YES'));
    });

    for (final (name, a, i) in [
      ('a slower Rust', _log('android', rustUs: 1200), ios),
      ('one very slow Rust note', _log('android', slowest: 500000), ios),
      ('one case much slower', _log('android', slowCase: true), ios),
      ('growing memory', _log('android', grownMb: 11), ios),
      ('another answer in the bench', android, _log('ios', diff: true)),
      ('another answer in a lesson', _log('android', liveDiff: 1), ios),
      ('an answer too late', _log('android', lateUs: 1000000), ios),
      ('a failure in a lesson', android, _log('ios', liveFailed: 1)),
    ]) {
      test('$name is a no', () {
        final (code, out) = decide([a], [i]);
        expect(code, 1, reason: out);
        expect(out, contains('NO: the Dart judge stays first.'));
      });
    }

    for (final (name, a, i) in [
      ('nothing', <String>[], <String>[]),
      ('no iPhone log', [android], <String>[]),
      ('times of a debug build', [_log('android', build: 'debug')], [ios]),
      ('too few practised notes', [_log('android', live: 39)], [ios]),
      ('the sides swapped', [ios], [android]),
      ('a cut bench', [android.split('\n').take(9).join('\n')], [ios]),
      ('a short bench', [_log('android', rounds: 39)], [ios]),
      ('a deaf bench', [_log('android', benchMark: 'couldNotHear')], [ios]),
      ('two bench runs', [android, _log('android', run: 2)], [ios]),
      ('two bench runs in one file', ['$android\n$android'], [ios]),
      ('silence', [_log('android', mark: 'couldNotHear')], [ios]),
      ('one lesson for both', [android], [_bench('ios'), _lesson('android')]),
      (
        'the same lesson twice',
        [
          _bench('android'),
          _lesson('android', live: 20),
          _lesson('android', live: 20),
        ],
        [ios],
      ),
      ('a hang in the lesson', [_log('android', skipped: 1)], [ios]),
      (
        'a question without an answer',
        [_bench('android'), _lesson('android', unanswered: 1)],
        [ios],
      ),
      (
        'no comparison in a line',
        [android.replaceFirst('"diff":[],"mark"', '"mark"')],
        [ios],
      ),
    ]) {
      test('$name: not decided', () {
        final (code, out) = decide(a, i);
        expect(code, 2, reason: out);
        expect(out, contains('NOT DECIDED'));
        expect(out, isNot(contains('YES')));
      });
    }
  });
}

String _lines(List<Map<String, Object?>> records) => [
  for (final r in records) 'I/flutter: OSTINATO_JUDGE ${jsonEncode(r)}',
].join('\n');

/// One whole log: a bench run, then the lines of a practised lesson.
String _log(
  String os, {
  String? build,
  int rounds = 40,
  int rustUs = 900,
  bool slowCase = false,
  int? slowest,
  int grownMb = 1,
  bool diff = false,
  String benchMark = 'correct',
  int live = 40,
  int liveDiff = 0,
  int liveFailed = 0,
  int skipped = 0,
  int? lateUs,
  String mark = 'correct',
  int run = 1,
}) => [
  _bench(
    os,
    build: build,
    rounds: rounds,
    rustUs: rustUs,
    slowCase: slowCase,
    slowest: slowest,
    grownMb: grownMb,
    diff: diff,
    mark: benchMark,
  ),
  _lesson(
    os,
    live: live,
    diff: liveDiff,
    failed: liveFailed,
    skipped: skipped,
    lateUs: lateUs,
    mark: mark,
    run: run,
  ),
].join('\n');

String _bench(
  String os, {
  String? build,
  int rounds = 40,
  int rustUs = 900,
  bool slowCase = false,
  int? slowest,
  int grownMb = 1,
  bool diff = false,
  String mark = 'correct',
}) {
  Map<String, Object?> answer(int i) => {
    'mark': mark == 'correct' && i.isOdd ? 'differentNote' : mark,
    'reason': null,
    'attack': 1,
    'midi': 40,
  };
  return _lines([
    {
      'k': 'start',
      'build': build ?? (os == 'android' ? 'profile' : 'debug'),
      'os': os,
      'cases': 12,
      'rounds': rounds,
      'memoryCalls': 200,
    },
    for (var i = 0; i < 12; i++)
      {
        'k': 'case',
        'i': i,
        'name': 'case $i',
        'dart': answer(i),
        'rust': answer(i),
        'diff': diff && i == 3 ? ['mark'] : <String>[],
      },
    for (final path in [
      'dartCall',
      'rustCall',
      'bridge',
      'dartIsolate',
      'rustIsolate',
      'rustLoad',
    ])
      for (var i = 0; i < 12; i++)
        {
          'k': 'time',
          'path': path,
          'i': i,
          'us': [
            for (var n = 0; n < rounds; n++)
              if (path != 'rustIsolate')
                // One case is short for both; only its own median shows it.
                i == 0 && slowCase ? 100 : 1000
              else if (i == 0 && n == 0 && slowest != null)
                slowest
              else if (i == 0 && slowCase)
                130
              else
                rustUs,
          ],
        },
    {
      'k': 'memory',
      'rss': {'dart2': 100000000, 'rust2': 100000000 + grownMb * 1000000},
      'max': 200000000,
    },
    {'k': 'end'},
  ]);
}

/// The lines of [JudgeCompare]: `asked` before every answer or failure.
String _lesson(
  String os, {
  int live = 40,
  int diff = 0,
  int failed = 0,
  int skipped = 0,
  int unanswered = 0,
  int? lateUs,
  String mark = 'correct',
  int run = 1,
}) {
  final rows = <Map<String, Object?>>[
    for (var n = 0; n < live + failed; n++) ...[
      {'asked': n + 1},
      if (n >= live)
        {'failed': 'StateError'}
      else
        {
          'kind': 'pitch',
          'diff': n < diff ? ['cents'] : <String>[],
          'mark': mark,
          'rustIsolate': lateUs ?? 1000,
        },
    ],
    for (var n = 0; n < unanswered; n++) {'asked': live + failed + n + 1},
    for (var n = 0; n < skipped; n++) {'skipped': n + 1},
  ];
  return _lines([
    for (final (n, row) in rows.indexed)
      {
        'k': 'live',
        'os': os,
        'build': os == 'android' ? 'profile' : 'debug',
        'run': run,
        'line': n,
        ...row,
      },
  ]);
}
