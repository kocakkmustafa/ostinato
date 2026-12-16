// OST-023 stage 1 (DEN-AE-17): the audit's FAIL rows, as a gate.
//
// Every pair below either PASSES on the live tokens (WCAG 1.4.3 4.5:1 for text,
// 1.4.11 3:1 for UI parts and graphics, measured on the colour that really
// appears: alpha blended, glass over its shadow) or is in [_exemptions] with a
// written reason and the second channel that carries the meaning. Measured
// exemptions must still FAIL: a strengthened token has to leave the list.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_theme.dart';
import 'package:ostinato/app/design/ostinato_theme.dart' show InstrumentHue;
import 'package:ostinato/app/practice/loop/practice_marks.dart';
import 'package:ostinato/app/practice/loop/practice_tab_strip.dart';
import 'package:ostinato/app/practice/loop/practice_visual_theme.dart';

const double _text = 4.5;
const double _buffer = 0.10;
const double _graphic = 3.0;

double _ratio(Color a, Color b) {
  final double la = a.computeLuminance();
  final double lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

/// The glass card the way it really renders: the card's shadow under the
/// translucent fill, sampled end to end, over both pages.
List<Color> _glassGrounds(OstinatoPalette p) => <Color>[
  for (final Color page in <Color>[p.shell, p.surface])
    for (int i = 0; i <= 10; i++)
      Color.alphaBlend(
        Color.lerp(p.glassStart, p.glassEnd, i / 10)!,
        Color.alphaBlend(p.glassShadow, page),
      ),
];

double _worst(Color fg, Iterable<Color> grounds) => grounds
    .map((Color g) => _ratio(Color.alphaBlend(fg, g), g))
    .reduce(math.min);

/// An exemption: why the pair is below threshold and what carries the meaning
/// instead. [measure] (when given) must STILL come out below [_graphic].
class _Exemption {
  const _Exemption(this.reason, this.secondChannel, [this.measure]);
  final String reason;
  final String secondChannel;
  final double Function(OstinatoPalette p)? measure;
}

final Map<String, _Exemption> _exemptions = <String, _Exemption>{
  'focus fill (Material focusColor = focus@.18)': _Exemption(
    'hover/focus overlay colour, not the focus indicator',
    'the 2 px focus ring (focus colour, ≥ 5:1) marks the focused control',
    (OstinatoPalette p) => _worst(p.focus.withValues(alpha: .18), <Color>[
      p.controlSurface,
      p.surface,
    ]),
  ),
  'instrument band wedge (hue.band) on the live screens and onboarding': _Exemption(
    'decorative arm-range wedge in an illustration; closed-flag screens plus '
        'the onboarding picture',
    'the same range is written in the adjacent copy ("band, not a point") and '
        'the figure limbs themselves are ≥ 3:1',
    (OstinatoPalette p) => math.max(
      _worst(p.guitar.band, <Color>[p.shell, p.surface]),
      math.max(
        _worst(p.voice.band, <Color>[p.shell, p.surface]),
        _worst(p.piano.band, <Color>[p.shell, p.surface]),
      ),
    ),
  ),
  'tuner dial track / tuned band / trace band (textFaint, success at 25-35 %)':
      _Exemption(
        'decorative tracks behind the needle and the trace line',
        'the cents value and the in-tune state are written as text next to '
            'the dial; the needle itself is ≥ 3:1',
      ),
  'skeleton dashed arm, dimmed hip, faint ring (ink/white at 22-32 %)':
      _Exemption(
        'reference guides drawn deliberately faint so the measured limbs read',
        'measured limbs (≥ 3:1, up to 12:1) carry the posture; guides add '
            'nothing the copy does not say',
      ),
  'practice mark glyphs ✓ ◆ ? on the result glass (text 4.5 not applied)':
      _Exemption(
        'the glyph is a graphic mark, measured as a graphic (≥ 3:1 below)',
        'the mark SHAPE (filled circle, diamond, dashed circle) and its '
            'localized label carry the state; colour is the third channel',
      ),
};

void main() {
  final Map<String, OstinatoPalette> palettes = <String, OstinatoPalette>{
    'light': OstinatoPalette.light,
    'dark': OstinatoPalette.dark,
  };

  for (final MapEntry<String, OstinatoPalette> pe in palettes.entries) {
    final OstinatoPalette p = pe.value;
    final bool dark = pe.key == 'dark';

    group('${pe.key}: fixed audit rows', () {
      test('tab string and bar lines reach 3:1 on the notation paper', () {
        for (final (String name, double alpha) in <(String, double)>[
          ('string', TabStripPainter.stringAlpha),
          ('bar', TabStripPainter.barAlpha),
        ]) {
          final double r = _ratio(
            Color.alphaBlend(
              p.notationInk.withValues(alpha: alpha),
              p.notationPaper,
            ),
            p.notationPaper,
          );
          expect(r, greaterThanOrEqualTo(_graphic), reason: '$name line $r');
        }
      });

      test('fret number inside a filled mark: ≥ ${_text + _buffer}', () {
        for (final bool cb in <bool>[false, true]) {
          final PracticeVisualTheme t = PracticeVisualTheme(
            colorBlindSafe: cb,
            dark: dark,
          );
          for (final PracticeMark m in <PracticeMark>[
            PracticeMark.correct,
            PracticeMark.differentNote,
          ]) {
            final double r = _ratio(p.notationPaper, t.style(m).color);
            expect(
              r,
              greaterThanOrEqualTo(_text + _buffer),
              reason: 'label inside $m cb=$cb: $r',
            );
          }
        }
      });

      test('mark glyphs keep 3:1 on the result glass (graphic rule)', () {
        for (final bool cb in <bool>[false, true]) {
          final PracticeVisualTheme t = PracticeVisualTheme(
            colorBlindSafe: cb,
            dark: dark,
          );
          for (final PracticeMark m in PracticeMark.values) {
            final double w = _worst(t.style(m).color, _glassGrounds(p));
            expect(
              w,
              greaterThanOrEqualTo(_graphic),
              reason: '$m cb=$cb on glass: $w',
            );
          }
        }
      });

      test('inactive step indicator (outline) reaches 3:1', () {
        final double w = _worst(p.outline, <Color>[
          p.shell,
          p.surface,
          ..._glassGrounds(p),
        ]);
        expect(w, greaterThanOrEqualTo(_graphic), reason: 'outline $w');
      });
    });

    group('${pe.key}: exemptions stay honest', () {
      test('measured exemptions are still below 3:1', () {
        for (final MapEntry<String, _Exemption> e in _exemptions.entries) {
          final double Function(OstinatoPalette)? measure = e.value.measure;
          if (measure == null) continue;
          expect(
            measure(p),
            lessThan(_graphic),
            reason:
                '"${e.key}" now passes: strengthen is done, remove the exemption',
          );
        }
      });
    });
  }

  test('every exemption has a reason and a second channel', () {
    expect(_exemptions, isNotEmpty);
    for (final MapEntry<String, _Exemption> e in _exemptions.entries) {
      expect(e.value.reason.length, greaterThan(20), reason: e.key);
      expect(e.value.secondChannel.length, greaterThan(20), reason: e.key);
    }
  });

  test('exempt instrument hues are the real palette hues', () {
    // Guards the band exemption against pointing at a stale constant.
    for (final InstrumentHue h in <InstrumentHue>[
      OstinatoPalette.light.guitar,
      OstinatoPalette.light.voice,
      OstinatoPalette.light.piano,
    ]) {
      expect(h.band.a, lessThan(1), reason: 'band is a translucent wedge');
    }
  });
}
