// O2-086: the real merge (rust/src/sync/merge.rs) through the real bridge, with
// the app's own record types. A wrong or newer record is an error the app can
// catch: never a crash, never a value that was cut to fit. The rules of the
// merge itself are tested in Rust (rust/parity/tests/sync_*.rs).
import 'dart:convert';

import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart'
    show ExternalLibrary;
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/practice_record_parts.dart';
import 'package:ostinato/app/sync/progress_bridge.dart';
import 'package:ostinato/app/test_flow/test_flow_store.dart';
import 'package:ostinato/src/rust/api.dart';
import 'package:ostinato/src/rust/frb_generated.dart';

import 'support/rust_host_library.dart';

const _phone = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const _tablet = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
const _lesson = 'gtr-s1-m02-02';
final _day = DateTime.utc(2026, 12, 22, 9, 30, 15, 123);

final _practice = V1PracticeRecord(
  lessonId: _lesson,
  runs: 4,
  runsByDevice: const {_phone: 2, _tablet: 7},
  bestAccuracy: .8449,
  bestHeard: 1,
  bestBpm: 120,
  bests: [
    BestAttempt(
      criteria: 1,
      passed: true,
      bpm: 120,
      correct: 29,
      different: 2,
      unheard: 1,
      at: _day,
    ),
    BestAttempt(
      criteria: 2,
      passed: false,
      bpm: 80,
      correct: 3,
      different: 0,
      unheard: 29,
      at: _day,
    ),
  ],
  lastRunAt: _day.add(const Duration(days: 1)),
  passedAt: _day,
  passedBpm: 60,
  completedAt: _day,
  completedBpm: 120,
  completedCriteria: 1,
  generation: 3,
);

ProgressRecord _record({
  V1PracticeRecord? practice,
  V1LessonCheck? check,
  Map<int, TestSectionResult> parts = const {},
  int generation = 3,
  int format = progressFileFormat,
  String deviceId = _phone,
  String courseId = 'gtr',
}) => progressRecordOf(
  courseId: courseId,
  lessonId: _lesson,
  generation: generation,
  updatedAt: _day,
  deviceId: deviceId,
  format: format,
  practice: practice,
  check: check,
  parts: parts,
);

V1LessonCheck _check(V1CheckEvidence evidence) => V1LessonCheck(
  lessonId: _lesson,
  evidence: evidence,
  at: _day,
  generation: 3,
);

ProgressLedger _ledger(List<ProgressRecord> records, {String account = 'a'}) =>
    ProgressLedger(accountId: account, records: records);

Future<ProgressRecord> _merge(ProgressRecord a, ProgressRecord b) async =>
    mergeProgress(mine: _ledger([a]), theirs: _ledger([b])).records.single;

Matcher _refused(ProgressErrorKind kind, String field) => throwsA(
  isA<ProgressError>()
      .having((e) => e.kind, 'kind', kind)
      .having((e) => e.field, 'field', field)
      .having((e) => e.lessonId, 'lessonId', _lesson),
);

Matcher _sameFieldsAs(ProgressRecord r) => isA<ProgressRecord>()
    .having((x) => jsonEncode(x.practice), 'practice', jsonEncode(r.practice))
    .having((x) => x.updatedAt, 'updatedAt', r.updatedAt);

void main() {
  // Before the library is loaded, so this group comes first.
  test('without the library a call is an error the app can catch', () async {
    await expectLater(
      () async => _merge(_record(), _record()),
      throwsA(isA<StateError>()),
    );
    expect(
      () => deleteProgress(record: _record(), at: 0, deviceId: _phone),
      throwsA(isA<StateError>()),
    );
  });

  group('bridge', () {
    setUpAll(
      () => RustLib.init(
        externalLibrary: ExternalLibrary.open(
          rustHostLibraryPath('ostinato_native'),
        ),
      ),
    );
    tearDownAll(RustLib.dispose);

    test('every stored field comes back as it was', () async {
      final parts = {
        for (final (i, passed) in [true, false, true].indexed)
          i: TestSectionResult(
            index: i,
            passed: passed,
            at: _day,
            criteria: i == 0 ? null : 1,
            generation: 3,
          ),
      };
      final check = _check(V1CheckEvidence.testPass);
      final sent = _record(practice: _practice, check: check, parts: parts);
      final back = await _merge(sent, sent);
      expect(jsonEncode(back.practice.toJson()), jsonEncode(_practice));
      expect(back.lessonCheck!.toJson(), check.toJson());
      expect(
        [for (final p in back.sections.values) p.toJson()],
        [for (final p in parts.values) p.toJson()],
      );
      expect(
        (back.format, back.courseId, back.deleted, back.deviceId),
        (progressFileFormat, 'gtr', false, _phone),
      );
      expect(back.updatedAt, _day.millisecondsSinceEpoch);
    });

    test('time is kept to the millisecond, a share to the millionth', () async {
      final sent = _record(
        practice: V1PracticeRecord(
          lessonId: _lesson,
          bestAccuracy: 2 / 3,
          lastRunAt: _day.add(const Duration(microseconds: 456)),
        ),
      );
      final once = await _merge(sent, sent);
      expect(once.practice.lastRunAt, _day);
      expect(once.practice.bestAccuracy, .666667);
      expect(await _merge(once, once), _sameFieldsAs(once));
    });

    test('a row of another lesson or generation is not relabelled', () {
      expect(
        () => _record(practice: _practice, generation: 4),
        throwsArgumentError,
      );
      expect(
        () => _record(check: _check(V1CheckEvidence.testPass), generation: 4),
        throwsArgumentError,
      );
      expect(
        () => _record(
          parts: {
            0: TestSectionResult(
              index: 0,
              passed: true,
              at: _day,
              generation: 2,
            ),
          },
        ),
        throwsArgumentError,
      );
      expect(
        () => _record(
          practice: const V1PracticeRecord(lessonId: 'gtr-s1-m02-03'),
        ),
        throwsArgumentError,
      );
    });

    test('runs made on two phones add up, a repeat changes nothing', () async {
      V1PracticeRecord runs(Map<String, int> byDevice) =>
          V1PracticeRecord(lessonId: _lesson, runs: 4, runsByDevice: byDevice);
      final a = _record(practice: runs({_phone: 1}));
      final b = _record(practice: runs({_tablet: 1}), deviceId: _tablet);
      var merged = await _merge(a, b);
      for (var i = 0; i < 3; i++) {
        merged = await _merge(merged, i.isEven ? a : b);
      }
      expect(merged.practice.runs, 6);
      expect(merged.runsBase, 4);
    });

    group('evidence', () {
      for (final evidence in V1CheckEvidence.values) {
        test('${evidence.json} travels by its stored name', () async {
          final r = _record(check: _check(evidence));
          expect(r.check!.evidence, evidence.json);
          expect((await _merge(r, r)).lessonCheck!.evidence, evidence);
          // The Rust side ranks it as Dart does.
          for (final other in V1CheckEvidence.values) {
            if (evidence == other) continue;
            final dart = mergeLessonCheck(_check(evidence), _check(other));
            final won = await _merge(r, _record(check: _check(other)));
            // At equal strength and time Dart keeps the first; Rust needs an
            // answer that does not depend on the order.
            if (_check(evidence).measured && _check(other).measured) continue;
            expect(won.lessonCheck!.evidence, dart.evidence);
          }
        });
      }

      for (final name in ['camera_pass', 'selfReport', '0', '']) {
        test('"$name" is an error, not a guess', () async {
          final bad = _record().withCheck(name);
          await expectLater(
            _merge(bad, _record()),
            _refused(ProgressErrorKind.invalidRecord, 'check'),
          );
          await expectLater(
            _merge(_record(), bad),
            _refused(ProgressErrorKind.invalidRecord, 'check'),
          );
        });
      }
    });

    test('a newer format is refused, whichever side it is on', () async {
      final newer = _record(format: progressFileFormat + 1);
      final refused = _refused(ProgressErrorKind.newerFormat, 'format');
      await expectLater(_merge(newer, _record()), refused);
      await expectLater(_merge(_record(), newer), refused);
      expect(
        () => deleteProgress(record: newer, at: 0, deviceId: _phone),
        refused,
      );
      // Format 1 rows are read by the app first (V1PracticeRecord.fromFormat1).
      await expectLater(
        _merge(_record(format: 1), _record()),
        _refused(ProgressErrorKind.invalidRecord, 'format'),
      );
    });

    test('a number that does not fit is refused, not cut', () async {
      V1PracticeRecord practice({int runs = 0, int? bpm, double? accuracy}) =>
          V1PracticeRecord(
            lessonId: _lesson,
            runs: runs,
            bestBpm: bpm,
            bestAccuracy: accuracy,
          );
      const max = 0x7fffffffffffffff;
      for (final (record, field) in [
        // Cut to 32 bits these would read 5, 0 and 4294967295.
        (practice(runs: 0x100000005), 'runs_base'),
        (practice(runs: 0x100000000), 'runs_base'),
        (practice(runs: -1), 'runs_base'),
        (practice(runs: max), 'runs_base'),
        (practice(bpm: 65536 + 90), 'best_bpm'),
        (practice(accuracy: double.nan), 'best_accuracy'),
        (practice(accuracy: 1.5), 'best_accuracy'),
      ]) {
        await expectLater(
          _merge(_record(practice: record), _record()),
          _refused(ProgressErrorKind.invalidRecord, field),
        );
      }
      // The bridge still works, and the largest value passes whole.
      final largest = _record(practice: practice(runs: 0xffffffff));
      expect((await _merge(largest, largest)).runsBase, 0xffffffff);
    });

    test('the course is the prefix of the lesson, not the app', () async {
      for (final course in ['ear', 'ostinato', 'gtr-s1', '']) {
        await expectLater(
          _merge(_record(courseId: course), _record()),
          _refused(ProgressErrorKind.invalidRecord, 'course_id'),
        );
      }
    });

    test('one bad record stops the whole merge and is named', () async {
      final good = ProgressLedger(
        accountId: 'a',
        records: [_record(practice: _practice)],
      );
      await expectLater(
        () =>
            mergeProgress(mine: good, theirs: _ledger([_record(), _record()])),
        _refused(ProgressErrorKind.invalidRecord, 'lesson_id'),
      );
      await expectLater(
        () => mergeProgress(
          mine: good,
          theirs: _ledger([], account: 'b'),
        ),
        throwsA(
          isA<ProgressError>().having(
            (e) => e.kind,
            'kind',
            ProgressErrorKind.accountMismatch,
          ),
        ),
      );
    });

    group('delete and restart', () {
      final at = _day.millisecondsSinceEpoch;
      final live = _record(practice: _practice);
      ProgressRecord delete(ProgressRecord r) =>
          deleteProgress(record: r, at: at, deviceId: _phone)!;
      ProgressRecord restart(ProgressRecord r) =>
          restartProgress(record: r, at: at, deviceId: _tablet)!;

      test('each raises the generation by one; old work stays out', () async {
        final gone = delete(live);
        expect((gone.generation, gone.deleted), (4, true));
        expect(gone.practice.runs, 0);
        final late = _record(practice: _practice, deviceId: _tablet);
        expect((await _merge(late, gone)).deleted, isTrue);

        final again = restart(gone);
        expect((again.generation, again.deleted), (5, false));
        final merged = await _merge(await _merge(late, gone), again);
        expect((merged.generation, merged.practice.runs), (5, 0));
        expect((await _merge(merged, live)).practice.runs, 0);
      });

      test('deleting twice writes nothing, so a restart survives', () async {
        final gone = delete(live);
        expect(deleteProgress(record: gone, at: at, deviceId: _phone), isNull);
        // Another phone restarts meanwhile: the mark does not overtake it.
        expect((await _merge(gone, restart(gone))).deleted, isFalse);
      });

      test('there is nothing to restart on a live record', () {
        expect(restartProgress(record: live, at: at, deviceId: _phone), isNull);
      });
    });
  });
}

extension on ProgressRecord {
  ProgressRecord withCheck(String evidence) => ProgressRecord(
    format: format,
    courseId: courseId,
    lessonId: lessonId,
    generation: generation,
    deleted: deleted,
    updatedAt: updatedAt,
    deviceId: deviceId,
    runsBase: runsBase,
    runsByDevice: runsByDevice,
    bests: bests,
    check: ProgressCheck(evidence: evidence, at: updatedAt),
    parts: parts,
  );
}
