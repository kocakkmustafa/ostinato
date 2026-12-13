// OST-105 (yüksek kontrast paleti, AAA 7:1) + OST-101 (kalın yazı): the
// accessibility theme is resolved in ONE place, `ostinatoAppBuilder`.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_theme.dart';
import 'package:ostinato/app/design/ostinato_theme.dart'
    show InstrumentHue, ostinatoAppBuilder;

const double _aaa = 7.0;

double _ratio(Color a, Color b) {
  final double la = a.computeLuminance();
  final double lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

List<Color> _gradient(List<Color> stops, Color base) => <Color>[
  for (int i = 0; i <= 10; i++)
    Color.alphaBlend(Color.lerp(stops.first, stops.last, i / 10)!, base),
];

List<Color> _grounds(OstinatoPalette p) => <Color>[
  p.shell,
  p.surface,
  p.controlSurface,
  p.selection,
  p.notationPaper,
  p.guitar.chip,
  p.voice.chip,
  p.piano.chip,
  for (final Color base in <Color>[p.shell, p.surface])
    ..._gradient(<Color>[p.glassStart, p.glassEnd], base),
  for (final InstrumentHue h in <InstrumentHue>[p.guitar, p.voice, p.piano])
    for (final Color base in <Color>[p.shell, p.surface])
      for (final List<Color> stops in <List<Color>>[h.grad, h.gradAlt, h.soft])
        ..._gradient(stops, base),
];

double _worst(Color fg, List<Color> grounds) => grounds
    .map((Color bg) => _ratio(fg, bg))
    .reduce((double a, double b) => math.min(a, b));

Future<ThemeData> _resolved(
  WidgetTester tester, {
  bool highContrast = false,
  bool boldText = false,
  Brightness brightness = Brightness.light,
}) async {
  late ThemeData captured;
  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(highContrast: highContrast, boldText: boldText),
      child: MaterialApp(
        theme: OstinatoThemes.light,
        darkTheme: OstinatoThemes.dark,
        themeMode: brightness == Brightness.dark
            ? ThemeMode.dark
            : ThemeMode.light,
        builder: ostinatoAppBuilder,
        home: Builder(
          builder: (BuildContext context) {
            captured = Theme.of(context);
            return const SizedBox.shrink();
          },
        ),
      ),
    ),
  );
  // A light -> dark switch animates (ThemeData.lerp); settle on the target.
  await tester.pumpAndSettle();
  return captured;
}

void main() {
  final Map<String, OstinatoPalette> palettes = <String, OstinatoPalette>{
    'light': OstinatoPalette.highContrastLight,
    'dark': OstinatoPalette.highContrastDark,
  };
  for (final MapEntry<String, OstinatoPalette> e in palettes.entries) {
    final OstinatoPalette p = e.value;
    test('${e.key} high-contrast palette: every text role >= 7:1 on every '
        'ground', () {
      final Map<String, Color> text = <String, Color>{
        'ink': p.ink,
        'inkSoft': p.inkSoft,
        'textBody': p.textBody,
        'textMuted': p.textMuted,
        'textFaint': p.textFaint,
        'textMono': p.textMono,
        'warnInk': p.warnInk,
        'error': p.error,
        'success': p.success,
        'guitar.ink': p.guitar.ink,
        'voice.ink': p.voice.ink,
        'piano.ink': p.piano.ink,
      };
      for (final MapEntry<String, Color> role in text.entries) {
        expect(
          _worst(role.value, _grounds(p)),
          greaterThanOrEqualTo(_aaa),
          reason: '${e.key}/${role.key}',
        );
      }
      expect(_ratio(p.onPrimary, p.primary), greaterThanOrEqualTo(_aaa));
      expect(_ratio(p.onError, p.error), greaterThanOrEqualTo(_aaa));
      expect(
        _ratio(p.disabledForeground, p.disabledBackground),
        greaterThanOrEqualTo(_aaa),
      );
      expect(_ratio(p.focus, p.shell), greaterThanOrEqualTo(_aaa));
    });
  }

  testWidgets('system high contrast swaps in the AAA palette (light + dark)', (
    tester,
  ) async {
    final ThemeData light = await _resolved(tester, highContrast: true);
    expect(
      light.extension<OstinatoPalette>(),
      same(OstinatoPalette.highContrastLight),
    );
    final ThemeData dark = await _resolved(
      tester,
      highContrast: true,
      brightness: Brightness.dark,
    );
    expect(
      dark.extension<OstinatoPalette>(),
      same(OstinatoPalette.highContrastDark),
    );
    expect(dark.colorScheme.onSurface, OstinatoPalette.highContrastDark.ink);
  });

  testWidgets('without high contrast the normal palette is kept', (
    tester,
  ) async {
    final ThemeData t = await _resolved(tester);
    expect(t.extension<OstinatoPalette>(), same(OstinatoPalette.light));
  });

  testWidgets('boldText: every text style is at least w600', (tester) async {
    final ThemeData bold = await _resolved(tester, boldText: true);
    for (final TextStyle? s in <TextStyle?>[
      bold.textTheme.bodyMedium,
      bold.textTheme.labelSmall,
      bold.textTheme.titleLarge,
      bold.primaryTextTheme.bodyLarge,
    ]) {
      expect(s!.fontWeight!.value, greaterThanOrEqualTo(600));
    }
    final ThemeData normal = await _resolved(tester);
    expect(normal.textTheme.bodyMedium!.fontWeight!.value, lessThan(600));
  });

  testWidgets('boldText and highContrast combine', (tester) async {
    final ThemeData t = await _resolved(
      tester,
      boldText: true,
      highContrast: true,
    );
    expect(
      t.extension<OstinatoPalette>(),
      same(OstinatoPalette.highContrastLight),
    );
    expect(
      t.textTheme.bodyMedium!.fontWeight!.value,
      greaterThanOrEqualTo(600),
    );
  });
}
