// How pieces are stored and found by course and level.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/pieces/piece.dart';
import 'package:ostinato/app/pieces/piece_library.dart';

import 'licence_proof_test.dart' show draftLibrary;
import 'made_up.dart';

PieceLibrary _library(List<Map<String, dynamic>> pieces) => PieceLibrary([
  for (final json in pieces) Piece.fromJson(json),
], sources: madeUpSources);

List<String> _ids(List<Piece> pieces) => [for (final p in pieces) p.id];

void main() {
  test('pieces are found by course, level and kind', () {
    final library = _library([
      ownPiece(id: 'piano-1-a', course: 'piano'),
      oldPiece(),
      ownPiece(id: 'guitar-1-a'),
      ownPiece(id: 'guitar-1-b'),
    ]);
    expect(_ids(library.find(PieceCourse.guitar)), [
      'guitar-1-a',
      'guitar-1-b',
      'guitar-2-old',
    ]);
    expect(_ids(library.find(PieceCourse.guitar, level: 2)), ['guitar-2-old']);
    expect(_ids(library.find(PieceCourse.guitar, kind: PieceKind.own)), [
      'guitar-1-a',
      'guitar-1-b',
    ]);
    expect(library.find(PieceCourse.violin), isEmpty);
    expect(library.levelsOf(PieceCourse.guitar), [1, 2]);
    expect(library.levelsOf(PieceCourse.violin), isEmpty);
  });

  test('a second piece with the same id is rejected', () {
    final library = _library([ownPiece(), ownPiece()]);
    expect(library.pieces, hasLength(1));
    expect(library.rejected, {
      'guitar-1-made-up': ['id used twice'],
    });
  });

  test('a wrong piece or file throws', () {
    for (final change in <void Function(Map<String, dynamic>)>[
      (p) => p.remove('id'),
      (p) => p.remove('notes'),
      (p) => p['course'] = 'drums',
      (p) => p['level'] = 5,
      (p) => p['kind'] = 'licensed',
      (p) => p['tempo'] = 0,
      (p) => p['lowerLine'] = '',
    ]) {
      final json = ownPiece();
      change(json);
      expect(() => Piece.fromJson(json), throwsFormatException);
    }
    for (final (courses, sources) in [
      ('{}', '{}'),
      ('[1]', '{}'),
      ('[]', '[]'),
    ]) {
      expect(
        () =>
            PieceLibrary.fromJson(courseFiles: [courses], sourceFile: sources),
        throwsFormatException,
      );
    }
  });

  test('a wrongly written source entry throws the same way', () {
    const good = {'link': 'l', 'shows': 'notes', 'about': <Object?>[]};
    PieceLibrary read(Object? entry) => PieceLibrary.fromJson(
      courseFiles: const ['[]'],
      sourceFile: jsonEncode({'a': entry}),
    );
    expect(read(good).pieces, isEmpty);
    for (final (form, entry) in <(String, Object?)>[
      ('a number', 1),
      ('a text', 'x'),
      ('a list', <Object?>[]),
      ('nothing', null),
      ('about as a text', {...good, 'about': 'x'}),
      ('about as a map', {...good, 'about': <String, Object?>{}}),
      (
        'a number in about',
        {
          ...good,
          'about': [1],
        },
      ),
      ('no link', {...good}..remove('link')),
      ('a number as link', {...good, 'link': 1}),
      ('no shows', {...good}..remove('shows')),
    ]) {
      expect(() => read(entry), throwsFormatException, reason: form);
    }
  });

  test('a name in two languages is kept, half of one is refused', () {
    final piece = Piece.fromJson(
      ownPiece()..['title'] = <String, dynamic>{'en': 'Tune', 'tr': 'Ezgi'},
    );
    expect((piece.title, piece.titleTr), ('Tune', 'Ezgi'));
    expect(
      () => Piece.fromJson(
        ownPiece()..['title'] = <String, dynamic>{'en': 'Tune'},
      ),
      throwsFormatException,
    );
  });

  test('the two lines of a piano piece and a pickup bar are kept', () {
    final piece = Piece.fromJson(
      jsonDecode(
            jsonEncode(
              ownPiece(course: 'piano')
                ..['lowerLine'] = 'C3:w'
                ..['pickup'] = true,
            ),
          )
          as Map<String, dynamic>,
    );
    expect(piece.lowerLine, 'C3:w');
    expect(piece.pickup, isTrue);
  });

  test('every course and level of the drafts has an own piece', () {
    final library = draftLibrary();
    for (final course in PieceCourse.values) {
      for (var level = pieceLowestLevel; level <= pieceHighestLevel; level++) {
        expect(
          library.find(course, level: level, kind: PieceKind.own),
          isNotEmpty,
          reason: '${course.name} $level',
        );
      }
    }
  });
}
