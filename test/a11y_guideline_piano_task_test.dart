// O2-164: the piano line page against the accessibility guidelines, in the
// app's own themes, light and dark. The page and the judge are real, the
// keyboard is a stand-in. Claim: "the guidelines hold in these states",
// nothing else.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_theme.dart';
import 'package:ostinato/src/rust/frb_generated.dart';

import 'support/labeled_control_guideline.dart';
import 'support/localized_widget_ready.dart';
import 'support/piano_rig.dart';

final Map<String, AccessibilityGuideline Function()> _guidelines =
    <String, AccessibilityGuideline Function()>{
      'android-target': () => androidTapTargetGuideline,
      'ios-target': () => iOSTapTargetGuideline,
      'labeled-target': () => labeledTapTargetGuideline,
      'text-contrast': () => textContrastGuideline,
      'labeled-control': () => labeledControlGuideline,
    };

void main() {
  setUpAll(() async {
    await prepareRootTranslations();
    await loadHostKeyJudge();
  });
  tearDownAll(RustLib.dispose);

  // state -> the key that shows that the page is in it
  const states = <String, String>{
    'microphone': 'piano-input-microphone',
    'nothing-to-use': 'piano-in-use',
    'keyboard': 'piano-click',
    'running': 'piano-status',
    'result': 'piano-result',
    'lost': 'piano-failure',
  };

  for (final b in Brightness.values) {
    for (final s in states.entries) {
      for (final g in _guidelines.entries) {
        testWidgets('piano-line/${b.name}/${s.key}/${g.key}', (t) async {
          final handle = t.ensureSemantics();
          try {
            t.view.physicalSize = const Size(375, 3000);
            t.view.devicePixelRatio = 1;
            addTearDown(t.view.reset);
            final rig = PianoRig(
              s.key == 'nothing-to-use'
                  ? pianoLessonWith(
                      right: 'C4/E4:h D4/F4:h',
                      sequence: 'C4/E4:h D4/F4:h',
                    )
                  : pianoLesson('pno-s1-m02-02'),
            );
            await t.pumpWidget(
              MaterialApp(
                theme: OstinatoThemes.forBrightness(b),
                home: rig.screen,
              ),
            );
            await t.pump();
            final port = rig.phone.port;
            if (!const ['microphone', 'nothing-to-use'].contains(s.key)) {
              port.plug();
              await t.pump();
            }
            if (const ['running', 'result', 'lost'].contains(s.key)) {
              await t.tap(find.byKey(const Key('piano-start')));
              await t.pump();
              await t.pump();
              port.press(64, 1000);
              await t.pump();
            }
            if (s.key == 'result') {
              await t.tap(find.byKey(const Key('piano-done')));
            }
            if (s.key == 'lost') port.pullCable(2000);
            await t.pump(const Duration(seconds: 1));
            expect(t.takeException(), isNull);
            expect(find.byKey(Key(s.value)), findsOneWidget);
            await expectLater(t, meetsGuideline(g.value()));
            await t.pumpWidget(const SizedBox());
            await t.pump();
            rig.phone.keyboard.dispose();
          } finally {
            handle.dispose();
          }
        });
      }
    }
  }
}
