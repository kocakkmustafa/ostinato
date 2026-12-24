import 'package:flutter/animation.dart';
import 'package:flutter/painting.dart';

// Ostinato layout tokens (OST-023 stage 1). Colours live in `OstinatoPalette`
// (`app_theme.dart`) and the token classes of `ostinato_theme.dart`; this file
// holds the NON-colour scales: spacing, type size, corner radius, motion.
//
// The steps are the values the code base already uses most (measured over
// `lib/` on 2026-12-03: `SizedBox` gaps 12×71, 8×65, 16×23, 4×14; radii 22,
// 18, 16, 12, 8; type sizes 12–28), not an invented scale. Since O2-080 the
// screens take every spacing, type size and radius from here: the ceiling of
// `tools/validate_layout_tokens.py` is 0. Proportions inside a painter (parts
// of a drawing's own size) stay with the painter.

/// Spacing: gaps, paddings. The base steps ([xs], [sm], [md], [lg], [xl]) are
/// multiples of 4. The in-between steps ([xsPlus], [smPlus], [mdPlus],
/// [lgPlus], [xlMinus]) name gaps the screens already use; they are candidates
/// for collapsing into a base step after a look on a device.
abstract final class OstinatoSpace {
  /// Hairline gap: vertical padding of a tight list or tool row.
  static const double hair = 2;

  /// Tight gap between two neighbours: icon and label, text lines, beat dots.
  static const double hairPlus = 3;
  static const double xs = 4;

  /// Tight padding of a small chip or dot row, just above [xs].
  static const double xsNudge = 5;

  /// Hairline-plus gap: a label above its helper line, top padding of a row.
  static const double xsPlus = 6;

  /// Gap between a card title and its body line, just under [sm].
  static const double smMinus = 7;
  static const double sm = 8;

  /// Gap between a kicker or title and its body text, just above [sm].
  static const double smNudge = 9;

  /// Compact card and list padding, between [sm] and [md].
  static const double smPlus = 10;

  /// Gap between a heading and the text or list under it, just under [md].
  static const double mdMinus = 11;
  static const double md = 12;

  /// Compact vertical rhythm: gap under a state chip, card top and bottom
  /// padding, just above [md].
  static const double mdNudge = 13;

  /// Card inner padding and field gaps, between [md] and [lg].
  static const double mdPlus = 14;

  /// Card and button padding, just under [lg].
  static const double lgMinus = 15;
  static const double lg = 16;

  /// Panel and card padding, a step above [lg].
  static const double lgPlus = 18;

  /// Screen side padding and section gaps, between [lgPlus] and [xl].
  static const double xlMinus = 20;

  /// Gap between the sections of a screen, between [xlMinus] and [xl].
  static const double xlMid = 22;
  static const double xl = 24;

  /// Generous padding of a screen-sized block: bottom of a scrolling body,
  /// round a centred message. Between [xl] and [xxl].
  static const double xlPlus = 28;

  /// Bottom padding of a long reading list, between [xlPlus] and [xxl].
  static const double xxlMinus = 32;

  /// Top padding of a full screen body, well above [xl].
  static const double xxl = 40;
}

/// Sizes of things (not gaps): fixed boxes that recur with one meaning.
abstract final class OstinatoSize {
  /// Minimum touch target and the width of a screen's back-button slot.
  static const double touch = 48;

  /// The visible glass square inside a [touch] target.
  static const double iconButton = 38;

  /// A small icon, or the busy ring that takes its place.
  static const double icon = 18;

  /// A thin bar: scale marker, step progress.
  static const double bar = 3;

  /// The line round a focused filled button.
  static const double focusBorder = 2;

  /// The microphone level bars, wide.
  static const double levelMeter = 46;

  /// A scale track with a band on it, high; thin where it only accompanies.
  static const double bandTrack = 34;
  static const double bandTrackThin = 12;

  /// A dividing line that takes no space of its own.
  static const double line = 1;

  /// Beat grid: the beat, and the ring of the tap round it.
  static const double beatDot = 14;
  static const double tapRing = 22;

  /// A small plot over time: beat grid, tuner trace, session curve.
  static const double graph = 56;

  /// The place of a list that is still loading.
  static const double loadingRow = 96;

  /// The tuner needle.
  static const double gauge = 120;

  /// One staff of a line to read, with room for ledger lines and a symbol.
  static const double staff = 104;

  /// The moving line of notes in practice; the same when it is hidden, so
  /// nothing below it moves.
  static const double scoreStrip = 190;

  /// The staff above the moving line, for lessons read from a staff: twenty
  /// half line spaces and a lane for the marks.
  static const double staffStrip = 154;

  /// Number columns of a history table.
  static const double columnNarrow = 76;
  static const double columnWide = 84;

  /// Drawn figures, three steps with the sides of the drawing (200 : 216).
  static const double figureSmallWidth = 170;
  static const double figureSmallHeight = 184;
  static const double figureWidth = 200;
  static const double figureHeight = 216;
  static const double figureLargeWidth = 220;
  static const double figureLargeHeight = 236;
}

/// Type sizes in logical pixels (they scale with the user's text size).
/// Nothing below [caption]: 12 is the floor for secondary text (A11Y-06).
abstract final class OstinatoType {
  static const double caption = 12;

  /// Secondary labels and helper lines that sit just above the caption floor.
  static const double captionPlus = 12.5;
  static const double small = 13;

  /// Compact body copy in cards and lists, half a step above [small].
  static const double smallPlus = 13.5;
  static const double body = 14;

  /// Reading copy and card titles, half a step above [body].
  static const double bodyNudge = 14.5;

  /// Reading text that is slightly larger than [body] (lesson and drill copy).
  static const double bodyPlus = 15;
  static const double lead = 16;

  /// Emphasised short lines and card values between [lead] and [title].
  static const double leadPlus = 17;
  static const double title = 18;

  /// Card and state-panel titles, just above [title].
  static const double titleNudge = 19;

  /// Screen and dialog titles that sit above [title].
  static const double titlePlus = 20;
  static const double heading = 22;

  /// Large headline numbers and hero lines just below [display].
  static const double headingPlus = 26;
  static const double display = 28;

  /// One measured value that a screen is about: note name, cents, countdown.
  static const double figure = 42;
  static const double figureLarge = 56;
  static const double figureStage = 96;
}

/// Corner radii.
abstract final class OstinatoRadius {
  /// Tips of the tiny level bars.
  static const double hair = 1.5;

  /// Thin bars and progress lines.
  static const double xs = 4;

  /// Small chips and meter bars, just under [sm].
  static const double smMinus = 7;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;

  /// Large buttons, just above [lg].
  static const double lgNudge = 17;

  /// Large cards and panels, a step above [lg].
  static const double lgPlus = 18;

  /// Sheets and big containers, between [lgPlus] and [xl].
  static const double xlMinus = 20;
  static const double xl = 22;

  /// Areas that fill most of a screen: camera view, tap pad.
  static const double xxl = 28;
  static const double pill = 40;

  /// The "stand here" outline over the camera picture.
  static const double cameraFrame = 90;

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
