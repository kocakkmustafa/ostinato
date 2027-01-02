/// Past lessons to play again. Pure: the caller passes the day and how a
/// stored instant becomes a local day. Nothing is judged and stored progress
/// is not changed. Ear training has its own schedule (`course/`).
library;

import '../practice/loop/v1_course_catalog.dart';
import '../retention/weekly_goal.dart';

/// A finished lesson comes back after this many days without it.
const int reviewAfterDays = 7;

/// Finished lessons (level tests left out) not touched for [reviewAfterDays],
/// longest ago first. [reviewedOn] holds later reviews that the stored record
/// does not show, such as a self-checked lesson played again.
List<String> reviewDue({
  required V1CourseState state,
  required LocalDay today,
  required LocalDay Function(DateTime) dayOf,
  Map<String, LocalDay> reviewedOn = const {},
  int limit = 5,
}) {
  RangeError.checkNotNegative(limit, 'limit');
  final due = <({String id, LocalDay last})>[];
  for (final lesson in state.catalog.lessons) {
    if (state.catalog.unitOf(lesson.id).isTest || !state.isDone(lesson)) {
      continue;
    }
    final record = state.records[lesson.id];
    final days = [
      for (final at in [
        record?.lastRunAt,
        record?.passedAt,
        record?.completedAt,
        state.checks[lesson.id]?.at,
      ])
        if (at != null) dayOf(at),
      ?reviewedOn[lesson.id],
    ]..sort();
    if (days.isEmpty) continue;
    if (today.epochDay - days.last.epochDay >= reviewAfterDays) {
      due.add((id: lesson.id, last: days.last));
    }
  }
  due.sort((a, b) {
    final byDay = a.last.compareTo(b.last);
    return byDay != 0 ? byDay : a.id.compareTo(b.id);
  });
  return [for (final d in due.take(limit)) d.id];
}
