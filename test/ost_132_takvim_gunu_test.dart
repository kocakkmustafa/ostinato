// OST-132: ONE `today` per operation (the review screen's calendar-day line
// was removed with the live camera path, OST-074).
//
// The weekly goal store reads the clock ONCE per operation: the entry it
//     records and the status it reports use the same day, also when midnight
//     passes between two clock reads; entries dated after today (clock set
//     back) wait for their day and never count early.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/retention/weekly_goal.dart';
import 'package:ostinato/app/retention/weekly_goal_store.dart';

void main() {
  group('weekly goal store: one today per operation', () {
    late Directory root;
    setUp(() async {
      root = await Directory.systemTemp.createTemp('ost132_');
    });
    tearDown(() async {
      if (await root.exists()) await root.delete(recursive: true);
    });

    const offset = Duration(hours: 3);

    /// A clock that moves on [step] with EVERY reading (the learner is
    /// practising when midnight passes).
    WeeklyGoalStore ticking(DateTime start, Duration step, List<DateTime> log) {
      var now = start;
      return WeeklyGoalStore(
        directoryProvider: () async => root,
        clock: () {
          final reading = now;
          log.add(reading);
          now = now.add(step);
          return LocalInstant(reading, offset);
        },
      );
    }

    WeeklyGoalStore fixed(DateTime utc) => WeeklyGoalStore(
      directoryProvider: () async => root,
      clock: () => LocalInstant(utc, offset),
    );

    test('midnight between two readings: entry and status agree', () async {
      // 20:59:59 UTC Sunday is 23:59:59 Sunday in UTC+3; the next reading is
      // already Monday 00:00:01 (a new week).
      final log = <DateTime>[];
      final store = ticking(
        DateTime.utc(2026, 11, 8, 20, 59, 59),
        const Duration(seconds: 2),
        log,
      );
      final status = await store.recordOffAppPractice();
      expect(log, hasLength(1), reason: 'the clock is read once');
      expect(status.today, LocalDay(2026, 11, 8));
      expect(status.weekStart, LocalDay(2026, 11, 2));
      expect(status.practiceDays, 1);
      expect(status.todayPracticed, isTrue);
    });

    test('a goal change reads the clock once too', () async {
      final log = <DateTime>[];
      final store = ticking(
        DateTime.utc(2026, 11, 8, 20, 59, 59),
        const Duration(seconds: 2),
        log,
      );
      final status = await store.setGoal(5);
      expect(log, hasLength(1));
      expect(status.today, LocalDay(2026, 11, 8));
      expect(status.goal, 5);
    });

    test('evaluate without a day reads the clock once for it', () async {
      final log = <DateTime>[];
      final store = ticking(
        DateTime.utc(2026, 11, 8, 20, 59, 59),
        const Duration(seconds: 2),
        log,
      );
      final status = store.evaluate(const WeeklyGoalData());
      expect(log, hasLength(1));
      expect(status.today, LocalDay(2026, 11, 8));
    });

    test('load reads the clock once', () async {
      final log = <DateTime>[];
      final store = ticking(
        DateTime.utc(2026, 11, 8, 20, 59, 59),
        const Duration(seconds: 2),
        log,
      );
      await store.load();
      expect(log, hasLength(1));
    });

    test(
      'an entry dated after today (clock set back) waits for its day',
      () async {
        // Practised on Wednesday 2026-11-04, then the clock goes back to Monday.
        await fixed(DateTime.utc(2026, 11, 4, 9)).recordOffAppPractice();
        final monday = await fixed(DateTime.utc(2026, 11, 2, 9)).load();
        expect(monday.today, LocalDay(2026, 11, 2));
        expect(monday.practiceDays, 0, reason: 'Wednesday has not come yet');
        expect(monday.streakWeeks, 0);
        // A real practice on Monday counts alone; Wednesday still waits.
        final after = await fixed(
          DateTime.utc(2026, 11, 2, 10),
        ).recordOffAppPractice();
        expect(after.practiceDays, 1);
        expect(after.todayPracticed, isTrue);
        // Wednesday arrives: both days count, once each.
        final wednesday = await fixed(DateTime.utc(2026, 11, 4, 12)).load();
        expect(wednesday.practiceDays, 2);
      },
    );

    test(
      'a goal chosen in the "future" does not change the past weeks',
      () async {
        await fixed(DateTime.utc(2026, 11, 18, 9)).setGoal(6); // week of 11-16
        final earlier = await fixed(DateTime.utc(2026, 11, 3, 9)).load();
        expect(earlier.goal, isNot(6));
        final later = await fixed(DateTime.utc(2026, 11, 18, 10)).load();
        expect(later.goal, 6);
      },
    );

    test('the clock set back inside one day keeps the day', () async {
      await fixed(DateTime.utc(2026, 11, 3, 14)).recordOffAppPractice();
      final status = await fixed(
        DateTime.utc(2026, 11, 3, 6),
      ).recordOffAppPractice();
      expect(status.practiceDays, 1, reason: 'the same day counts once');
    });
  });
}
