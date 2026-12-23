// O2-162: the music keyboard page against the accessibility guidelines, in the
// app's own themes, light and dark, in its fullest states. The page is real,
// the keyboard and the radio are stand-ins. Claim: "the guidelines hold in
// these states", nothing else.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/audio/mic_permission_gate.dart';
import 'package:ostinato/app/app_theme.dart';
import 'package:ostinato/app/midi/midi_bluetooth_port.dart';

import 'support/fake_midi_bluetooth.dart';
import 'support/labeled_control_guideline.dart';
import 'support/localized_widget_ready.dart';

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

  // state -> (what the phone answers, null = not tapped; a keyboard is there)
  const states = <String, (MidiBluetoothAccess?, bool)>{
    'nothing-connected': (null, false),
    'connected': (null, true),
    'choosing': (MidiBluetoothAccess.ready, false),
    'measuring': (null, true),
    'blocked': (MidiBluetoothAccess.blocked, true),
    'unsupported': (MidiBluetoothAccess.unsupported, false),
  };

  for (final b in Brightness.values) {
    for (final s in states.entries) {
      for (final g in _guidelines.entries) {
        testWidgets('midi-keyboard/${b.name}/${s.key}/${g.key}', (t) async {
          final handle = t.ensureSemantics();
          try {
            t.view.physicalSize = const Size(375, 3000);
            t.view.devicePixelRatio = 1;
            addTearDown(t.view.reset);
            final rig = MidiScreenRig()..bluetooth!.paired = 1;
            await t.pumpWidget(
              MaterialApp(
                theme: OstinatoThemes.forBrightness(b),
                home: rig.screen,
              ),
            );
            await t.pump();
            if (s.value.$2) rig.port.appear('a');
            if (s.value.$1 case final access?) {
              rig.bluetooth!.access = access;
              await t.tap(find.byKey(const Key('midi-bluetooth-connect')));
            }
            await t.pump();
            if (s.key == 'measuring') {
              MicPermissionGate.knownGranted = true;
              addTearDown(MicPermissionGate.resetForTest);
              await t.tap(find.byKey(const Key('midi-measure')));
              await t.pump();
              expect(find.byKey(const Key('midi-keys-heard')), findsOneWidget);
            }
            await t.pump(const Duration(seconds: 1));
            expect(t.takeException(), isNull);
            expect(
              find.byKey(const Key('midi-timing')),
              s.value.$2 ? findsOneWidget : findsNothing,
            );
            if (s.value.$1 != null) {
              expect(
                find.byKey(Key('midi-bluetooth-${s.key}')),
                findsOneWidget,
              );
            }
            await expectLater(t, meetsGuideline(g.value()));
            await t.pumpWidget(const SizedBox());
            await t.pump();
            rig.keyboard.dispose();
          } finally {
            handle.dispose();
          }
        });
      }
    }
  }
}
