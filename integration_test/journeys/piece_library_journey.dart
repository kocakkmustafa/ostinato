import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/ostinato_release_policy.dart';
import 'package:ostinato/app/pieces/piece_library_screen.dart';
import 'package:ostinato/app/stage/stage_home_screen.dart';

import '../support/journey.dart';

/// The piece library, from the list to a piece and back, with the files as the
/// package carries them. Its switch is off, so there is no way in yet: the
/// journey first sees that no row is there, then opens the screen itself.
Finder _key(String key) => find.byKey(Key(key));

void pieceLibraryJourneys() {
  journey('piece library: no entry while closed, list, piece, back', (j) async {
    expect(ostinatoPieceLibraryAvailable, isFalse);
    await j.start(welcomed: true);
    await j.until(find.byType(StageHomeScreen), 'the stage opens');
    await j.tap(_key('stage-handle-other'), 'another practice');
    await j.until(_key('stage-instr-guitar'), 'the layer opens');
    expect(_key('stage-pieces-entry'), findsNothing);

    j.tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .push<void>(
          MaterialPageRoute<void>(builder: (_) => const PieceLibraryScreen()),
        )
        .ignore();
    final list = _key('piece-library');
    await j.until(_key('piece-guitar-1-own1'), 'the guitar pieces are listed');
    await j.picture('pieces-1-list');
    await j.tap(_key('piece-course-piano'), 'the piano pieces');
    await j.scrollTo(_key('piece-piano-4-petzold'), list);
    await j.tap(_key('piece-piano-4-petzold'), 'an old work');
    await j.until(_key('piece-page'), 'the piece opens');
    expect(find.text('Christian Petzold'), findsOneWidget);
    await j.picture('pieces-2-piece');
    await j.tap(_key('piece-back'), 'back');
    await j.until(list, 'the list is back');
    await j.tap(_key('piece-course-voice'), 'the voice pieces');
    await j.until(_key('piece-voice-1-frere'), 'the voice pieces are listed');
  });
}
