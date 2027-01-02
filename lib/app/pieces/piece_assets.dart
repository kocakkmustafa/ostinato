/// The pieces as the app package carries them.
library;

import 'package:flutter/services.dart';

import '../ostinato_release_policy.dart';
import 'piece.dart';
import 'piece_library.dart';

const String pieceSourcesAsset = 'content/pieces/sources.json';

String pieceCourseAsset(PieceCourse course) =>
    'content/pieces/${course.name}.json';

/// The courses that have shipped pieces and are open in this build.
const List<PieceCourse> shippedPieceCourses = [
  PieceCourse.guitar,
  if (ostinatoPianoAvailable) PieceCourse.piano,
  if (ostinatoVoiceAvailable) PieceCourse.voice,
];

/// Only pieces with a complete licence proof are in the result.
Future<PieceLibrary> loadPieceLibrary(AssetBundle bundle) async =>
    PieceLibrary.fromJson(
      courseFiles: [
        for (final course in shippedPieceCourses)
          await bundle.loadString(pieceCourseAsset(course)),
      ],
      sourceFile: await bundle.loadString(pieceSourcesAsset),
    );
