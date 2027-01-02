// OS-48: the piece library screens and their entry, which is closed.
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/ostinato_release_policy.dart';
import 'package:ostinato/app/pieces/piece_library_screen.dart';
import 'package:ostinato/app/stage/other_practice_layer.dart';

import '../support/overflow_rig.dart';

final class _NoAssets extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) => throw FlutterError('no $key');
}

/// The files of the package, read anew for every test.
final class _Files extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) =>
      SynchronousFuture(ByteData.sublistView(File(key).readAsBytesSync()));
}

Finder _key(String key) => find.byKey(Key(key));

Future<void> _open(
  WidgetTester t, {
  String language = 'en',
  AssetBundle? bundle,
}) async {
  await t.pumpWidget(
    MaterialApp(
      key: UniqueKey(),
      locale: Locale(language),
      supportedLocales: appSupportedLocales,
      localizationsDelegates: appLocalizationsDelegates,
      home: DefaultAssetBundle(
        bundle: bundle ?? _Files(),
        child: const PieceLibraryScreen(),
      ),
    ),
  );
  // The catalog and the piece files are read for real, turn by turn.
  for (var i = 0; i < 20; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await t.pump();
  }
}

Future<void> _tap(WidgetTester t, String key) async {
  await t.ensureVisible(_key(key));
  await t.pumpAndSettle();
  await t.tap(_key(key));
  await t.pumpAndSettle();
}

void main() {
  setUpAll(loadRealFonts);

  testWidgets('a piece is found by course and opened', (t) async {
    await _open(t);
    expect(_key('piece-guitar-1-own1'), findsOneWidget);
    expect(find.text('LEVEL 4'), findsOneWidget);
    await _tap(t, 'piece-guitar-1-own1');
    expect(find.text('First String Walk'), findsOneWidget);
    expect(find.text('Bar 1'), findsOneWidget);
    expect(find.text('E4   E4   G4 2'), findsOneWidget);
    expect(find.bySemanticsLabel('E4; E4; G4, beats: 2'), findsOneWidget);
    expect(find.text('Our own piece'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('a piano piece shows both hands, an old work its maker', (
    t,
  ) async {
    await _open(t);
    await _tap(t, 'piece-course-piano');
    await _tap(t, 'piece-piano-1-own1');
    expect(find.text('Hand: right'), findsNWidgets(6));
    expect(find.text('Hand: left'), findsNWidgets(6));
    await _tap(t, 'piece-back');
    await _tap(t, 'piece-piano-4-petzold');
    expect(find.text('Christian Petzold'), findsOneWidget);
    await _tap(t, 'piece-back');
    await _tap(t, 'piece-course-voice');
    await _tap(t, 'piece-voice-1-frere');
    expect(find.text('Traditional tune'), findsOneWidget);
  });

  testWidgets('the pickup of a piece is not counted as a bar', (t) async {
    await _open(t);
    await _tap(t, 'piece-course-voice');
    await _tap(t, 'piece-voice-4-wiegenlied');
    expect(find.text('Pickup'), findsOneWidget);
    expect(find.text('Bar 16'), findsOneWidget);
    expect(find.text('Bar 17'), findsNothing);
  });

  testWidgets('Turkish: own pieces have their Turkish name', (t) async {
    await _open(t, language: 'tr');
    expect(find.text('Birinci Telde Yürüyüş'), findsOneWidget);
    expect(find.text('Parçalar'), findsOneWidget);
  });

  testWidgets('files that cannot be read are said', (t) async {
    await _open(t, bundle: _NoAssets());
    expect(_key('piece-load-failed'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('"Another practice" has the row only when it is given', (
    t,
  ) async {
    expect(ostinatoPieceLibraryAvailable, isFalse);
    var opened = 0;
    for (final open in <VoidCallback?>[null, () => opened++]) {
      await t.pumpWidget(
        MaterialApp(
          key: UniqueKey(),
          home: Scaffold(
            body: OtherPracticeLayer(
              suggestion: null,
              close: () {},
              openEar: () {},
              openTuner: () {},
              openPieces: open,
            ),
          ),
        ),
      );
      expect(
        _key('stage-pieces-entry'),
        open == null ? findsNothing : findsOneWidget,
      );
    }
    await t.tap(_key('stage-pieces-entry'));
    expect(opened, 1);
  });
}
