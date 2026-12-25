import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'large_text.dart';
import 'ostinato_tokens.dart';

/// A few choices of which one holds, beside each other in a pill. In large
/// text, and where a word would not fit into its part of the width, they stand
/// under each other in a box with small corners: a round end cut the first and
/// the last word there (O2-080, desk 15).
class ChoiceRow<T extends Object> extends StatelessWidget {
  const ChoiceRow({
    required this.choices,
    required this.selected,
    required this.onSelected,
    super.key,
  });

  /// Value and label, in reading order.
  final List<(T, String)> choices;
  final T selected;
  final ValueChanged<T> onSelected;

  /// Material's own room beside a label.
  static const double _usualRoom = OstinatoSpace.md;

  /// The widest word, as the button draws it: a label of several words may go
  /// on in a second line.
  double _widest(BuildContext context) {
    final style = Theme.of(context).textTheme.labelLarge;
    var widest = 0.0;
    for (final word in choices.expand((c) => c.$2.split(' '))) {
      final painter = TextPainter(
        text: TextSpan(
          text: word,
          style: MediaQuery.boldTextOf(context)
              ? style?.copyWith(fontWeight: FontWeight.bold)
              : style,
        ),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        locale: Localizations.maybeLocaleOf(context),
      )..layout();
      widest = math.max(widest, painter.width);
      painter.dispose();
    }
    return widest;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final spare = box.maxWidth / choices.length - _widest(context);
      final stacked = largeText(context) || spare < 2 * OstinatoSpace.xs;
      if (!stacked) {
        return _row(
          Axis.horizontal,
          spare < 2 * _usualRoom
              ? SegmentedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: OstinatoSpace.xs,
                  ),
                )
              : null,
          Text.new,
        );
      }
      final direction = Directionality.of(context);
      const room = EdgeInsets.symmetric(
        horizontal: OstinatoSpace.md,
        vertical: OstinatoSpace.sm,
      );
      // Flutter turns the order round in a right-to-left language, also when
      // the choices stand under each other: the first one stood at the bottom.
      return Directionality(
        textDirection: TextDirection.ltr,
        child: _row(
          Axis.vertical,
          SegmentedButton.styleFrom(
            padding: room,
            shape: RoundedRectangleBorder(
              borderRadius: OstinatoRadius.all(OstinatoRadius.md),
            ),
          ),
          (label) => ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: math.max(0, box.maxWidth - room.horizontal),
            ),
            // The row is one line high: a label wider than the screen gets
            // smaller, a second line would have no room.
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(label, textDirection: direction),
            ),
          ),
        ),
      );
    },
  );

  Widget _row(Axis axis, ButtonStyle? style, Widget Function(String) label) =>
      SegmentedButton<T>(
        direction: axis,
        style: style,
        showSelectedIcon: false,
        segments: [
          for (final (value, name) in choices)
            ButtonSegment(value: value, label: label(name)),
        ],
        selected: {selected},
        onSelectionChanged: (s) => onSelected(s.first),
      );
}

/// One of several choices that stand in a [Wrap]. A chip keeps its label on one
/// line and lets the end fade out. In large text it goes on in a second line
/// here, the check mark, as high as the text, leaves its room to the words, and
/// a strong edge marks the chosen one.
class ChoiceWord extends StatelessWidget {
  const ChoiceWord({
    required this.label,
    required this.selected,
    required this.onSelected,
    super.key,
  });

  final String label;
  final bool selected;
  final ValueChanged<bool>? onSelected;

  @override
  Widget build(BuildContext context) {
    if (!largeText(context)) {
      return ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: onSelected,
      );
    }
    const room = EdgeInsets.all(OstinatoSpace.sm);
    const edge = OstinatoSpace.hair;
    return LayoutBuilder(
      builder: (context, box) => ChoiceChip(
        // The chip measures the label before it takes its own room off: without
        // this width the last line was cut.
        label: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: math.max(0, box.maxWidth - room.horizontal - 2 * edge),
          ),
          child: Text(label, softWrap: true, maxLines: _lines),
        ),
        padding: room,
        labelPadding: EdgeInsets.zero,
        showCheckmark: false,
        side: selected
            ? BorderSide(
                color: Theme.of(context).colorScheme.onSurface,
                width: edge,
              )
            : null,
        selected: selected,
        onSelected: onSelected,
      ),
    );
  }

  /// More than any label needs; a chip's own limit is one.
  static const int _lines = 6;
}
