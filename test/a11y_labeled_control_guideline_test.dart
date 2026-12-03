// OST-100 (DEN-AE-16): `labeledControlGuideline` bekçisi. Etiketsiz
// Slider/RangeSlider/Switch/Checkbox kılavuzu GERÇEKTEN kırar; etiketli olanlar
// geçer. Yeşil sonuçların boş geçiş olmadığının kanıtı.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/labeled_control_guideline.dart';

Widget _host(Widget child) => MaterialApp(
  home: Scaffold(body: Center(child: child)),
);

void main() {
  final Map<String, Widget Function(bool labeled)> controls =
      <String, Widget Function(bool labeled)>{
        'slider': (l) => SizedBox(
          width: 300,
          child: l
              ? MergeSemantics(
                  child: Semantics(
                    label: 'Tempo',
                    child: Slider(value: .5, onChanged: (_) {}),
                  ),
                )
              : Slider(value: .5, onChanged: (_) {}),
        ),
        'range-slider': (l) => SizedBox(
          width: 300,
          child: l
              // Her başparmak ayrı düğüm: ad değerde (uygulamadaki biçim).
              ? RangeSlider(
                  values: const RangeValues(.2, .8),
                  semanticFormatterCallback: (v) => 'Loop ${(v * 10).round()}',
                  onChanged: (_) {},
                )
              : RangeSlider(
                  values: const RangeValues(.2, .8),
                  onChanged: (_) {},
                ),
        ),
        'switch': (l) => l
            ? MergeSemantics(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Own recording'),
                    Switch(value: true, onChanged: (_) {}),
                  ],
                ),
              )
            : Switch(value: true, onChanged: (_) {}),
        'checkbox': (l) => l
            ? CheckboxListTile(
                value: true,
                onChanged: (_) {},
                title: const Text('Checked'),
              )
            : Checkbox(value: true, onChanged: (_) {}),
      };

  for (final e in controls.entries) {
    testWidgets('${e.key}: etiketsiz kırar', (t) async {
      final handle = t.ensureSemantics();
      await t.pumpWidget(_host(e.value(false)));
      await expectLater(t, doesNotMeetGuideline(labeledControlGuideline));
      handle.dispose();
    });
    testWidgets('${e.key}: etiketli geçer', (t) async {
      final handle = t.ensureSemantics();
      await t.pumpWidget(_host(e.value(true)));
      await expectLater(t, meetsGuideline(labeledControlGuideline));
      handle.dispose();
    });
  }
}
