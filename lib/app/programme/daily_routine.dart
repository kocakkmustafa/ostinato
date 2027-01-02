/// What to do today. Pure: the caller passes the day; the practised days are
/// read, never written.
library;

import '../retention/weekly_goal.dart';
import 'programme.dart';

/// Length of the short routine outside the week's sessions.
const int shortRoutineMinutes = 10;

final class DailyRoutine {
  const DailyRoutine({
    required this.session,
    required this.sessionNumber,
    required this.practisedToday,
  });

  final ProgrammeSession session;

  /// 1-based place in the week; null for the short, optional routine.
  final int? sessionNumber;
  final bool practisedToday;
}

/// The next session of [week] while it has one and nothing was practised
/// [today]; else a short warm-up and review from the week's own items. Null
/// when there is nothing to practise.
DailyRoutine? dailyRoutine({
  required List<ProgrammeSession> week,
  required LocalDay today,
  required Set<LocalDay> practisedDays,
  int firstDayOfWeek = DateTime.monday,
}) {
  if (week.isEmpty) return null;
  final start = today.addDays(-((today.weekday - firstDayOfWeek) % 7));
  final done = practisedDays
      .where((d) => d.compareTo(start) >= 0 && d.compareTo(today) < 0)
      .length;
  final practisedToday = practisedDays.contains(today);
  if (!practisedToday && done < week.length) {
    return DailyRoutine(
      session: week[done],
      sessionNumber: done + 1,
      practisedToday: false,
    );
  }
  return DailyRoutine(
    session: _short(week[done % week.length]),
    sessionNumber: null,
    practisedToday: practisedToday,
  );
}

ProgrammeSession _short(ProgrammeSession full) {
  const wanted = {PracticeBlock.warmUp, PracticeBlock.review};
  var slots = [
    for (final s in full.slots)
      if (wanted.contains(s.block)) s,
  ];
  if (slots.isEmpty) slots = [full.slots.first];
  final split = splitMinutes([
    for (final s in slots) s.block,
  ], shortRoutineMinutes);
  return ProgrammeSession([
    for (final s in slots) ProgrammeSlot(s.block, s.itemId, split[s.block]!),
  ]);
}
