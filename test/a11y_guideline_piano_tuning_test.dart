// O2-164: the tuning check of the piano against the accessibility guidelines,
// in the app's own themes, light and dark. The page is real; the microphone
// and the ear are stand-ins. Claim: "the guidelines hold in these states",
// nothing else.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_theme.dart';
import 'package:ostinato/app/audio/mic_permission_gate.dart';
import 'package:ostinato/app/piano/piano_copy.dart';
import 'package:ostinato/app/piano/piano_tuning_screen.dart';
import 'package:permission_handler/permission_handler.dart';

import 'support/labeled_control_guideline.dart';
import 'support/localized_widget_ready.dart';
import 'support/piano_rig.dart';
import 'support/piano_tuning_rig.dart';

final Map<String, AccessibilityGuideline Function()> _guidelines =
    <String, AccessibilityGuideline Function()>{
      'android-target': () => androidTapTargetGuideline,
      'ios-target': () => iOSTapTargetGuideline,
      'labeled-target': () => labeledTapTargetGuideline,
      'text-contrast': () => textContrastGuideline,
      'labeled-control': () => labeledControlGuideline,
    };

void main() {
  setUpAll(prepareRootTranslations);
  setUp(() {
    MicPermissionGate.resetForTest();
    MicPermissionGate.status = () async => PermissionStatus.granted;
  });
  tearDown(MicPermissionGate.resetForTest);

  // state -> words that stand on the page only in that state
  final states = <String, String>{
    'none': PianoTuningCopy.none.$1,
    'listening': 'Keys read: 1 of 3',
    'other-key': PianoTuningCopy.otherKey.$1.split('{v0}').first,
    'kept': PianoTuningCopy.kept.$1,
    'uneven': PianoTuningCopy.uneven.$1,
    'denied': PianoTuningCopy.denied.$1,
    'not-saved': PianoTuningCopy.saveFailed.$1,
  };

  for (final b in Brightness.values) {
    for (final s in states.entries) {
      for (final g in _guidelines.entries) {
        testWidgets('piano-tuning/${b.name}/${s.key}/${g.key}', (t) async {
          final handle = t.ensureSemantics();
          try {
            t.view.physicalSize = const Size(375, 3000);
            t.view.devicePixelRatio = 1;
            addTearDown(t.view.reset);
            final check = TuningCheckRig(
              store: s.key == 'not-saved'
                  ? (HeldProfileStore()..failWrites = true)
                  : null,
            );
            if (s.key == 'denied') {
              check.source
                ..permissionGranted = false
                ..permissionPermanentlyDenied = true;
            }
            await t.pumpWidget(
              MaterialApp(
                theme: OstinatoThemes.forBrightness(b),
                home: PianoTuningScreen(
                  lesson: pianoLesson('pno-s1-m01-06'),
                  controller: check.controller,
                  port: (_) => null,
                  openSettings: () async => true,
                ),
              ),
            );
            await t.pump();
            if (s.key != 'none') {
              await t.tap(find.byKey(const Key('piano-tuning-start')));
              await t.pump();
              await t.pump();
            }
            if (s.key != 'none' && s.key != 'denied') {
              await check.room(t);
              await check.looks(switch (s.key) {
                'listening' => [keyHeard(69, 5), keyHeard(69, 5)],
                'other-key' => [keyHeard(71, 0)],
                'uneven' => threeKeys(0, 5, 30),
                _ => threeKeys(-12, -10, -15),
              }, t);
            }
            await t.pump(const Duration(seconds: 1));
            expect(t.takeException(), isNull);
            expect(find.textContaining(s.value), findsOneWidget);
            await expectLater(t, meetsGuideline(g.value()));
            await t.pumpWidget(const SizedBox());
            await t.pump();
            await t.runAsync(check.close);
          } finally {
            handle.dispose();
          }
        });
      }
    }
  }
}
