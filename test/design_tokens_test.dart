// OST-023 stage 1: spacing, type, radius and motion tokens exist, are small
// ordered scales built from the values the code base already uses most, and
// each has a first real use in `lib/` (a token nobody reads is not a token).
// Migrating the remaining literals is stage 2; this file only pins the
// definitions and the first uses.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_theme.dart';
import 'package:ostinato/app/design/ostinato_theme.dart';
import 'package:ostinato/app/design/ostinato_tokens.dart';

void main() {
  test('OstinatoSpace: ordered scale of the dominant gaps', () {
    const List<double> scale = <double>[
      OstinatoSpace.hair,
      OstinatoSpace.hairPlus,
      OstinatoSpace.xs,
      OstinatoSpace.xsNudge,
      OstinatoSpace.xsPlus,
      OstinatoSpace.smMinus,
      OstinatoSpace.sm,
      OstinatoSpace.smNudge,
      OstinatoSpace.smPlus,
      OstinatoSpace.mdMinus,
      OstinatoSpace.md,
      OstinatoSpace.mdNudge,
      OstinatoSpace.mdPlus,
      OstinatoSpace.lgMinus,
      OstinatoSpace.lg,
      OstinatoSpace.lgPlus,
      OstinatoSpace.xlMinus,
      OstinatoSpace.xlMid,
      OstinatoSpace.xl,
      OstinatoSpace.xlPlus,
      OstinatoSpace.xxlMinus,
      OstinatoSpace.xxl,
    ];
    expect(scale, <double>[
      2,
      3,
      4,
      5,
      6,
      7,
      8,
      9,
      10,
      11,
      12,
      13,
      14,
      15,
      16,
      18,
      20,
      22,
      24,
      28,
      32,
      40,
    ]);
    for (int i = 1; i < scale.length; i++) {
      expect(scale[i], greaterThan(scale[i - 1]));
    }
  });

  test('OstinatoSpace: base steps stay multiples of 4', () {
    const List<double> base = <double>[
      OstinatoSpace.xs,
      OstinatoSpace.sm,
      OstinatoSpace.md,
      OstinatoSpace.lg,
      OstinatoSpace.xl,
    ];
    expect(base, <double>[4, 8, 12, 16, 24]);
    for (final double v in base) {
      expect(v % 4, 0);
    }
  });

  test('OstinatoSize: fixed sizes of things keep their values', () {
    expect(OstinatoSize.touch, 48);
    // O2-080: a drawn figure keeps the sides of its drawing (200 : 216), and
    // the visible glass button stays inside its touch target.
    for (final (double w, double h) in <(double, double)>[
      (OstinatoSize.figureSmallWidth, OstinatoSize.figureSmallHeight),
      (OstinatoSize.figureWidth, OstinatoSize.figureHeight),
      (OstinatoSize.figureLargeWidth, OstinatoSize.figureLargeHeight),
    ]) {
      expect(h / w, closeTo(216 / 200, .01));
    }
    expect(OstinatoSize.iconButton, lessThan(OstinatoSize.touch));
  });

  test('OstinatoType: ordered sizes, never below the 12 sp text floor', () {
    const List<double> sizes = <double>[
      OstinatoType.caption,
      OstinatoType.captionPlus,
      OstinatoType.small,
      OstinatoType.smallPlus,
      OstinatoType.body,
      OstinatoType.bodyNudge,
      OstinatoType.bodyPlus,
      OstinatoType.lead,
      OstinatoType.leadPlus,
      OstinatoType.title,
      OstinatoType.titleNudge,
      OstinatoType.titlePlus,
      OstinatoType.heading,
      OstinatoType.headingPlus,
      OstinatoType.display,
      OstinatoType.figure,
      OstinatoType.figureLarge,
      OstinatoType.figureStage,
    ];
    expect(sizes, <double>[
      12,
      12.5,
      13,
      13.5,
      14,
      14.5,
      15,
      16,
      17,
      18,
      19,
      20,
      22,
      26,
      28,
      42,
      56,
      96,
    ]);
    for (int i = 1; i < sizes.length; i++) {
      expect(sizes[i], greaterThan(sizes[i - 1]));
    }
    expect(sizes.first, greaterThanOrEqualTo(12), reason: 'A11Y-06 floor');
  });

  testWidgets('body text is at least 14 (O2-080)', (tester) async {
    expect(OstinatoType.body, greaterThanOrEqualTo(14));
    expect(hankenText().fontSize, greaterThanOrEqualTo(14));
    for (final ThemeData theme in <ThemeData>[
      OstinatoThemes.light,
      OstinatoThemes.dark,
      OstinatoThemes.highContrastLight,
      OstinatoThemes.highContrastDark,
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          themeAnimationDuration: Duration.zero,
          home: const Scaffold(body: Text('x')),
        ),
      );
      final BuildContext context = tester.element(find.text('x'));
      final TextTheme text = Theme.of(context).textTheme;
      expect(
        DefaultTextStyle.of(context).style.fontSize,
        text.bodyMedium!.fontSize,
      );
      expect(text.bodyMedium!.fontSize, greaterThanOrEqualTo(14));
      expect(text.bodyLarge!.fontSize, greaterThanOrEqualTo(14));
    }
  });

  test('OstinatoRadius: ordered scale and a BorderRadius helper', () {
    const List<double> radii = <double>[
      OstinatoRadius.hair,
      OstinatoRadius.xs,
      OstinatoRadius.smMinus,
      OstinatoRadius.sm,
      OstinatoRadius.md,
      OstinatoRadius.lg,
      OstinatoRadius.lgNudge,
      OstinatoRadius.lgPlus,
      OstinatoRadius.xlMinus,
      OstinatoRadius.xl,
      OstinatoRadius.xxl,
      OstinatoRadius.pill,
      OstinatoRadius.cameraFrame,
    ];
    expect(radii, <double>[1.5, 4, 7, 8, 12, 16, 17, 18, 20, 22, 28, 40, 90]);
    for (int i = 1; i < radii.length; i++) {
      expect(radii[i], greaterThan(radii[i - 1]));
    }
    expect(OstinatoRadius.all(OstinatoRadius.md).topLeft.x, 12);
  });

  test('OstinatoMotion: durations ordered, one shared curve', () {
    expect(OstinatoMotion.fast, const Duration(milliseconds: 150));
    expect(OstinatoMotion.base, const Duration(milliseconds: 250));
    expect(OstinatoMotion.slow, const Duration(milliseconds: 400));
    expect(OstinatoMotion.fast, lessThan(OstinatoMotion.base));
    expect(OstinatoMotion.base, lessThan(OstinatoMotion.slow));
    expect(OstinatoMotion.curve, Curves.easeOutCubic);
  });

  test(
    'each token class has a first real use in lib/ (not only its own file)',
    () {
      final Map<String, int> uses = <String, int>{
        'OstinatoSpace.': 0,
        'OstinatoType.': 0,
        'OstinatoRadius.': 0,
        'OstinatoMotion.': 0,
      };
      var scanned = 0;
      for (final FileSystemEntity e in Directory(
        'lib',
      ).listSync(recursive: true, followLinks: false)) {
        if (e is! File || !e.path.endsWith('.dart')) continue;
        if (e.path.replaceAll(r'\', '/') ==
            'lib/app/design/ostinato_tokens.dart') {
          continue;
        }
        scanned++;
        final String src = e.readAsStringSync();
        for (final String key in uses.keys) {
          if (src.contains(key)) uses[key] = uses[key]! + 1;
        }
      }
      expect(scanned, greaterThan(100), reason: 'scan covered too few files');
      for (final MapEntry<String, int> u in uses.entries) {
        expect(u.value, greaterThanOrEqualTo(1), reason: '${u.key} has no use');
      }
    },
  );
}
