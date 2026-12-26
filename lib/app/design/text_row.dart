import 'package:flutter/material.dart';

import 'large_text.dart';
import 'ostinato_tokens.dart';

/// A text with something beside it (a back button, a switch, a sign): a row,
/// and with [hugeText] a column in the same order, so that the text has the
/// whole width and no word of it breaks (O2-080). Give it what a [Row] gets:
/// the text in an [Expanded], gaps as a [SizedBox] with a width.
class TextRow extends StatelessWidget {
  const TextRow({
    super.key,
    required this.children,
    this.crossAxisAlignment = CrossAxisAlignment.center,
    this.mainAxisAlignment = MainAxisAlignment.start,
    this.gapBelow = 0,
  });

  final List<Widget> children;
  final CrossAxisAlignment crossAxisAlignment;
  final MainAxisAlignment mainAxisAlignment;

  /// The gap under the column where such rows follow each other: the sign at
  /// the end of one would stand at the sign of the next.
  final double gapBelow;

  @override
  Widget build(BuildContext context) => hugeText(context)
      ? Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final child in children) _stacked(child),
            if (gapBelow > 0) SizedBox(height: gapBelow),
          ],
        )
      : Row(
          crossAxisAlignment: crossAxisAlignment,
          mainAxisAlignment: mainAxisAlignment,
          children: children,
        );

  static Widget _stacked(Widget child) => switch (child) {
    Flexible() => child.child,
    SizedBox(:final width?, child: null) => SizedBox(height: width),
    _ => child,
  };
}

/// A [ListTile] whose words keep the width: with [hugeText] the sign before the
/// title goes above it and what follows goes below. A [trailing] that holds
/// words ([wordsAtEnd]) goes below from [largeText] on, because a tile gives
/// its end only 56 of height and shares the width with the title.
ListTile textTile(
  BuildContext context, {
  Key? key,
  bool enabled = true,
  Color? textColor,
  Color? iconColor,
  Widget? leading,
  required Widget title,
  Widget? subtitle,
  Widget? trailing,
  bool wordsAtEnd = false,
  GestureTapCallback? onTap,
}) {
  final huge = hugeText(context);
  final below = huge || (wordsAtEnd && largeText(context));
  // A tile colours only the signs it holds at its own two ends.
  final theme = Theme.of(context);
  final signs = IconThemeData(
    color: enabled
        ? iconColor ?? theme.colorScheme.onSurfaceVariant
        : theme.disabledColor,
  );
  Widget sign(Widget child) => IconTheme.merge(data: signs, child: child);
  return ListTile(
    key: key,
    enabled: enabled,
    textColor: textColor,
    iconColor: iconColor,
    contentPadding: huge
        ? const EdgeInsets.symmetric(horizontal: OstinatoSpace.sm)
        : null,
    leading: huge ? null : leading,
    title: huge && leading != null ? _stack([sign(leading), title]) : title,
    subtitle: below && trailing != null
        ? _stack([?subtitle, sign(trailing)])
        : subtitle,
    trailing: below ? null : trailing,
    onTap: onTap,
  );
}

Widget _stack(List<Widget> children) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  mainAxisSize: MainAxisSize.min,
  spacing: OstinatoSpace.xs,
  children: children,
);

/// A [SwitchListTile] whose words keep the width: with [hugeText] the switch
/// stands under them. One control for a screen reader either way.
Widget textSwitchTile(
  BuildContext context, {
  Key? key,
  EdgeInsetsGeometry? contentPadding,
  bool? dense,
  required Widget title,
  Widget? subtitle,
  required bool value,
  required ValueChanged<bool>? onChanged,
}) {
  if (!hugeText(context)) {
    return SwitchListTile(
      key: key,
      contentPadding: contentPadding,
      dense: dense,
      title: title,
      subtitle: subtitle,
      value: value,
      onChanged: onChanged,
    );
  }
  return MergeSemantics(
    key: key,
    child: ListTile(
      contentPadding: contentPadding,
      dense: dense,
      enabled: onChanged != null,
      title: title,
      subtitle: _stack([
        ?subtitle,
        ExcludeFocus(
          child: Switch(value: value, onChanged: onChanged),
        ),
      ]),
      onTap: onChanged == null ? null : () => onChanged(!value),
    ),
  );
}

/// A [CheckboxListTile] whose words keep the width: with [hugeText] the box
/// stands under them. One control for a screen reader either way.
Widget textCheckTile(
  BuildContext context, {
  Key? key,
  required Widget title,
  required bool value,
  required ValueChanged<bool> onChanged,
}) {
  if (!hugeText(context)) {
    return CheckboxListTile(
      key: key,
      title: title,
      value: value,
      onChanged: (v) => onChanged(v ?? false),
    );
  }
  return MergeSemantics(
    key: key,
    child: ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: OstinatoSpace.sm),
      title: title,
      subtitle: ExcludeFocus(
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: Checkbox(
            value: value,
            onChanged: (v) => onChanged(v ?? false),
          ),
        ),
      ),
      onTap: () => onChanged(!value),
    ),
  );
}
