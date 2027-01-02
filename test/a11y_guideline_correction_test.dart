// OS-38: the sound check against the accessibility guidelines, light and dark.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_theme.dart';
import 'package:ostinato/app/correction/sound_check_screen.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';

import 'support/labeled_control_guideline.dart';
import 'support/localized_widget_ready.dart';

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

  for (final brightness in Brightness.values) {
    testWidgets('sound check ${brightness.name}', (t) async {
      final handle = t.ensureSemantics();
      await t.pumpWidget(
        MaterialApp(
          theme: OstinatoThemes.forBrightness(brightness),
          home: SoundCheckScreen(store: MemorySetupProfileStore()),
        ),
      );
      // The question about the audio route times out without a native side.
      await t.pump(const Duration(seconds: 1));
      expect(find.byKey(const Key('sound-check-start')), findsOneWidget);
      for (final entry in guidelines.entries) {
        await expectLater(t, meetsGuideline(entry.value), reason: entry.key);
      }
      handle.dispose();
    });
  }
}
