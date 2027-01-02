import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/programme/daily_routine.dart';
import 'package:ostinato/app/programme/programme.dart';
import 'package:ostinato/app/retention/weekly_goal.dart';

final _week = programmeWeek(
  items: const {
    PracticeBlock.warmUp: ['w1', 'w2', 'w3'],
    PracticeBlock.piece: ['p1'],
    PracticeBlock.review: ['r1'],
  },
  sessionsPerWeek: 3,
  minutes: 12,
);

// 2027-01-04 is a Monday.
LocalDay _day(int d) => LocalDay(2027, 1, d);

DailyRoutine? _on(int today, Set<int> practised, {int first = 1}) =>
    dailyRoutine(
      week: _week,
      today: _day(today),
      practisedDays: {for (final d in practised) _day(d)},
      firstDayOfWeek: first,
    );

void main() {
  test('the next session counts the days practised this week only', () {
    expect(_on(4, {})!.sessionNumber, 1);
    // Sunday the 3rd belongs to the week before.
    expect(_on(6, {3, 4})!.sessionNumber, 2);
    expect(_on(6, {3, 4}, first: DateTime.sunday)!.sessionNumber, 3);
    // A later day (a changed clock) is not counted.
    expect(_on(5, {9})!.sessionNumber, 1);
  });

  test('a short routine after practice today or a full week', () {
    final today = _on(5, {5})!;
    expect(today.sessionNumber, isNull);
    expect(today.practisedToday, isTrue);
    expect(today.session.minutes, shortRoutineMinutes);
    expect(today.session.slots.map((s) => s.block), [
      PracticeBlock.warmUp,
      PracticeBlock.review,
    ]);
    final full = _on(8, {4, 5, 6})!;
    expect(full.sessionNumber, isNull);
    expect(full.practisedToday, isFalse);
  });

  test('without the short blocks the first slot is used; empty week none', () {
    final only = programmeWeek(
      items: const {
        PracticeBlock.piece: ['p1'],
      },
      sessionsPerWeek: 3,
      minutes: 10,
    );
    final routine = dailyRoutine(
      week: only,
      today: _day(5),
      practisedDays: {_day(5)},
    )!;
    expect(routine.session.slots.single.itemId, 'p1');
    expect(
      dailyRoutine(week: const [], today: _day(5), practisedDays: const {}),
      isNull,
    );
  });
}
