// OST-023 stage 1 (DEN-AE-18): the LIVE palette (`OstinatoPalette`, the one
// the app themes with) keeps a +0.10 buffer over WCAG 1.4.3 (4.5:1) for its
// small-text roles, measured on the colour that really appears on screen
// (alpha blended over the page, glass gradient sampled end to end, the
// instrument gradients under their own ink). A one-step tone drift must not
// flip a role to FAIL. `contrast_test.dart` measures the older token sets;
// this file measures what ships.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_theme.dart';
import 'package:ostinato/app/design/ostinato_theme.dart' show InstrumentHue;

/// WCAG 2.2 small-text threshold plus the agreed margin (DEN-AE-18).
const double _threshold = 4.5;
const double _buffer = 0.10;

double _ratio(Color a, Color b) {
  final double la = a.computeLuminance();
  final double lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

List<Color> _gradient(List<Color> stops, Color base) => <Color>[
  for (int i = 0; i <= 10; i++)
    Color.alphaBlend(Color.lerp(stops.first, stops.last, i / 10)!, base),
];

/// Every ground a neutral text role can sit on: page, surface, control fill,
/// and the glass card sampled over both pages.
List<Color> _neutralGrounds(OstinatoPalette p) => <Color>[
  p.shell,
  p.surface,
  p.controlSurface,
  for (final Color base in <Color>[p.shell, p.surface])
    ..._gradient(<Color>[p.glassStart, p.glassEnd], base),
];

/// The grounds an instrument's own ink sits on: its three gradients over
/// both pages, plus the neutral ones.
List<Color> _hueGrounds(OstinatoPalette p, InstrumentHue hue) => <Color>[
  ..._neutralGrounds(p),
  for (final Color base in <Color>[p.shell, p.surface])
    for (final List<Color> stops in <List<Color>>[
      hue.grad,
      hue.gradAlt,
      hue.soft,
    ])
      ..._gradient(stops, base),
];

double _worst(Color fg, List<Color> grounds) => grounds
    .map((Color bg) => _ratio(fg, bg))
    .reduce((double a, double b) => math.min(a, b));

void main() {
  final Map<String, OstinatoPalette> palettes = <String, OstinatoPalette>{
    'light': OstinatoPalette.light,
    'dark': OstinatoPalette.dark,
  };

  for (final MapEntry<String, OstinatoPalette> entry in palettes.entries) {
    final OstinatoPalette p = entry.value;

    group('${entry.key} palette: +$_buffer buffer on small text', () {
      final Map<String, Color> neutralText = <String, Color>{
        'ink': p.ink,
        'inkSoft': p.inkSoft,
        'textBody': p.textBody,
        'textMuted': p.textMuted,
        'textFaint': p.textFaint,
        'textMono': p.textMono,
      };
      for (final MapEntry<String, Color> role in neutralText.entries) {
        test(
          '${role.key} ≥ ${_threshold + _buffer} on every neutral ground',
          () {
            // Neutral text also sits on the instrument cards (the audit's
            // worst ground for textMuted/textFaint is the voice gradient).
            final double worst = _worst(role.value, <Color>[
              ..._neutralGrounds(p),
              for (final InstrumentHue hue in <InstrumentHue>[
                p.guitar,
                p.voice,
                p.piano,
              ])
                ..._hueGrounds(p, hue),
            ]);
            expect(
              worst,
              greaterThanOrEqualTo(_threshold + _buffer),
              reason:
                  '${role.key} worst ratio ${worst.toStringAsFixed(2)} '
                  '< ${_threshold + _buffer} (WCAG 4.5 + agreed buffer)',
            );
          },
        );
      }

      final Map<String, InstrumentHue> hues = <String, InstrumentHue>{
        'guitar': p.guitar,
        'voice': p.voice,
        'piano': p.piano,
      };
      for (final MapEntry<String, InstrumentHue> hue in hues.entries) {
        test(
          '${hue.key}.ink ≥ ${_threshold + _buffer} on its own gradients',
          () {
            final double worst = _worst(
              hue.value.ink,
              _hueGrounds(p, hue.value),
            );
            expect(
              worst,
              greaterThanOrEqualTo(_threshold + _buffer),
              reason:
                  '${hue.key}.ink worst ratio ${worst.toStringAsFixed(2)} '
                  '< ${_threshold + _buffer}',
            );
          },
        );
      }
    });
  }
}
