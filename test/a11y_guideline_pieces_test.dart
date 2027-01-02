// OS-48: the two piece library screens against the accessibility guidelines,
// light and dark.
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_theme.dart';
import 'package:ostinato/app/pieces/piece_assets.dart';
import 'package:ostinato/app/pieces/piece_library_screen.dart';
import 'package:ostinato/app/pieces/piece_screen.dart';

import 'support/labeled_control_guideline.dart';
import 'support/localized_widget_ready.dart';

final class _Files extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) =>
      SynchronousFuture(ByteData.sublistView(File(key).readAsBytesSync()));
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await prepareRootTranslations();
  });

  final guidelines = <String, AccessibilityGuideline>{
    'android-target': androidTapTargetGuideline,
    'ios-target': iOSTapTargetGuideline,
    'labelled-target': labeledTapTargetGuideline,
    'text-contrast': textContrastGuideline,
    'labelled-control': labeledControlGuideline,
  };

  Future<void> check(WidgetTester t, Brightness brightness, Widget home) async {
    await t.pumpWidget(
      MaterialApp(
        theme: OstinatoThemes.forBrightness(brightness),
        home: DefaultAssetBundle(bundle: _Files(), child: home),
      ),
    );
    await t.pumpAndSettle();
    for (final entry in guidelines.entries) {
      await expectLater(t, meetsGuideline(entry.value), reason: entry.key);
    }
  }

  for (final brightness in Brightness.values) {
    testWidgets('piece list ${brightness.name}', (t) async {
      final handle = t.ensureSemantics();
      await check(t, brightness, const PieceLibraryScreen());
      expect(find.byKey(const Key('piece-guitar-1-own1')), findsOneWidget);
      handle.dispose();
    });

    testWidgets('piece ${brightness.name}', (t) async {
      final handle = t.ensureSemantics();
      final library = await loadPieceLibrary(_Files());
      await check(
        t,
        brightness,
        PieceScreen(
          piece: library.pieces.firstWhere((p) => p.id == 'piano-1-own1'),
        ),
      );
      handle.dispose();
    });
  }
}
