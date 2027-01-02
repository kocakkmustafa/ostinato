// O2-085-T1: format 2 of the progress files. The best attempt is one unit, each
// measured result names its criteria version, each device counts its own runs,
// and the passed parts of a test carry what a merge needs. Old files are read
// without loss; nothing is made up from them.
// Design: docs/sync/O2-086-D-record-fields.md. Merge: rust/src/sync/merge.rs.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart' show Key, Size;
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/drill/drill_session.dart';
import 'package:ostinato/app/drill/drill_generator.dart';
import 'package:ostinato/app/practice/loop/practice_marks.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/practice_record_parts.dart';
import 'package:ostinato/app/practice/loop/practice_rhythm.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';
import 'package:ostinato/app/progress_export.dart';
import 'package:ostinato/app/test_flow/test_flow_screen.dart';
import 'package:ostinato/app/test_flow/test_flow_store.dart';
import 'package:ostinato/app/tuner/tuner_guidance.dart';

import 'support/practice_host.dart';
import 'support/new_courses_in_tree.dart';

const _progressFile = 'v1_practice_progress.v1.json';
const _id = 'gtr-s1-m02-02';
final _day = DateTime.utc(2026, 12, 22, 9);
final _uuid4 = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
);

/// 20 notes in five bars.
final _score = PracticeScore.parse(List.filled(5, 'E2 F2 G2 F2').join(' | '));

/// A run over the 20 notes: [correct], then [different], the rest unheard.
PracticeRunSummary _run(
  int correct, {
  int bpm = 60,
  int different = -1,
  bool completed = true,
  bool loopUsed = false,
  bool waitUsed = false,
}) => PracticeRunSummary.of(
  score: _score,
  outcomes: [
    for (final (i, e) in _score.events.indexed)
      NoteOutcome(
        eventIndex: e.index,
        bar: e.bar,
        pass: 0,
        mark: i < correct
            ? PracticeMark.correct
            : different < 0 || i < correct + different
            ? PracticeMark.differentNote
            : PracticeMark.couldNotHear,
      ),
  ],
  bpm: bpm,
  openBpm: 60,
  targetBpm: 120,
  completed: completed,
  loopUsed: loopUsed,
  waitUsed: waitUsed,
);

Map<String, Object?> _old(String id, {int runs = 4}) => {
  'lessonId': id,
  'runs': runs,
  'bestAccuracy': .95,
  'bestHeard': 1.0,
  'bestBpm': 90,
  'lastRunAt': '2026-11-03T10:00:00.000Z',
  'passedAt': '2026-11-01T10:00:00.000Z',
  'passedBpm': 60,
  'completedAt': null,
  'completedBpm': null,
  'evidence': 'measured_practice',
};

Map<String, dynamic> _decode(File f) =>
    jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;

void main() {
  late Directory dir;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('o2085t1');
    V1ProgressQuarantineNotice.resetForTest();
    V1ProgressNewerSchemaNotice.resetForTest();
  });
  tearDown(() => dir.deleteSync(recursive: true));

  Future<Directory> root() async => dir;
  File file(String name) => File('${dir.path}/$name');
  V1PracticeProgressStore progress([String? account]) =>
      V1PracticeProgressStore(
        directoryProvider: root,
        accountUserId: account,
        now: () => _day,
      );
  V1LessonCheckStore checks() =>
      V1LessonCheckStore(directoryProvider: root, now: () => _day);
  TestFlowStore flow() =>
      TestFlowStore(directoryProvider: root, now: () => _day);
  void writeOld(List<Map<String, Object?>> records) => file(
    _progressFile,
  ).writeAsStringSync(jsonEncode({'schemaVersion': 1, 'records': records}));

  group('best attempt', () {
    test('tempo and accuracy of one attempt, never a mix of two', () async {
      await progress().recordRun(_id, _run(20, bpm: 60), at: _day);
      await progress().recordRun(_id, _run(17, bpm: 120), at: _day);
      // Whole, faster, but not passed.
      await progress().recordRun(_id, _run(8, bpm: 140), at: _day);
      final r = (await progress().load())[_id]!;
      final best = r.bests.single;
      expect((best.passed, best.bpm, best.correct), (true, 120, 17));
      expect((best.different, best.unheard, best.at), (3, 0, _day));
      // What the screens show today does not change: three separate highs.
      expect((r.bestBpm, r.bestAccuracy, r.bestHeard), (120, 1.0, 1.0));
    });

    test('stopped, looped, waited and empty runs count, but are none', () {
      var r = const V1PracticeRecord(lessonId: _id);
      for (final s in [
        _run(20, completed: false),
        _run(20, loopUsed: true),
        _run(20, waitUsed: true),
        PracticeRunSummary.of(
          score: _score,
          outcomes: const [],
          bpm: 60,
          openBpm: 60,
          targetBpm: 60,
          completed: true,
          loopUsed: false,
          waitUsed: false,
        ),
      ]) {
        r = r.withRun(s, _day);
      }
      expect(r.runs, 4);
      expect(r.bests, isEmpty);
      expect(r.bestAccuracy, 1.0, reason: 'the old high rises as before');
      expect(r.passed, isFalse);
    });

    test('the order is the one the Rust merge uses', () {
      final doc = _decode(File('rust/parity/fixtures/best_attempt.v1.json'));
      BestAttempt read(Object? json) {
        final m = json! as Map<String, dynamic>;
        return BestAttempt.fromJson({
          ...m,
          'criteria': 1,
          'at': DateTime.fromMillisecondsSinceEpoch(
            m['at'] as int,
            isUtc: true,
          ).toIso8601String(),
        });
      }

      final cases = doc['cases'] as List<dynamic>;
      expect(cases.length, greaterThanOrEqualTo(12));
      for (final c in cases.cast<Map<String, dynamic>>()) {
        final better = read(c['better']), other = read(c['other']);
        final reason = c['name'] as String;
        expect(better.compareTo(other), greaterThan(0), reason: reason);
        expect(other.compareTo(better), lessThan(0), reason: reason);
        expect(better.compareTo(better), 0);
        expect(BestAttempt.fold([other], better), [better], reason: reason);
        expect(BestAttempt.fold([better], other), [better], reason: reason);
      }
    });
  });

  group('criteria version', () {
    test('a result names it; another version is kept, not compared', () async {
      await progress().recordRun(_id, _run(20, bpm: 120), at: _day);
      final saved = _decode(file(_progressFile));
      final row = (saved['records'] as List).single as Map<String, dynamic>;
      expect(row['passedCriteria'], practiceCriteriaVersion);
      expect(row['completedCriteria'], practiceCriteriaVersion);
      final mine = (row['bests'] as List).single as Map<String, dynamic>;
      expect(mine['criteria'], practiceCriteriaVersion);

      final later = {...mine, 'criteria': 2, 'bpm': 80};
      row['bests'] = [later, mine];
      file(_progressFile).writeAsStringSync(jsonEncode(saved));
      await progress().recordRun(_id, _run(20, bpm: 130), at: _day);
      final r = (await progress().load())[_id]!;
      expect(
        [for (final b in r.bests) (b.criteria, b.bpm)],
        [(1, 130), (2, 80)],
      );
    });

    test('checks and test parts: measured ones name it', () async {
      await checks().record('ear-s1-m01-01', V1CheckEvidence.selfReport);
      await checks().record('ear-s1-m01-02', V1CheckEvidence.drillPass);
      await checks().record('gtr-s1-m01-01', V1CheckEvidence.tunerCheck);
      final all = await checks().load();
      expect([for (final c in all.values) c.criteria], [null, 1, 1]);
      await flow().record('ear-s1-test', 0, passed: true);
      await flow().record('ear-s1-test', 4, passed: true, criteria: null);
      final parts = await flow().load('ear-s1-test');
      expect([for (final p in parts.values) p.criteria], [1, null]);
    });

    test('the shared rules are the ones of version 1', () {
      // Changing a value here without raising practiceCriteriaVersion would
      // compare results that were judged differently.
      expect(practiceCriteriaVersion, 1);
      expect(PassCriteria.levelAccuracy, {1: .80, 2: .85, 3: .85, 4: .90});
      expect(const PassCriteria(minAccuracy: 1).minHeard, .8);
      expect(RhythmTiming.onTimeWindowMs, {1: 90, 2: 75, 3: 60, 4: 50});
      expect(RhythmTiming.onTimeRatio, {1: .75, 2: .80, 3: .80, 4: .85});
      final lesson = V1Lesson.fromJson(
        _decode(File('content/v1/ear/ear-s1-test.json')),
      );
      final questions = generateDrill(
        lesson.practice.sections[2].drill!,
        seed: 1,
      );
      expect(DrillSession(questions).passShare, .8);
      expect(kDefaultTunerToleranceCents, 5);
    });
  });

  group('run counter', () {
    test('two phones with the same 4 runs and one more each', () async {
      final ids = <String>{};
      for (final phone in ['a', 'b']) {
        final store = V1PracticeProgressStore(
          directoryProvider: () async =>
              Directory('${dir.path}/$phone')..createSync(),
        );
        File('${dir.path}/$phone/$_progressFile')
          ..createSync(recursive: true)
          ..writeAsStringSync(
            jsonEncode({
              'schemaVersion': 1,
              'records': [_old(_id)],
            }),
          );
        final r = await store.recordRun(_id, _run(10));
        expect(r.runs, 5);
        // The merge adds these up to 4 + 1 + 1 (rust/parity/tests/
        // sync_fields.rs): one base, two different counters.
        expect(r.runsBase, 4);
        expect(r.runsByDevice.values, [1]);
        ids.addAll(r.runsByDevice.keys);
      }
      expect(ids, hasLength(2));
    });

    test('one random id per file: kept, and new after a reset', () async {
      Future<String> id([String? account]) async {
        final r = await progress(account).recordRun(_id, _run(10));
        final f = file(
          '${account == null ? '' : 'accounts/$account/'}$_progressFile',
        );
        final id = _decode(f)['deviceId'] as String;
        expect(r.runsByDevice, containsPair(id, r.runs));
        expect(id, matches(_uuid4));
        return id;
      }

      final guest = await id();
      expect(await id(), guest);
      expect(await id('00000000-0000-4000-8000-000000000001'), isNot(guest));
      await progress().reset();
      expect(await id(), isNot(guest));
    });

    test('a missing or malformed id is replaced, no run is lost', () async {
      for (final bad in [null, 7, 'x', 'A' * 36]) {
        await progress().reset();
        await progress().recordRun(_id, _run(10));
        final saved = _decode(file(_progressFile))..['deviceId'] = bad;
        file(_progressFile).writeAsStringSync(jsonEncode(saved));
        final r = await progress().recordRun(_id, _run(10));
        expect(r.runs, 2);
        expect(r.runsByDevice, hasLength(2));
        expect(V1ProgressQuarantineNotice.takePending(), isFalse);
      }
    });

    test('a damaged file does not hand its id on', () async {
      await progress().recordRun(_id, _run(10));
      final saved = _decode(file(_progressFile));
      final before = saved['deviceId'];
      (saved['records'] as List).add({'lessonId': 'x'});
      file(_progressFile).writeAsStringSync(jsonEncode(saved));
      await progress().recordRun(_id, _run(10));
      expect(V1ProgressQuarantineNotice.takePending(), isTrue);
      expect(_decode(file(_progressFile))['deviceId'], isNot(before));
    });

    test('generations of the wrong shape cost no record', () async {
      await progress().recordRun(_id, _run(20, bpm: 120));
      final saved = _decode(file(_progressFile));
      file(
        _progressFile,
      ).writeAsStringSync(jsonEncode({...saved, 'generations': <Object>[]}));
      expect((await progress().load())[_id]!.runs, 1);
      final r = await progress().recordRun(_id, _run(10));
      expect((r.runs, r.passed, r.completed), (2, true, true));
      expect(V1ProgressQuarantineNotice.takePending(), isFalse);
      final now = _decode(file(_progressFile));
      expect(now['deviceId'], saved['deviceId']);
      expect(now, isNot(contains('generations')));
    });
  });

  group('old file', () {
    test('reading alone rewrites nothing; shown values are the same', () async {
      writeOld([_old(_id), _old('gtr-s1-m02-03')..remove('completedAt')]);
      final before = file(_progressFile).readAsBytesSync();
      final all = await progress().load();
      expect(file(_progressFile).readAsBytesSync(), before);
      final r = all[_id]!;
      expect((r.runs, r.runsBase, r.runsByDevice.length), (4, 4, 0));
      expect((r.bestAccuracy, r.bestHeard, r.bestBpm), (.95, 1.0, 90));
      expect((r.passed, r.completed, r.passedCriteria), (true, false, null));
      expect(r.bests, isEmpty, reason: 'no attempt is made up');
      expect(all['gtr-s1-m02-03']!.completed, isTrue, reason: 'format 1 rule');
    });

    test('the first write keeps every lesson, pass and high', () async {
      final ids = [for (var i = 1; i < 40; i++) 'gtr-s1-m02-$i'];
      writeOld([for (final id in ids) _old(id)]);
      final before = await progress().load();
      await progress().recordRun(ids.first, _run(17, bpm: 70), at: _day);
      expect(_decode(file(_progressFile))['schemaVersion'], 2);
      final after = await progress().load();
      expect(after.keys, ids);
      for (final id in ids.skip(1)) {
        expect(after[id]!.toJson(), before[id]!.toJson());
      }
      final r = after[ids.first]!;
      expect((r.runs, r.runsBase), (5, 4));
      expect((r.bestAccuracy, r.bestHeard, r.bestBpm), (.95, 1.0, 90));
      expect(r.passedAt, DateTime.utc(2026, 11, 1, 10));
      expect(r.passedCriteria, isNull, reason: 'the old pass stays the old');
      expect(r.bests.single.bpm, 70, reason: 'only the real new attempt');
    });

    for (final account in [null, '00000000-0000-4000-8000-000000000001']) {
      final who = account == null ? 'guest' : 'account';
      final folder = account == null ? '' : 'accounts/$account/';
      final damagedOrNewer = <String, String>{
        'damaged': '{"schemaVersion":1,"records":[{"lessonId":"$_id"}]}',
        'newer': '{"schemaVersion":3,"records":"new shape"}',
      };

      test('$who: with and without completedAt, nothing is lost', () async {
        final f = file('$folder$_progressFile')..createSync(recursive: true);
        f.writeAsStringSync(
          jsonEncode({
            'schemaVersion': 1,
            'records': [
              _old('gtr-s1-m02-03')..remove('completedAt'),
              _old('gtr-s1-m02-04'),
              _old('gtr-s1-m02-05')
                ..['completedAt'] = '2026-11-02T10:00:00.000Z'
                ..['completedBpm'] = 90,
            ],
          }),
        );
        final bytes = f.readAsBytesSync();
        final before = await progress(account).load();
        expect(f.readAsBytesSync(), bytes);
        await progress(account).recordRun(_id, _run(20), at: _day);
        final after = await progress(account).load();
        expect(
          [for (final r in after.values) r.completed],
          [true, false, true, false],
        );
        for (final id in before.keys) {
          expect(after[id]!.toJson(), before[id]!.toJson());
        }
      });

      test('$who: a failed write leaves the old file whole', () async {
        final f = file('$folder$_progressFile')..createSync(recursive: true);
        f.writeAsStringSync(
          jsonEncode({
            'schemaVersion': 1,
            'records': [_old(_id)],
          }),
        );
        final bytes = f.readAsBytesSync();
        // A directory in the place of the temp file: the write must fail.
        final block = Directory('${f.path}.tmp')..createSync();
        await expectLater(
          progress(account).recordRun(_id, _run(20), at: _day),
          throwsA(isA<FileSystemException>()),
        );
        expect(f.readAsBytesSync(), bytes);
        expect((await progress(account).load())[_id]!.runs, 4);
        block.deleteSync();
        final r = await progress(account).recordRun(_id, _run(20), at: _day);
        expect(r.runs, 5, reason: 'the failed run is not half counted');
      });

      for (final MapEntry(key: name, value: text) in damagedOrNewer.entries) {
        test('$who: $name file, the bytes stay on the device', () async {
          final f = file('$folder$_progressFile')..createSync(recursive: true);
          f.writeAsStringSync(text);
          expect(await progress(account).load(), isEmpty);
          final r = await progress(account).recordRun(_id, _run(20), at: _day);
          expect(r.runs, 1);
          final kept = name == 'newer'
              ? f
              : file(
                  'device_only/damaged/${account ?? 'local'}/'
                  '$_progressFile.corrupt-2026-12-22',
                );
          expect(kept.readAsStringSync(), text);
          expect(V1ProgressQuarantineNotice.takePending(), name == 'damaged');
        });
      }
    }

    test('checks and test parts: read, kept and rewritten', () async {
      file(V1LessonCheckStore.fileName).writeAsStringSync(
        '{"schemaVersion":1,"records":[{"lessonId":"ear-s1-test",'
        '"evidence":"test_pass","at":"2026-11-01T10:00:00.000Z"}]}',
      );
      file(TestFlowStore.fileName).writeAsStringSync(
        '{"schemaVersion":1,"lessons":{"ear-s1-test":[{"index":0,'
        '"passed":true,"at":"2026-11-01T10:00:00.000Z"}]}}',
      );
      await checks().record('ear-s1-m01-01', V1CheckEvidence.selfReport);
      await flow().record('ear-s1-test', 1, passed: true);
      for (final name in [
        V1LessonCheckStore.fileName,
        TestFlowStore.fileName,
      ]) {
        expect(_decode(file(name))['schemaVersion'], 2);
      }
      final check = (await checks().load())['ear-s1-test']!;
      expect(
        (check.evidence, check.criteria),
        (V1CheckEvidence.testPass, null),
      );
      final parts = await flow().load('ear-s1-test');
      expect([for (final p in parts.values) p.passed], [true, true]);
      expect([for (final p in parts.values) p.criteria], [null, 1]);
    });
  });

  group('format 2', () {
    test('a missing completedAt means not completed', () async {
      await progress().recordRun(_id, _run(20), at: _day);
      final saved = _decode(file(_progressFile));
      final row = (saved['records'] as List).single as Map<String, dynamic>;
      expect(row.remove('completedAt'), isNull);
      file(_progressFile).writeAsStringSync(jsonEncode(saved));
      final r = (await progress().load())[_id]!;
      expect((r.passed, r.completed), (true, false));
    });

    test('deletion generations are kept, never written', () async {
      await progress().recordRun(_id, _run(20), at: _day);
      await checks().record(_id, V1CheckEvidence.selfReport);
      await flow().record(_id, 0, passed: false);
      final files = [
        _progressFile,
        V1LessonCheckStore.fileName,
        TestFlowStore.fileName,
      ];
      for (final name in files) {
        expect(file(name).readAsStringSync(), isNot(contains('generation')));
      }
      const generations = {
        _id: {'generation': 2, 'deleted': false},
      };
      final p = _decode(file(_progressFile))..['generations'] = generations;
      ((p['records'] as List).single as Map)['generation'] = 2;
      file(_progressFile).writeAsStringSync(jsonEncode(p));
      final c = _decode(file(V1LessonCheckStore.fileName));
      ((c['records'] as List).single as Map)['generation'] = 2;
      file(V1LessonCheckStore.fileName).writeAsStringSync(jsonEncode(c));
      final f = _decode(file(TestFlowStore.fileName));
      (((f['lessons'] as Map)[_id] as List).single as Map)['generation'] = 2;
      file(TestFlowStore.fileName).writeAsStringSync(jsonEncode(f));

      await progress().recordRun(_id, _run(20), at: _day);
      await checks().record(_id, V1CheckEvidence.drillPass);
      await flow().record(_id, 0, passed: true);
      expect(_decode(file(_progressFile))['generations'], generations);
      expect((await progress().load())[_id]!.generation, 2);
      expect((await checks().load())[_id]!.generation, 2);
      expect((await flow().load(_id))[0]!.generation, 2);
    });

    test('an impossible record is damage: the bytes are set aside', () async {
      await progress().recordRun(_id, _run(20), at: _day);
      final good = file(_progressFile).readAsStringSync();
      for (final (from, to) in [
        ('"runsBase":0', '"runsBase":-1'),
        ('"correct":20', '"correct":-20'),
        ('"correct":20', '"correct":0'),
        ('"criteria":1', '"criteria":0'),
        ('"runsByDevice":{', '"runsByDevice":{"x":-1,'),
      ]) {
        final bad = good.replaceFirst(from, to);
        expect(bad, isNot(good), reason: from);
        file(_progressFile).writeAsStringSync(bad);
        expect(await progress().load(), isEmpty, reason: to);
        expect(V1ProgressQuarantineNotice.takePending(), isTrue, reason: to);
      }
    });

    test('an app that knows only format 1 takes the files as newer', () async {
      await progress().recordRun(_id, _run(20), at: _day);
      await checks().record(_id, V1CheckEvidence.selfReport);
      await flow().record(_id, 0, passed: true);
      for (final name in [
        _progressFile,
        V1LessonCheckStore.fileName,
        TestFlowStore.fileName,
      ]) {
        final format = _decode(file(name))['schemaVersion'];
        expect(format, isA<int>());
        expect(isNewerSchema(format, 1), isTrue, reason: name);
        expect(isNewerSchema(format, progressFileFormat), isFalse);
      }
    });

    // O2-085-T2 added `bests` to the copy, as the design note planned.
    test('the copy holds the total and the attempts, no device', () async {
      writeOld([_old(_id)]);
      await progress().recordRun(_id, _run(20), at: _day);
      await progress().recordRun(_id, _run(20), at: _day);
      final out = await ProgressExport.collect(null, directoryProvider: root);
      final text = out.encode();
      final row = ((jsonDecode(text) as Map)['practice'] as List).single as Map;
      expect(row['runs'], 6);
      expect(row['bests'], hasLength(1));
      // The version of the rules is part of the copy since O2-090
      // (o2_087_progress_export_test.dart).
      for (final word in ['runsBase', 'runsByDevice', 'deviceId']) {
        expect(text, isNot(contains(word)));
      }
      expect(text, isNot(contains(_decode(file(_progressFile))['deviceId'])));
      expect(ProgressExport.decode(text).practice[_id]!.runs, 6);
    });
  });

  group('test parts', () {
    // Long past: the screen test records one more part at the real time.
    final at = [for (var i = 0; i < 9; i++) DateTime.utc(2026, 11, 1, 9, i)];
    TestSectionResult part(int i, {bool passed = true, int? criteria = 1}) =>
        TestSectionResult(
          index: i,
          passed: passed,
          at: at[i],
          criteria: criteria,
        );

    test('the pass takes the last needed time and the lowest version', () {
      final parts = {
        0: part(0, criteria: 2),
        1: part(1),
        2: part(2, passed: false),
        8: part(8),
      };
      expect(testPassOf(parts, [0, 1]), (at: at[1], criteria: 1));
      expect(testPassOf(parts, [1, 0]), (at: at[1], criteria: 1));
      expect(testPassOf(parts, [0, 1, 2]), isNull, reason: 'not passed');
      expect(testPassOf(parts, [0, 1, 3]), isNull, reason: 'not done');
      expect(testPassOf(parts, const []), isNull);
      parts[1] = part(1, criteria: null);
      expect(testPassOf(parts, [0, 1]), (at: at[1], criteria: null));
    });

    testWidgets('the screen writes the test pass with it', (t) async {
      t.view.physicalSize = const Size(900, 3000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final lesson = V1Lesson.fromJson(
        _decode(File('content/v1/ear/ear-s1-test.json')),
      );
      final required = [
        for (final (i, s) in lesson.practice.sections.indexed)
          if (s.required) i,
      ];
      await t.runAsync(() async {
        for (final i in required.skip(1)) {
          await flow().record(lesson.id, i, passed: true, at: at[i]);
        }
      });
      await t.pumpWidget(
        practiceHost(
          TestFlowScreen(
            lesson: lesson,
            store: flow(),
            checks: checks(),
            runPart: (_, _) async => true,
          ),
        ),
      );
      Future<void> settle(bool Function() done) async {
        for (var i = 0; i < 200 && !done(); i++) {
          await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await t.pump();
        }
        expect(done(), isTrue);
      }

      Map<int, TestSectionResult> stored() => {
        for (final r
            in (_decode(file(TestFlowStore.fileName))['lessons']
                    as Map)[lesson.id]
                as List)
          (r as Map<String, dynamic>)['index'] as int:
              TestSectionResult.fromJson(r),
      };
      final go = find.byKey(const Key('test-flow-continue'));
      await settle(() => go.evaluate().isNotEmpty);
      // A self-check is not measured: no criteria version.
      final self = lesson.practice.sections.indexWhere((s) => !s.required);
      await t.tap(find.byKey(Key('test-flow-part-$self')));
      await settle(
        () => stored().containsKey(self) && go.evaluate().isNotEmpty,
      );
      expect(stored()[self]!.criteria, isNull);
      await t.tap(go);
      await settle(() => file(V1LessonCheckStore.fileName).existsSync());
      // Read the files themselves: the screen's own reads are still queued.
      final check =
          (_decode(file(V1LessonCheckStore.fileName))['records'] as List).single
              as Map<String, dynamic>;
      final parts = stored();
      expect(check['evidence'], 'test_pass');
      final pass = testPassOf(parts, required)!;
      expect(DateTime.parse(check['at'] as String), pass.at);
      expect(pass.at, parts[required.first]!.at);
      expect(check['criteria'], practiceCriteriaVersion);
      await settle(() => go.evaluate().isEmpty || !t.binding.hasScheduledFrame);
    });

    test('the place in the lesson file is the identity: pinned order', () {
      // A stored pass names only the index. New parts go to the end; a part
      // that is moved, replaced or inserted would give an old pass to a task
      // nobody did.
      final found = <String, List<String>>{};
      for (final f in Directory(
        'content/v1',
      ).listSync(recursive: true).whereType<File>()) {
        // A new course pins its parts in its own folder (course_checks).
        if (!f.path.endsWith('.json') || inNewCourseFolder(f.path)) continue;
        final json = _decode(f);
        final practice = json['practice'];
        if (practice is! Map || practice['sections'] is! List) continue;
        final lesson = V1Lesson.fromJson(json);
        found[lesson.id] = [
          for (final s in lesson.practice.sections)
            '${s.kind.name}${s.required ? '' : '?'} ${s.title.en}',
        ];
      }
      expect(found, _pinnedParts);
    });
  });
}

/// Kind (`?` = not required) and task of each part, by index.
const _pinnedParts = <String, List<String>>{
  // O2-116 P3: every part of the five guitar tests is the learner's own check.
  'gtr-s1-test': [
    'selfCheck? Tuning',
    'selfCheck? Single notes',
    'selfCheck? Chords',
    'selfCheck? Changes and rhythm',
    'selfCheck? Open strings by ear',
  ],
  'gtr-s2-test': [
    'selfCheck? Change speed',
    'selfCheck? Accompaniment',
    'selfCheck? Chromatic technique',
    'selfCheck? Reading',
    'selfCheck? Motifs by ear',
  ],
  'gtr-s3-test': [
    'selfCheck? Power-chord riff',
    'selfCheck? Pentatonic',
    'selfCheck? Fingerstyle piece',
    'selfCheck? 12-bar blues',
    'selfCheck? Harmony',
  ],
  'gtr-s4-test-a': [
    'selfCheck? Barre chords',
    'selfCheck? Scale',
    'selfCheck? Reading',
    'selfCheck? Travis piece',
    'selfCheck? Study',
  ],
  'gtr-s4-test-b': [
    'selfCheck? Barre chords',
    'selfCheck? Scale',
    'selfCheck? Reading',
    'selfCheck? Bends and pre-bends',
    'selfCheck? 24-bar solo',
  ],
  'ear-s1-test': [
    'clap Pulse: 8 claps at ♩=60, 80 and 100',
    'clap Pulse: a new four-bar rhythm at ♩=70',
    'drill Pitch: high or low and contour',
    'drill Pitch: same or different (on-screen version)',
    'selfCheck? Pitch: sing 6 notes back',
    'clap Rhythm reading: 4 new two-bar lines at ♩=70',
    'drill Note reading: 20 notes from both clefs',
  ],
  'ear-s2-m08-06': [
    'drill Chords: major or minor (3)',
    'drill Keys from the signature (3)',
    'drill Melody: two three-note dictations',
    'selfCheck? Sight-singing: one four-bar line',
    'drill Sight-singing: which staff matches? (on-screen version)',
  ],
  'ear-s2-test': [
    'selfCheck? Scale and solfège: sing the scale and 6 degrees',
    'drill Scale: where are the half steps? (on-screen version)',
    'drill Degrees over the drone (on-screen version)',
    'drill Intervals: name 12',
    'selfCheck? Intervals: sing 6',
    'drill Intervals: 6 more pairs (on-screen version)',
    'drill Rhythm dictation: write 2 two-bar rhythms',
    'clap Rhythm: clap a two-bar rhythm at ♩=70',
    'drill Chords: major or minor (6)',
    'drill Melody: one three-note dictation',
    'selfCheck? Sight-singing: one four-bar line',
    'drill Sight-singing: which staff matches? (on-screen version)',
  ],
  // O2-166: these piano lessons had no parts before, and the piano course has never
  // been open to a user: no stored pass can name one of these places yet.
  'pno-s1-test': [
    'keys Keyboard: 8 named keys',
    'keys Right hand: a new eight-bar line at ♩=80',
    'keys Left hand and hands in turn: a new eight-bar line at ♩=76',
    'clap Rhythm reading: clap a new four-bar line at ♩=70',
  ],
  'pno-s2-m09-11': ['keys Read a new eight-bar line at ♩=66'],
  'pno-s2-test': [
    'keys Pentascales at ♩=100',
    'keys Scales at ♩=80',
    'keys Broken triads at ♩=80',
    'keys Two hands: a new eight-bar piece at ♩=76',
    'keys Sight-reading: a new eight-bar line at ♩=66',
  ],
  'pno-s3-m13-12': ['keys Play a new sixteen-bar lead sheet at ♩=72'],
  'pno-s3-test': [
    'keys Scales over two octaves at ♩=69',
    'keys Chromatic scale at ♩=60',
    'keys Accompaniment: a new sixteen-bar left-hand part at ♩=80',
    'keys Lead sheet: a new sixteen-bar melody with chord roots at ♩=72',
    'keys Minuet in G, right hand, at ♩=80',
  ],
};
