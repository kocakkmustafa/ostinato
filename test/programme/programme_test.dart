import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/programme/programme.dart';

const _items = {
  PracticeBlock.warmUp: ['w1', 'w2'],
  PracticeBlock.technique: ['t1', 't2', 't3'],
  PracticeBlock.piece: ['p1'],
  PracticeBlock.earOrReading: ['e1', 'e2'],
  PracticeBlock.review: ['r1', 'r2'],
};

void main() {
  test('3 to 5 sessions of exactly 10 to 20 minutes, every block present', () {
    for (var n = 3; n <= 5; n++) {
      for (var m = 10; m <= 20; m++) {
        final week = programmeWeek(
          items: _items,
          sessionsPerWeek: n,
          minutes: m,
        );
        expect(week, hasLength(n));
        for (final session in week) {
          expect(session.minutes, m);
          expect(session.slots.map((s) => s.block), PracticeBlock.values);
          expect(session.slots.every((s) => s.minutes > 0), isTrue);
        }
      }
    }
  });

  test('items come round in order, on into the next week', () {
    List<String> technique(int week) => [
      for (final s in programmeWeek(
        items: _items,
        sessionsPerWeek: 4,
        minutes: 15,
        week: week,
      ))
        s.slots[1].itemId,
    ];
    expect(technique(0), ['t1', 't2', 't3', 't1']);
    expect(technique(1), ['t2', 't3', 't1', 't2']);
  });

  test('a block without items gives its minutes away', () {
    final week = programmeWeek(
      items: {..._items, PracticeBlock.review: const []},
      sessionsPerWeek: 3,
      minutes: 20,
    );
    expect(week.first.minutes, 20);
    expect(
      week.first.slots.map((s) => s.block),
      isNot(contains(PracticeBlock.review)),
    );
    expect(
      programmeWeek(items: const {}, sessionsPerWeek: 3, minutes: 10),
      isEmpty,
    );
  });

  test('outside the limits is refused', () {
    for (final (n, m, w) in [
      (2, 15, 0),
      (6, 15, 0),
      (3, 9, 0),
      (3, 21, 0),
      (3, 15, -1),
    ]) {
      expect(
        () => programmeWeek(
          items: _items,
          sessionsPerWeek: n,
          minutes: m,
          week: w,
        ),
        throwsRangeError,
        reason: '$n $m $w',
      );
    }
  });
}
