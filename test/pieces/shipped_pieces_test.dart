// What the app package carries for the piece library: every piece with its
// licence proof, readable notes and a row in the licence list.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/pieces/piece.dart';
import 'package:ostinato/app/pieces/piece_assets.dart';
import 'package:ostinato/app/pieces/piece_library.dart';
import 'package:ostinato/app/pieces/piece_line.dart';

const _list = 'docs/legal/PIECE-LIBRARY.md';

PieceLibrary _shipped() => PieceLibrary.fromJson(
  courseFiles: [
    for (final course in shippedPieceCourses)
      File(pieceCourseAsset(course)).readAsStringSync(),
  ],
  sourceFile: File(pieceSourcesAsset).readAsStringSync(),
);

List<String> _row(Piece p) => [
  p.id,
  p.title,
  '${p.proof!.composer}',
  '${p.proof!.composerDied}',
  '${p.proof!.date}',
  '${p.proof!.whyFree}',
];

void main() {
  test('every shipped piece has its licence proof', () {
    final library = _shipped();
    expect(library.rejected, isEmpty);
    for (final course in shippedPieceCourses) {
      expect(library.levelsOf(course), [1, 2, 3, 4], reason: course.name);
    }
  });

  test('no piece file is outside the shipped courses', () {
    final files = [
      for (final f in Directory('content/pieces').listSync())
        f.path.replaceAll(r'\', '/'),
    ]..sort();
    expect(
      files,
      [
        for (final course in [
          ...shippedPieceCourses,
        ]..sort((a, b) => a.name.compareTo(b.name)))
          pieceCourseAsset(course),
        pieceSourcesAsset,
      ]..sort(),
    );
    final pubspec = File('pubspec.yaml').readAsStringSync();
    for (final file in files) {
      expect(pubspec, contains('- $file\n'), reason: file);
    }
  });

  test('every shipped piece stands in the licence list, and only those', () {
    final rows = [
      for (final line in File(_list).readAsLinesSync())
        if (line.startsWith('| ') && !line.startsWith('| Piece |'))
          [
            for (final cell in line.substring(1, line.length - 1).split('|'))
              cell.trim(),
          ],
    ];
    expect(rows, unorderedEquals([for (final p in _shipped().pieces) _row(p)]));
  });

  test('every shipped line can be read', () {
    for (final piece in _shipped().pieces) {
      final bars = pieceBars(piece.notes);
      expect(bars, isNotEmpty, reason: piece.id);
      if (piece.lowerLine case final lower?) {
        expect(pieceBars(lower), hasLength(bars.length), reason: piece.id);
      }
      if (piece.kind == PieceKind.own) {
        expect(piece.titleTr, isNotNull, reason: piece.id);
      }
    }
  });
}
