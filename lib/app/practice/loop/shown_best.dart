import 'practice_outcome.dart';
import 'practice_progress_store.dart';
import 'practice_record_parts.dart';

/// O2-085-T2: what the learner sees as "best" for one lesson. This is the only
/// place that decides it; a screen never reads the highs or
/// `V1PracticeRecord.bests` itself. The rule and its reasons: section 6 of
/// `docs/sync/O2-086-D-record-fields.md`.
///
/// Either one real run ([ShownAttempt]) or three separate highs
/// ([ShownHighs]). They are two types so that no caller can show the highs as
/// one result by accident.
sealed class ShownBest {
  const ShownBest();

  /// The best attempt of the newest criteria version in [r], once it is passed
  /// and at least as fast as the old best tempo. Without an old tempo any
  /// whole run will do. Until then the old highs. An attempt of an older
  /// version never steps in for the newest one.
  factory ShownBest.of(V1PracticeRecord r) {
    final newest = r.bests.isEmpty ? null : r.bests.last;
    final oldTempo = r.bestBpm;
    // An accuracy stored before O2-070 when no run reached the heard bar.
    final accuracy = r.bestHeard != null && _hardlyHeard(r.bestHeard!)
        ? null
        : r.bestAccuracy;
    if (newest != null &&
        (oldTempo == null || (newest.passed && newest.bpm >= oldTempo))) {
      return ShownAttempt(
        newest,
        belowHighs:
            _below(_accuracy(newest), accuracy) ||
            _below(_heard(newest), r.bestHeard),
      );
    }
    return ShownHighs(heard: r.bestHeard, accuracy: accuracy, bpm: oldTempo);
  }

  /// A share as every screen shows it, in whole percent.
  static int percent(double share) => (share * 100).round();

  /// A heard share. Under the bar it never rounds up to the bar (O2-070).
  static int heardPercent(double share) =>
      _hardlyHeard(share) ? (share * 100 + 1e-9).floor() : percent(share);

  /// Null when no note could be decided, or when too little was heard to say
  /// anything about the playing (O2-070).
  static double? _accuracy(BestAttempt a) =>
      a.decided == 0 || _hardlyHeard(_heard(a)) ? null : a.correct / a.decided;

  static bool _hardlyHeard(double heard) =>
      heard < PassCriteria.defaultMinHeard - 1e-9;

  static double _heard(BestAttempt a) => a.decided / a.total;

  static bool _below(double? shown, double? high) =>
      high != null && (shown == null || percent(shown) < percent(high));
}

/// One whole run: tempo, heard and accuracy belong together.
final class ShownAttempt extends ShownBest {
  const ShownAttempt(this.attempt, {required this.belowHighs});
  final BestAttempt attempt;

  /// Another run had a higher accuracy or heard share, so a number shown for
  /// this attempt can be lower than the one shown before. The screen says so.
  final bool belowHighs;

  bool get passed => attempt.passed;
  int get bpm => attempt.bpm;
  double get heard => ShownBest._heard(attempt);

  /// Null when nothing can be said about the playing.
  double? get accuracy => ShownBest._accuracy(attempt);
}

/// Three separate highs, possibly from three runs. Each needs its own label.
final class ShownHighs extends ShownBest {
  const ShownHighs({this.heard, this.accuracy, this.bpm});
  final double? heard, accuracy;
  final int? bpm;

  bool get isEmpty => heard == null && accuracy == null && bpm == null;
}
