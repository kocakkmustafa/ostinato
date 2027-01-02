// OS-48: the two piece library screens at the largest text, in every language:
// nothing overflows and nothing is cut. Both draw their body in `PieceFrame`.
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/pieces/piece.dart';
import 'package:ostinato/app/pieces/piece_assets.dart';
import 'package:ostinato/app/pieces/piece_library_screen.dart';
import 'package:ostinato/app/pieces/piece_screen.dart';

import 'support/localized_widget_ready.dart';
import 'support/overflow_rig.dart';

final class _Files extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) =>
      SynchronousFuture(ByteData.sublistView(File(key).readAsBytesSync()));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('parça ekranları en büyük yazıda taşmaz, kırpılmaz', (t) async {
    await t.runAsync(() async {
      await loadRealFonts();
      await prepareRootTranslations();
    });
    final repo = (await t.runAsync(() => ContentRepository.load()))!;
    final cue = (await t.runAsync(() => CueTextResolver.load()))!;
    addTearDown(resetViewport);
    pinViewport360x640();

    // The longest kinds of piece: two hands, and a long name of an old work.
    final Piece piano = (await t.runAsync(() async {
      final library = await loadPieceLibrary(_Files());
      return library.pieces.firstWhere((p) => p.id == 'piano-2-czerny');
    }))!;

    final failures = <String>[];
    for (final lang in overflowLanguages) {
      for (final (scale, width) in overflowCases) {
        for (final (name, screen) in <(String, Widget)>[
          (
            'list',
            DefaultAssetBundle(
              bundle: _Files(),
              child: PieceLibraryScreen(key: UniqueKey()),
            ),
          ),
          ('piece', PieceScreen(piece: piano)),
        ]) {
          final id = '$name [$lang]/${scale}x$width';
          await pumpOverflowScreen(
            t,
            screen: screen,
            repo: repo,
            cue: cue,
            language: lang,
            scale: scale,
            width: width,
          );
          for (var i = 0; i < 4; i++) {
            await t.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 10)),
            );
            await t.pump();
          }
          if (name == 'list' &&
              find.byKey(const Key('piece-guitar-1-own1')).evaluate().isEmpty) {
            failures.add('$id: the list did not load');
          }
          final error = t.takeException();
          if (error != null) failures.add('$id: $error');
          failures.addAll([
            for (final text in clippedParagraphs(t)) '$id: cut "$text"',
          ]);
        }
      }
    }
    expect(failures, isEmpty, reason: failures.join('\n'));
  });
}
