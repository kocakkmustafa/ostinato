// O2-080, O2-059 (return from the device desk): what the largest text of the
// phone did and no test saw. A box of a fixed height does not overflow, it
// clips: no exception, no `maxLines`. So every text on the screen is asked
// here whether its box is as high as its lines, whether one of its words is
// broken inside, and whether a button's word stays inside the button's shape.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// The largest accessibility size of iOS: 53 pt for a body text of 17 pt.
const double iosLargestText = 53 / 17;

/// Android's largest font size (200 %) as the phone itself scales, not twice
/// everything: 12 becomes 24, but 14 only 26 and 20 only 34. The table is the
/// one of Android's `FontScaleConverterFactory` for 2.0 (since Android 14).
final class AndroidLargestText extends TextScaler {
  const AndroidLargestText();
  static const _sp = [
    0.0,
    8.0,
    10.0,
    12.0,
    14.0,
    18.0,
    20.0,
    24.0,
    30.0,
    100.0,
  ];
  static const _dp = [
    0.0,
    16.0,
    20.0,
    24.0,
    26.0,
    30.0,
    34.0,
    36.0,
    38.0,
    100.0,
  ];

  @override
  double scale(double fontSize) {
    for (var i = 1; i < _sp.length; i++) {
      if (fontSize > _sp[i]) continue;
      final part = (fontSize - _sp[i - 1]) / (_sp[i] - _sp[i - 1]);
      return _dp[i - 1] + part * (_dp[i] - _dp[i - 1]);
    }
    return fontSize;
  }

  @override
  double get textScaleFactor => 2;

  @override
  String toString() => 'Android 200 %';
}

/// Languages whose lines may break between any two characters.
const _breaksAnywhere = <String>{'ja', 'ko', 'zh'};

/// The shipped fonts have no letters of these; the "missing" box stands in.
/// It has the height of a line but not the width of the phone's own letters,
/// so a word broken inside cannot be judged here.
const _standInLetters = <String>{'ar', 'hi'};

/// Every text below [under] (the whole screen without it) that is laid out.
List<RenderParagraph> shownParagraphs(WidgetTester t, [Finder? under]) {
  final out = <RenderParagraph>[];
  void visit(RenderObject o) {
    if (o is RenderParagraph && o.hasSize) out.add(o);
    o.visitChildren(visit);
  }

  if (under == null) {
    for (final view in t.binding.renderViews) {
      visit(view);
    }
  } else {
    for (final e in under.evaluate()) {
      visit(e.renderObject!);
    }
  }
  return out;
}

/// Texts whose box is lower than their lines, one-letter signs included.
List<String> cutParagraphs(WidgetTester t, [Finder? under]) => [
  for (final p in shownParagraphs(t, under))
    if (_neededHeight(p) case final needed when needed > p.size.height + 0.5)
      '"${p.text.toPlainText()}" needs ${needed.round()}, '
          'has ${p.size.height.round()}',
];

/// The line a card gives a text with a sign (24) at its end: the page's edges
/// (20), the card's border and its room at the sides (8). At 320 that is 238;
/// some long words are wider than that in the largest text.
double _widestLine(WidgetTester t) =>
    t.view.physicalSize.width / t.view.devicePixelRatio - 2 * (20 + 1 + 8) - 24;

/// Asked with the width the text was offered, not with the one it took: laid
/// out again at exactly its own rounded width, a line can break that stands
/// whole on the screen ("Écouter à ♩=60").
double _neededHeight(RenderParagraph p) =>
    p.getDryLayout(p.constraints.widthConstraints()).height;

/// Words whose letters stand on two lines. A break after a hyphen or a slash
/// is none. A word wider than [widest] may break, but only in a box that is
/// itself at least that wide: a narrower one has taken room from it.
List<String> brokenWords(WidgetTester t, {Finder? under, double? widest}) {
  final texts = find.byType(RichText).evaluate();
  if (texts.isEmpty) return const [];
  final language = Localizations.localeOf(texts.first).languageCode;
  final fits = widest ?? _widestLine(t);
  if (_breaksAnywhere.contains(language) ||
      _standInLetters.contains(language)) {
    return const [];
  }
  final out = <String>[];
  for (final p in shownParagraphs(t, under)) {
    final text = p.text.toPlainText();
    for (final m in RegExp(r'[^\s\-–—/·…]+').allMatches(text)) {
      final boxes = p.getBoxesForSelection(
        TextSelection(baseOffset: m.start, extentOffset: m.end),
      );
      final lines = {for (final b in boxes) b.top.round()};
      if (lines.length < 2) continue;
      final width = boxes.fold(0.0, (sum, b) => sum + b.right - b.left);
      if (width > fits && p.size.width >= fits - 0.5) continue;
      out.add(
        '"${m[0]}" in "$text" (${width.round()} in '
        '${p.size.width.round()})',
      );
    }
  }
  return out;
}

/// Lines of a button's text that leave the button's shape (the round ends).
List<String> outsideButtons(WidgetTester t, [Finder? under]) {
  final out = <String>[];
  final buttons = find.bySubtype<ButtonStyleButton>(skipOffstage: false);
  final all = under == null
      ? buttons
      : find.descendant(of: under, matching: buttons, skipOffstage: false);
  for (final button in all.evaluate()) {
    final materials = find.descendant(
      of: find.byElementPredicate((e) => e == button, skipOffstage: false),
      matching: find.byType(Material, skipOffstage: false),
      skipOffstage: false,
    );
    final element = materials.evaluate().first;
    final material = element.widget as Material;
    // A button without a fill or an edge has no shape to leave.
    if (button.widget is TextButton) continue;
    final box = element.renderObject! as RenderBox;
    final shape = material.shape!.getOuterPath(
      (Offset.zero & box.size).inflate(0.5),
      textDirection: Directionality.of(element),
    );
    out.addAll(_leaves(box, box, shape));
  }
  return out;
}

/// Lines of the texts below [from] that leave [shape], which is drawn in the
/// coordinates of [box].
List<String> _leaves(RenderObject from, RenderBox box, Path shape) {
  final out = <String>[];
  void visit(RenderObject o) {
    if (o is RenderParagraph && o.text.toPlainText().trim().length > 1) {
      final size = o.textScaler.scale(o.text.style?.fontSize ?? 14);
      final painter =
          TextPainter(
            text: o.text,
            textDirection: o.textDirection,
            textAlign: o.textAlign,
            textScaler: o.textScaler,
            locale: o.locale,
          )..layout(
            minWidth: o.constraints.minWidth,
            maxWidth: o.softWrap ? o.constraints.maxWidth : double.infinity,
          );
      for (final l in painter.computeLineMetrics()) {
        final ink = Rect.fromLTRB(
          l.left,
          l.baseline - size * 0.68,
          l.left + l.width,
          l.baseline + size * 0.2,
        );
        for (final corner in [
          ink.topLeft,
          ink.topRight,
          ink.bottomLeft,
          ink.bottomRight,
        ]) {
          final at = o.localToGlobal(corner, ancestor: box);
          if (!shape.contains(at)) {
            out.add(
              '"${o.text.toPlainText()}" line ${l.lineNumber + 1} '
              'leaves ${box.size} at $at',
            );
            break;
          }
        }
      }
      painter.dispose();
    }
    o.visitChildren(visit);
  }

  visit(from);
  return out;
}

/// The rows of choices ([SegmentedButton]) below [under]: a label that leaves
/// its own segment, the shape drawn round the row, or the screen. The row
/// clips its labels to that shape without any error (desk 15: "Ukulele" and
/// "Chromatic" in a round pill).
List<String> outsideSegments(WidgetTester t, [Finder? under]) {
  final out = <String>[];
  final rows = find.byWidgetPredicate((w) => w is SegmentedButton);
  final all = under == null ? rows : find.descendant(of: under, matching: rows);
  for (final row in all.evaluate()) {
    late final RenderBox box;
    void search(Element e) {
      if ('${e.widget.runtimeType}'.startsWith('_SegmentedButtonRender')) {
        box = e.renderObject! as RenderBox;
      } else {
        e.visitChildren(search);
      }
    }

    row.visitChildren(search);
    // The render object of Flutter is private, what it draws with is not.
    final drawn = box as dynamic;
    final room = drawn.tapTargetVerticalPadding as double;
    final shape = (drawn.enabledBorder as OutlinedBorder).getInnerPath(
      Rect.fromLTWH(0, room / 2, box.size.width, box.size.height - room),
      textDirection: Directionality.of(row),
    );
    final screen = t.view.physicalSize.width / t.view.devicePixelRatio;
    final segments = find.descendant(
      of: find.byElementPredicate((e) => e == row),
      matching: find.byType(TextButton),
    );
    for (final segment in segments.evaluate()) {
      final own = segment.renderObject! as RenderBox;
      final at = own.localToGlobal(Offset.zero) & own.size;
      if (at.left < -0.01 || at.right > screen + 0.01) {
        out.add('a segment leaves the screen: $at');
      }
      final ownShape = Path()..addRect((Offset.zero & own.size).inflate(0.01));
      out
        ..addAll(_leaves(own, box, shape))
        ..addAll(_leaves(own, own, ownShape));
    }
  }
  return out;
}

/// Chips keep their word on one line and let it fade out at their end.
List<String> fadedChips(WidgetTester t, [Finder? under]) {
  final chips = find.byType(RawChip);
  final all = under == null
      ? chips
      : find.descendant(of: under, matching: chips);
  return [
    for (final chip in all.evaluate())
      for (final p in shownParagraphs(
        t,
        find.byElementPredicate((e) => e == chip),
      ))
        if (!p.softWrap || p.maxLines == 1)
          if (p.getMaxIntrinsicWidth(double.infinity) case final needed
              when needed > p.size.width + 0.5)
            '"${p.text.toPlainText()}" needs ${needed.round()}, '
                'has ${p.size.width.round()}',
  ];
}

/// Everything above in one list.
List<String> largestTextFaults(
  WidgetTester t, {
  Finder? under,
  double? widest,
}) => [
  for (final f in cutParagraphs(t, under)) 'cut: $f',
  for (final f in brokenWords(t, under: under, widest: widest)) 'broken: $f',
  for (final f in outsideButtons(t, under)) 'outside: $f',
  for (final f in outsideSegments(t, under)) 'segment: $f',
  for (final f in fadedChips(t, under)) 'chip: $f',
];

/// Looks at the page from its start to its end, one screen after the other:
/// a lazy list builds only what is near the screen.
Future<List<String>> faultsToTheEnd(WidgetTester t) async {
  final out = <String>{...largestTextFaults(t)};
  final lists = find.byWidgetPredicate(
    (w) =>
        w is Scrollable &&
        axisDirectionToAxis(w.axisDirection) == Axis.vertical,
  );
  if (lists.evaluate().isEmpty) return out.toList();
  // The page itself is the highest of them (a field scrolls too).
  final position = t
      .stateList<ScrollableState>(lists)
      .map((s) => s.position)
      .reduce((a, b) => b.viewportDimension > a.viewportDimension ? b : a);
  for (var i = 0; i < 200 && position.extentAfter > 0; i++) {
    position.jumpTo(
      (position.pixels + position.viewportDimension * 0.8).clamp(
        0,
        position.maxScrollExtent,
      ),
    );
    await t.pump();
    out.addAll(largestTextFaults(t));
  }
  if (position.extentAfter > 0) out.add('the end of the page was not reached');
  return out.toList();
}
