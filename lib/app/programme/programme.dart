/// A week of practice sessions. Pure: the same request gives the same week;
/// it names no calendar day and does not touch the weekly goal.
library;

/// The parts of a session, in the order they are played.
enum PracticeBlock {
  warmUp(3),
  technique(5),
  piece(6),
  earOrReading(3),
  review(3);

  const PracticeBlock(this.weight);

  /// Share of the session's minutes.
  final int weight;
}

const int minSessionsPerWeek = 3;
const int maxSessionsPerWeek = 5;
const int minSessionMinutes = 10;
const int maxSessionMinutes = 20;

final class ProgrammeSlot {
  const ProgrammeSlot(this.block, this.itemId, this.minutes);

  final PracticeBlock block;

  /// The lesson or exercise to work on in this slot.
  final String itemId;
  final int minutes;
}

final class ProgrammeSession {
  const ProgrammeSession(this.slots);
  final List<ProgrammeSlot> slots;

  int get minutes => slots.fold(0, (sum, s) => sum + s.minutes);
}

/// [items] lists what may fill each block, in the order it should come round.
/// A block without items gives its minutes to the others.
List<ProgrammeSession> programmeWeek({
  required Map<PracticeBlock, List<String>> items,
  required int sessionsPerWeek,
  required int minutes,
  int week = 0,
}) {
  RangeError.checkValueInInterval(
    sessionsPerWeek,
    minSessionsPerWeek,
    maxSessionsPerWeek,
    'sessionsPerWeek',
  );
  RangeError.checkValueInInterval(
    minutes,
    minSessionMinutes,
    maxSessionMinutes,
    'minutes',
  );
  RangeError.checkNotNegative(week, 'week');
  final blocks = [
    for (final b in PracticeBlock.values)
      if (items[b]?.isNotEmpty ?? false) b,
  ];
  if (blocks.isEmpty) return const [];
  final split = splitMinutes(blocks, minutes);
  return [
    for (var s = 0; s < sessionsPerWeek; s++)
      ProgrammeSession([
        for (final b in blocks)
          ProgrammeSlot(
            b,
            items[b]![(week * sessionsPerWeek + s) % items[b]!.length],
            split[b]!,
          ),
      ]),
  ];
}

/// Whole minutes by weight (largest remainder, ties in block order); the sum
/// is [minutes].
Map<PracticeBlock, int> splitMinutes(List<PracticeBlock> blocks, int minutes) {
  final total = blocks.fold(0, (sum, b) => sum + b.weight);
  final result = {for (final b in blocks) b: minutes * b.weight ~/ total};
  final left = minutes - result.values.fold<int>(0, (sum, m) => sum + m);
  final byRemainder = [...blocks]
    ..sort((a, b) {
      final r = (minutes * b.weight % total) - (minutes * a.weight % total);
      return r != 0 ? r : a.index - b.index;
    });
  for (final b in byRemainder.take(left)) {
    result[b] = result[b]! + 1;
  }
  return result;
}
