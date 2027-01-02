// Every piece needs a licence proof. The drafts in docs/song-drafts are held
// to it here, and made-up pieces show that the check can fail.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/pieces/licence_proof.dart';
import 'package:ostinato/app/pieces/piece.dart';
import 'package:ostinato/app/pieces/piece_library.dart';

import 'made_up.dart';

const _drafts = 'docs/song-drafts';

PieceLibrary draftLibrary() => PieceLibrary.fromJson(
  courseFiles: [
    for (final course in PieceCourse.values)
      File('$_drafts/pieces/${course.name}.json').readAsStringSync(),
  ],
  sourceFile: File('$_drafts/sources.json').readAsStringSync(),
);

List<String> _faultsOf(Map<String, dynamic> json) =>
    licenceFaults(Piece.fromJson(json), madeUpSources);

void main() {
  test('every drafted piece has its licence proof', () {
    final library = draftLibrary();
    expect(library.rejected, isEmpty);
    expect(library.pieces, isNotEmpty);
  });

  test('complete made-up proofs pass', () {
    expect(_faultsOf(ownPiece()), isEmpty);
    expect(_faultsOf(oldPiece()), isEmpty);
    expect(
      _faultsOf(
        oldPiece(composerDied: 'unknown', firstPrint: 1800, sources: ['notes']),
      ),
      isEmpty,
    );
  });

  test('a piece without a proof is not offered', () {
    final unproven = Piece.fromJson(ownPiece()..remove('proof'));
    final library = PieceLibrary([unproven], sources: madeUpSources);
    expect(library.pieces, isEmpty);
    expect(library.rejected, {
      'guitar-1-made-up': ['no licence proof'],
    });
  });

  test('each missing proof line is named', () {
    for (final field in [
      'composer',
      'composerDied',
      'date',
      'whyFree',
      'arrangement',
    ]) {
      for (final json in [ownPiece(), oldPiece()]) {
        (json['proof'] as Map<String, dynamic>).remove(field);
        expect(
          _faultsOf(json),
          contains('proof field missing: $field'),
          reason: field,
        );
      }
    }
    final blank = ownPiece();
    (blank['proof'] as Map<String, dynamic>)['whyFree'] = '  ';
    expect(_faultsOf(blank), ['proof field missing: whyFree']);
  });

  test('a public domain piece must be shown to be old enough', () {
    expect(_faultsOf(oldPiece(composerDied: 1927)), ['composer died too late']);
    expect(_faultsOf(oldPiece(composerDied: 1926)), isEmpty);
    for (final printed in [null, 1927]) {
      expect(
        _faultsOf(oldPiece(composerDied: 'unknown', firstPrint: printed)),
        ['unknown composer needs the year of an old print'],
      );
    }
    expect(_faultsOf(oldPiece(composerDied: 'long ago')), [
      'composerDied is neither a year nor unknown',
    ]);
  });

  test('a public domain piece must cite sources that are known', () {
    expect(_faultsOf(oldPiece(sources: [])), [
      'no source for the notes of this work',
      'no source for the years of this composer',
    ]);
    expect(_faultsOf(oldPiece(sources: ['notes'])), [
      'no source for the years of this composer',
    ]);
    expect(_faultsOf(oldPiece(sources: ['notes', 'dates', 'nowhere'])), [
      'unknown source nowhere',
    ]);
    final renamed = oldPiece()..['title'] = 'Another Tune';
    expect(_faultsOf(renamed), ['no source for the notes of this work']);
  });
}
