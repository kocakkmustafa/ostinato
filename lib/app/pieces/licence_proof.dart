/// Decides whether the stored proof of a piece is enough to offer it.
library;

import 'piece.dart';

/// A person whose notes are used must have died in this year or earlier (life
/// plus 100 years, the longest term the project counts with). A tune without a
/// known composer must have been in print by this year.
const int pieceFreeUpToYear = 1926;

/// What is missing or wrong in the licence proof of [piece], one line each.
/// An empty list means the proof is complete. It checks that the proof is
/// there and consistent, not that its statements are true. The lines are for
/// developers, not for the screen.
List<String> licenceFaults(Piece piece, Map<String, PieceSource> sources) {
  final proof = piece.proof;
  if (proof == null) return ['no licence proof'];
  final died = proof.composerDied;
  final faults = <String>[
    for (final (name, value) in [
      ('composer', proof.composer),
      ('composerDied', died),
      ('date', proof.date),
      ('whyFree', proof.whyFree),
      ('arrangement', proof.arrangement),
    ])
      if (value == null) 'proof field missing: $name',
    for (final id in proof.sources)
      if (!sources.containsKey(id)) 'unknown source $id',
  ];
  if (piece.kind == PieceKind.own) return faults;

  if (died is int) {
    if (died > pieceFreeUpToYear) faults.add('composer died too late');
  } else if (died == 'unknown') {
    final printed = proof.firstPrint;
    if (printed == null || printed > pieceFreeUpToYear) {
      faults.add('unknown composer needs the year of an old print');
    }
  } else if (died != null) {
    faults.add('composerDied is neither a year nor unknown');
  }
  final cited = [for (final id in proof.sources) ?sources[id]];
  if (!cited.any((s) => s.shows == 'notes' && s.about.contains(piece.title))) {
    faults.add('no source for the notes of this work');
  }
  if (died is int &&
      !cited.any(
        (s) => s.shows == 'dates' && s.about.contains(proof.composer),
      )) {
    faults.add('no source for the years of this composer');
  }
  return faults;
}
