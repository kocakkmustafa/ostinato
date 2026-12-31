// O2-145: the measuring mode of the practice judge. No customer build can
// reach it; the Dart judge decides whatever happens on the bridge; both judges
// give one answer; the measurement gives a whole table.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart'
    show ExternalLibrary;
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/practice/loop/judge_compare.dart';
import 'package:ostinato/app/practice/loop/practice_judge.dart';
import 'package:ostinato/app/practice/loop/practice_marks.dart';
import 'package:ostinato/app/practice/loop/practice_session_controller.dart';
import 'package:ostinato/app/practice/loop/rust_note_judge.dart';
import 'package:ostinato/src/rust/frb_generated.dart';

import '../tool/judge_compare/bench.dart';
import 'support/listening_vectors.dart';
import 'support/practice_judge_eval.dart';
import 'support/rust_host_library.dart';

/// Runs inside the isolates that ask the Rust judge.
Future<void> _loadHost() => RustLib.init(
  externalLibrary: ExternalLibrary.open(rustHostLibraryPath('ostinato_native')),
);

Future<TimedRustJudgement> _askHost(NoteJudgeRequest r) =>
    judgeNoteInRustOffMain(r, loader: _loadHost);

const _define = 'OSTINATO_JUDGE_COMPARE';

Set<String> _filesWith(String text, [String under = '.']) {
  final r = Process.runSync('git', [
    'grep',
    '--untracked',
    '-lF',
    text,
    '--',
    under,
  ]);
  expect(r.exitCode, lessThan(2), reason: '${r.stderr}');
  return const LineSplitter().convert(r.stdout as String).toSet();
}

Map<String, dynamic> _record(String line) {
  expect(line, startsWith('$kJudgeCompareTag '));
  return jsonDecode(line.substring(kJudgeCompareTag.length + 1))
      as Map<String, dynamic>;
}

void main() {
  group('no customer can reach it', () {
    test('it is off unless the build asks for it', () {
      expect(kJudgeCompare, isFalse);
      expect(liveJudgeAnalyzer(), isNull);
      expect(liveJudgeAnalyzer(compare: true), isNotNull);
      // A release build ignores the define; tests cannot run as one.
      expect(
        File('lib/app/practice/loop/judge_compare.dart').readAsStringSync(),
        contains(
          'const bool kJudgeCompare =\n'
          "    !kReleaseMode && bool.fromEnvironment('$_define');",
        ),
      );
    });

    test('only the judge-compare workflow and the desk set the define', () {
      expect(_filesWith(_define), {
        '.github/workflows/judge-compare.yml',
        'lib/app/practice/loop/judge_compare.dart',
        'test/judge_compare_test.dart',
        'tool/desk/desk.py',
        'tool/judge_compare/README.md',
        'tool/judge_compare/app.dart',
      });
    });

    test('the workflow builds for debug only and reads no secret', () {
      final workflow = File(
        '.github/workflows/judge-compare.yml',
      ).readAsStringSync();
      expect(
        'flutter run --no-pub --debug '.allMatches(workflow),
        hasLength(2),
      );
      for (final never in [
        'flutter build',
        '--release',
        '--profile',
        'secrets.',
      ]) {
        expect(workflow, isNot(contains(never)));
      }
    });

    test('in the app only the live controller asks, without an override', () {
      expect(_filesWith('judge_compare.dart', 'lib'), {
        'lib/app/practice/loop/practice_loop_controller_factory.dart',
        'lib/app/practice/loop/rust_note_judge.dart', // a comment
      });
      expect(_filesWith('rust_note_judge.dart', 'lib'), {
        'lib/app/practice/loop/judge_compare.dart',
        'lib/app/practice/loop/rust_first_judge.dart', // O2-168, closed
      });
      final factory = File(
        'lib/app/practice/loop/practice_loop_controller_factory.dart',
      ).readAsStringSync();
      expect(
        factory,
        contains('analyzer: liveJudgeAnalyzer() ?? rustFirstAnalyzer(),'),
      );
    });
  });

  group('the Dart judge decides', () {
    final request = benchCases().first.request;
    const decided = NoteJudgement(PracticeMark.correct, attackIndex: 7);
    Future<NoteJudgement> decide(NoteJudgeRequest _) async => decided;

    for (final (name, beside)
        in <(String, Future<TimedRustJudgement> Function(NoteJudgeRequest))>[
          ('throws at once', (_) => throw StateError('no library')),
          ('fails later', (_) => Future.error(const FormatException('x'))),
        ]) {
      test('when the bridge $name', () async {
        final lines = <String>[];
        final c = JudgeCompare(decide: decide, beside: beside, log: lines.add);
        for (var i = 0; i < 3; i++) {
          expect(await c.analyze(request), same(decided));
          await pumpEventQueue();
        }
        expect(c.counts, (asked: 3, failed: 3, skipped: 0));
        final records = lines.map(_record).toList();
        expect(records.map((r) => r['asked']), [1, null, 2, null, 3, null]);
        expect(records.where((r) => r['failed'] != null), hasLength(3));
      });
    }

    test('when the bridge never answers: it is asked only once', () async {
      final lines = <String>[];
      final c = JudgeCompare(
        decide: decide,
        beside: (_) => Completer<TimedRustJudgement>().future,
        log: lines.add,
      );
      for (var i = 0; i < 5; i++) {
        expect(await c.analyze(request), same(decided));
      }
      expect(c.counts, (asked: 1, failed: 0, skipped: 4));
      // The hang can be seen: every note that was not compared has a line.
      // So has the question that got no answer, even without a later note.
      await pumpEventQueue();
      final records = lines.map(_record).toList();
      expect([for (final r in records) ?r['skipped']], [1, 2, 3, 4]);
      expect([for (final r in records) ?r['asked']], [1]);
      expect(records.map((r) => r['line']), [0, 1, 2, 3, 4]);
      expect(records.map((r) => r['run']).toSet(), hasLength(1));
    });

    test('when even the log fails', () async {
      final c = JudgeCompare(
        decide: decide,
        beside: (_) => throw StateError('x'),
        log: (_) => throw StateError('log'),
      );
      expect(await c.analyze(request), same(decided));
      await pumpEventQueue();
      expect(c.counts, (asked: 1, failed: 1, skipped: 0));
    });

    test('and its own error reaches the controller as before', () {
      final c = JudgeCompare(
        decide: (_) => Future.error(StateError('dart')),
        beside: _askHost,
      );
      expect(c.analyze(request), throwsStateError);
    });

    test('and the real Rust judge only writes a line beside it', () async {
      final line = Completer<String>();
      final c = JudgeCompare(
        beside: _askHost,
        log: (l) => l.contains('"asked"') ? null : line.complete(l),
      );
      final answer = await c.analyze(request);
      expect(answer.mark, PracticeMark.correct);
      final r = _record(await line.future);
      expect((r['k'], r['mark']), ('live', 'correct'));
      // Flutter names Android in every test; `decide.py` reads this word.
      expect((r['os'], r['build']), ('android', 'debug'));
      expect(r['kind'], request.kind.name);
      expect(r['diff'], isEmpty);
      expect(r['n'], request.samples.length);
      for (final t in ['dartIsolate', 'rustIsolate', 'rustLoad', 'rustCall']) {
        expect(r[t], greaterThan(0), reason: t);
      }
    });
  });

  group('both judges give one answer', () {
    setUpAll(_loadHost);
    tearDownAll(RustLib.dispose);

    test('on every judge case of the shared vectors', () {
      final doc =
          jsonDecode(
                File(
                  'rust/parity/fixtures/practice_judge.v1.json',
                ).readAsStringSync(),
              )
              as Json;
      final marks = <PracticeMark>{};
      final reasons = <HearingReason?>{};
      var errors = 0;
      for (final c in (doc['cases'] as List).cast<Json>()) {
        if (c['kind'] != 'judge') continue;
        final r = judgeRequest(c['input'] as Json);
        if ((c['expect'] as Json)['error'] == true) {
          errors++;
          expect(() => judgeNoteInRust(r), throwsA(anything));
          continue;
        }
        final dart = judgeNote(r);
        expect(
          judgementDifference(dart, judgeNoteInRust(r)),
          isEmpty,
          reason: '${c['input']}',
        );
        marks.add(dart.mark);
        reasons.add(dart.reason);
      }
      expect(errors, greaterThan(0));
      expect(marks, {
        PracticeMark.correct,
        PracticeMark.differentNote,
        PracticeMark.couldNotHear,
      });
      expect(reasons, {
        null,
        HearingReason.noAttack,
        HearingReason.tooQuiet,
        HearingReason.tooLoud,
        HearingReason.unclear,
        HearingReason.appPlayback,
      });
    });

    test('a difference is named field by field', () {
      const a = NoteJudgement(
        PracticeMark.correct,
        attackIndex: 1,
        observedMidi: 40,
        centsFromExpected: 2,
      );
      expect(judgementDifference(a, a), isEmpty);
      expect(
        judgementDifference(
          a,
          const NoteJudgement(
            PracticeMark.couldNotHear,
            reason: HearingReason.unclear,
          ),
        ),
        ['mark', 'reason', 'attack', 'midi', 'cents'],
      );
      NoteJudgement cents(double v) => NoteJudgement(
        PracticeMark.correct,
        attackIndex: 1,
        observedMidi: 40,
        centsFromExpected: v,
      );
      expect(judgementDifference(a, cents(2 + 1e-7)), isEmpty);
      expect(judgementDifference(a, cents(2.001)), ['cents']);
      expect(judgementDifference(a, cents(double.nan)), ['cents']);
    });

    test('and the bridge-only call really stops before judging', () {
      for (final c in benchCases()) {
        final a = judgeNoteInRust(bridgeOnly(c.request));
        expect(a.reason, HearingReason.appPlayback);
        expect(a.attackIndex, isNull);
      }
    });
  });

  group('the measurement', () {
    late String log;
    setUpAll(() async {
      final lines = <String>[];
      await runJudgeBench(
        log: (r) => lines.add('I/flutter: $kJudgeCompareTag ${jsonEncode(r)}'),
        product: analyzeOffMain,
        build: 'debug',
        loader: _loadHost,
        warmup: 1,
        rounds: 2,
        memoryCalls: 2,
      );
      log = lines.join('\n');
    });

    (int, String) report(String text) {
      final dir = Directory.systemTemp.createTempSync('judge_compare');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/log.txt')..writeAsStringSync(text);
      final r = Process.runSync('python3', [
        '-B',
        'tool/judge_compare/report.py',
        file.path,
      ]);
      return (r.exitCode, '${r.stdout}${r.stderr}');
    }

    test('hears the recorded notes: right, a semitone off, waiting', () {
      final cases = [
        for (final l in const LineSplitter().convert(log))
          if (l.contains('"k":"case"')) _record(l.substring(11)),
      ];
      expect(cases, hasLength(12));
      for (final c in cases) {
        final name = c['name'] as String;
        expect(c['diff'], isEmpty, reason: name);
        expect((c['dart'] as Map)['mark'], switch (name) {
          // This string is a third of a semitone flat: doubt is right here.
          'E string, F#2 wait, right note' => 'couldNotHear',
          _ when name.contains('semitone') => 'differentNote',
          _ => 'correct',
        }, reason: '$c');
      }
    });

    test('becomes a table; an old run before it does not count', () {
      final (code, out) = report('$log\nother line\n$log');
      expect(code, 0, reason: out);
      expect(out, contains('24 runs per path'));
      expect(out, contains('Debug build'));
      expect(out, contains('| Bridge alone'));
      expect(out, contains('Answers: 12 of 12 cases equal.'));
    });

    test('a difference is shown and is no success', () {
      final (code, out) = report(
        log.replaceFirst('"diff":[]', '"diff":["mark"]'),
      );
      expect(code, 1, reason: out);
      expect(out, contains('Answers: 11 of 12 cases equal.'));
    });

    test('a cut, failed or empty log gives no table', () {
      final lines = const LineSplitter().convert(log);
      for (final bad in [
        '',
        lines.take(lines.length - 1).join('\n'),
        lines.where((l) => !l.contains('"path":"bridge","i":3')).join('\n'),
        '$log\n$kJudgeCompareTag {"k":"failed","error":"x"}',
        '$log\n$kJudgeCompareTag {"k":"sta',
        '$log\n$kJudgeCompareTag 7',
        log.replaceFirst('"rss"', '"other"'),
        log.replaceFirst('"mark":"correct"', '"mark":"differentNote"'),
      ]) {
        final (code, out) = report(bad);
        expect(code, 2, reason: out);
        expect(out, isNot(contains('|')));
      }
    });
  });

  test('the CI runner stops at the last line and says when there is none', () {
    final dir = Directory.systemTemp.createTempSync('judge_ci');
    addTearDown(() => dir.deleteSync(recursive: true));
    int run(String script) => Process.runSync('python3', [
      '-B',
      'tool/judge_compare/ci.py',
      '--log',
      '${dir.path}/log.txt',
      '--minutes',
      '0.05',
      '--',
      'sh',
      '-c',
      script,
    ]).exitCode;
    const tag = 'OSTINATO_JUDGE';

    // `flutter run` stays open after the last line.
    expect(run('echo \'$tag {"k":"end"}\'; sleep 60'), 0);
    expect(File('${dir.path}/log.txt').readAsStringSync(), contains(tag));
    expect(run('echo \'$tag {"k":"failed"}\'; sleep 60'), 2);
    expect(run('echo \'$tag {"k":"start"}\''), 2);
    expect(run('sleep 60'), 2);
  });
}
