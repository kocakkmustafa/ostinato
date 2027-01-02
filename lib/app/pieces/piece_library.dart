/// The pieces that may be offered, found by course and level.
library;

import 'dart:convert';

import 'licence_proof.dart';
import 'piece.dart';

final class PieceLibrary {
  const PieceLibrary._(this.pieces, this.rejected);

  /// Keeps the pieces with a complete licence proof. The others are never
  /// offered and are listed in [rejected]. A piece id that occurs twice is
  /// rejected the second time.
  factory PieceLibrary(
    Iterable<Piece> all, {
    required Map<String, PieceSource> sources,
  }) {
    final kept = <Piece>[];
    final rejected = <String, List<String>>{};
    final seen = <String>{};
    for (final piece in all) {
      final faults = seen.add(piece.id)
          ? licenceFaults(piece, sources)
          : ['id used twice'];
      if (faults.isEmpty) {
        kept.add(piece);
      } else {
        (rejected[piece.id] ??= []).addAll(faults);
      }
    }
    kept.sort((a, b) {
      final byCourse = a.course.index.compareTo(b.course.index);
      return byCourse != 0 ? byCourse : a.level.compareTo(b.level);
    });
    return PieceLibrary._(List.unmodifiable(kept), Map.unmodifiable(rejected));
  }

  /// Reads the text of the course files (a list of pieces each) and of the
  /// source file (id to source). Throws a [FormatException] on a wrong file.
  factory PieceLibrary.fromJson({
    required Iterable<String> courseFiles,
    required String sourceFile,
  }) {
    final sources = jsonDecode(sourceFile);
    if (sources is! Map<String, dynamic>) {
      throw const FormatException('the source file is not a map');
    }
    return PieceLibrary(
      [
        for (final file in courseFiles)
          for (final entry in _list(file)) Piece.fromJson(entry),
      ],
      sources: {
        for (final MapEntry(:key, :value) in sources.entries)
          key: PieceSource.fromJson(key, value as Map<String, dynamic>),
      },
    );
  }

  /// Ordered by course, then level, then the order of the files.
  final List<Piece> pieces;

  /// Piece id to what its proof lacks.
  final Map<String, List<String>> rejected;

  /// The pieces of one course, narrowed by [level] and [kind] when given.
  List<Piece> find(PieceCourse course, {int? level, PieceKind? kind}) => [
    for (final piece in pieces)
      if (piece.course == course &&
          (level == null || piece.level == level) &&
          (kind == null || piece.kind == kind))
        piece,
  ];

  /// The levels of [course] that have at least one piece, lowest first.
  List<int> levelsOf(PieceCourse course) =>
      {for (final piece in find(course)) piece.level}.toList();
}

Iterable<Map<String, dynamic>> _list(String file) {
  final value = jsonDecode(file);
  if (value is! List || value.any((e) => e is! Map<String, dynamic>)) {
    throw const FormatException('a course file is not a list of pieces');
  }
  return value.cast<Map<String, dynamic>>();
}
