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

import '../tool/judge_compare/bench.dart';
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
        'lib/app/practice/loop/rust_first_judge.dart',
        'test/rust_first_judge_test.dart',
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
      ('one very slow Rust note', _log('android', slowest: 1000000), ios),
      ('growing memory', _log('android', grownMb: 11), ios),
      ('another answer in the bench', android, _log('ios', diff: true)),
      ('another answer in a lesson', _log('android', liveDiff: 1), ios),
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
      ('two bench runs', [android, android], [ios]),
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

/// One whole log: a small bench run, then the lines of a practised lesson.
String _log(
  String os, {
  String? build,
  int rustUs = 900,
  int? slowest,
  int grownMb = 1,
  bool diff = false,
  int live = 40,
  int liveDiff = 0,
  int liveFailed = 0,
}) {
  const answer = {'mark': 'correct', 'reason': null, 'attack': 1, 'midi': 40};
  final lines = <Map<String, Object?>>[
    {
      'k': 'start',
      'build': build ?? (os == 'android' ? 'profile' : 'debug'),
      'os': os,
      'cases': 1,
      'rounds': 4,
    },
    {
      'k': 'case',
      'i': 0,
      'name': 'one',
      'dart': answer,
      'rust': answer,
      'diff': diff ? ['mark'] : <String>[],
    },
    for (final path in [
      'dartCall',
      'rustCall',
      'bridge',
      'dartIsolate',
      'rustIsolate',
      'rustLoad',
    ])
      {
        'k': 'time',
        'path': path,
        'i': 0,
        'us': path == 'rustIsolate'
            ? [rustUs, rustUs, rustUs, slowest ?? rustUs]
            : [1000, 1000, 1000, 1000],
      },
    {
      'k': 'memory',
      'rss': {'dart2': 100000000, 'rust2': 100000000 + grownMb * 1000000},
      'max': 200000000,
    },
    {'k': 'end'},
    for (var n = 0; n < live; n++)
      {
        'k': 'live',
        if (n < liveFailed)
          'failed': 'StateError'
        else
          'diff': n < liveDiff ? ['cents'] : <String>[],
      },
  ];
  return [
    for (final l in lines) 'I/flutter: OSTINATO_JUDGE ${jsonEncode(l)}',
  ].join('\n');
}
