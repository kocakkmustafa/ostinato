import 'package:flutter/animation.dart';
import 'package:flutter/painting.dart';

// Ostinato layout tokens (OST-023 stage 1). Colours live in `OstinatoPalette`
// (`app_theme.dart`) and the token classes of `ostinato_theme.dart`; this file
// holds the NON-colour scales: spacing, type size, corner radius, motion.
//
// The steps are the values the code base already uses most (measured over
// `lib/` on 2026-12-03: `SizedBox` gaps 12×71, 8×65, 16×23, 4×14; radii 22,
// 18, 16, 12, 8; type sizes 12–28), not an invented scale. Stage 1 defines
// the scales and gives each a first real use; moving the remaining literals
// over is stage 2. A new literal that matches a step should use the token.

/// Spacing: gaps, paddings. Always a multiple of 4.
abstract final class OstinatoSpace {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
}

/// Type sizes in logical pixels (they scale with the user's text size).
/// Nothing below [caption]: 12 is the floor for secondary text (A11Y-06).
abstract final class OstinatoType {
  static const double caption = 12;
  static const double small = 13;
  static const double body = 14;
  static const double lead = 16;
  static const double title = 18;
  static const double heading = 22;
  static const double display = 28;
}

/// Corner radii.
abstract final class OstinatoRadius {
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 22;
  static const double pill = 40;

  static BorderRadius all(double radius) => BorderRadius.circular(radius);
}

/// Shared motion: three durations and one curve. Components that must honour
/// "reduce motion" read the platform flag themselves; these are the defaults.
abstract final class OstinatoMotion {
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration base = Duration(milliseconds: 250);
  static const Duration slow = Duration(milliseconds: 400);
  static const Curve curve = Curves.easeOutCubic;
}
