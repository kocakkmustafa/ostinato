import 'dart:math' as math;

/// O2-068 / O2-070: what real phones have shown about the listening engine of
/// this release, and the one decision that hangs on it (rule H-10,
/// `docs/device-day/OST-009-026-ON-KAYIT.md` section 4). Pure Dart.
///
/// The numbers are counts of the two main cells. They are never typed in from
/// memory: `test/ost009_verdict_test.dart` derives them from the measured runs
/// in `docs/device-day/verdict/runs/` and goes red when they differ.

/// One main cell: an ordinary home, a steel-string guitar, three takes.
final class MainCellEvidence {
  const MainCellEvidence({required this.notes, required this.wrongAccepts});

  /// No phone has measured this cell for this engine. Not the same as zero
  /// errors: nothing is known.
  const MainCellEvidence.notMeasured() : notes = 0, wrongAccepts = 0;

  /// Notes tried against the four wrong targets.
  final int notes;

  /// Notes for which at least one wrong target was called "correct".
  final int wrongAccepts;

  bool get measured => notes > 0;

  @override
  bool operator ==(Object other) =>
      other is MainCellEvidence &&
      other.notes == notes &&
      other.wrongAccepts == wrongAccepts;

  @override
  int get hashCode => Object.hash(notes, wrongAccepts);

  @override
  String toString() =>
      measured ? '$wrongAccepts of $notes notes' : 'not measured';
}

final class ListeningEvidence {
  const ListeningEvidence({required this.ana1, required this.ana2});

  /// ANA-1: iPhone, steel-string guitar, ordinary home.
  final MainCellEvidence ana1;

  /// ANA-2: Android phone, the same playing.
  final MainCellEvidence ana2;

  List<MainCellEvidence> get mainCells => [ana1, ana2];
}

/// The evidence this release ships with. No real phone has been measured yet.
const ListeningEvidence releaseListeningEvidence = ListeningEvidence(
  ana1: MainCellEvidence.notMeasured(),
  ana2: MainCellEvidence.notMeasured(),
);

/// Rule H-10: the upper 95 % limit of the wrong accepts in each main cell.
const double maxWrongAcceptUpper = .05;

/// Fewer notes cannot prove [maxWrongAcceptUpper] even without an error.
const int minNotesForProof = 73;

/// Upper limit of the two-sided 95 % Wilson interval of [errors] in [n].
double wilsonUpper95(int errors, int n) {
  if (n <= 0 || errors < 0 || errors > n) {
    throw ArgumentError('errors $errors not in 0..$n');
  }
  const z = 1.959963984540054;
  const z2 = z * z;
  final p = errors / n;
  final centre = p + z2 / (2 * n);
  final margin = z * math.sqrt(p * (1 - p) / n + z2 / (4 * n * n));
  return math.min(1, (centre + margin) / (1 + z2 / n));
}

/// What rule H-10 says about the correction card and its slower repeat.
enum CorrectionCardDecision {
  /// Both main cells hold: the card may be shown.
  open,

  /// A main cell with enough notes does not hold: the card comes out.
  remove,

  /// Too few notes were left to prove anything: ask for one more take first.
  askExtraTake,

  /// At least one main cell has no measurement at all.
  notMeasured,
}

/// Only [CorrectionCardDecision.open] shows the card. Every other answer, and
/// so every kind of not knowing, keeps it away from the player.
CorrectionCardDecision correctionCardDecision(ListeningEvidence evidence) {
  final cells = evidence.mainCells;
  bool provable(MainCellEvidence c) => c.notes >= minNotesForProof;
  bool holds(MainCellEvidence c) =>
      wilsonUpper95(c.wrongAccepts, c.notes) <= maxWrongAcceptUpper;
  if (cells.any((c) => provable(c) && !holds(c))) {
    return CorrectionCardDecision.remove;
  }
  if (cells.any((c) => !c.measured)) return CorrectionCardDecision.notMeasured;
  if (cells.any((c) => !provable(c))) {
    return CorrectionCardDecision.askExtraTake;
  }
  return CorrectionCardDecision.open;
}
