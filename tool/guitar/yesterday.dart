// The stored entry the stage writes after a run with notes to repair, dated
// one day back. Only for `app.dart` beside it.
import 'package:ostinato/app/stage/ghost_store.dart';
import 'package:ostinato/app/stage/next_day_repeat.dart';

/// A bar that waits already stays as it is: the app may be opened again.
Future<void> leaveBarOfYesterday(GhostStore store, DateTime now) async {
  final state = await store.load();
  if (state.repeats.item != null || state.repeats.log.isNotEmpty) return;
  final day = DateTime(now.year, now.month, now.day - 1);
  await store.save(
    state.copyWith(
      repeats: RepeatState(
        item: NextDayRepeat(
          lessonId: 'gtr-s1-m02-02',
          bar: 0,
          bpm: 50,
          day: NextDayRepeatPolicy.dayOf(day),
          tries: const [RepeatResult.notYet],
        ),
      ),
    ),
  );
}
