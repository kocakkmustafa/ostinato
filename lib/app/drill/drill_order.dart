import 'package:flutter/material.dart';

import '../app_theme.dart';
import '../design/large_text.dart';
import '../design/ostinato_theme.dart';
import '../design/ostinato_tokens.dart';
import '../design/text_row.dart';
import '../ui_copy.dart';
import 'drill_copy.dart';

/// The text of a step: caring for the guitar (with the moment it belongs to)
/// or mapping a new piano piece.
UiCopy careStepCopy(String step) => switch (step) {
  'wipe_strings' => DrillCopy.careWipe,
  'loosen_strings_for_travel' => DrillCopy.careLoosen,
  'case' => DrillCopy.careCase,
  'humidity' => DrillCopy.careHumidity,
  'key_and_time_signature' => DrillCopy.mapKeyAndTime,
  'hand_positions' => DrillCopy.mapHands,
  'sections' => DrillCopy.mapSections,
  'hardest_bars' => DrillCopy.mapHardest,
  'practice_order' => DrillCopy.mapOrder,
  _ => DrillCopy.careTuning,
};

/// O2-143: steps to put in order. A tap gives a step the next number; Undo
/// takes the last one back. Check opens when every step has its number.
class OrderInput extends StatefulWidget {
  const OrderInput({
    super.key,
    required this.steps,
    required this.enabled,
    required this.onSubmit,
  });

  /// The steps as shown.
  final List<String> steps;
  final bool enabled;
  final ValueChanged<List<String>> onSubmit;

  @override
  State<OrderInput> createState() => _OrderInputState();
}

class _OrderInputState extends State<OrderInput> {
  final List<String> _entered = [];

  @override
  Widget build(BuildContext context) {
    final palette = OstinatoPalette.of(context);
    final canEdit = widget.enabled && _entered.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, step) in widget.steps.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: OstinatoSpace.sm),
            child: OutlinedButton(
              key: Key('drill-step-$i'),
              style: OutlinedButton.styleFrom(
                alignment: AlignmentDirectional.centerStart,
                padding: textRoom(
                  context,
                  const EdgeInsets.all(OstinatoSpace.mdPlus),
                ),
                side: _entered.contains(step)
                    ? BorderSide(
                        color: palette.primary,
                        width: OstinatoSize.focusBorder,
                      )
                    : null,
                // Numbered steps stay readable.
                disabledForegroundColor: palette.textBody,
              ),
              onPressed: widget.enabled && !_entered.contains(step)
                  ? () => setState(() => _entered.add(step))
                  : null,
              child: OrderedStep(
                number: _entered.contains(step)
                    ? _entered.indexOf(step) + 1
                    : null,
                step: step,
              ),
            ),
          ),
        Wrap(
          spacing: OstinatoSpace.sm,
          runSpacing: OstinatoSpace.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            TextButton(
              key: const Key('drill-undo'),
              onPressed: canEdit ? () => setState(_entered.removeLast) : null,
              child: Text(uiText(context, DrillCopy.undo)),
            ),
            TextButton(
              key: const Key('drill-clear'),
              onPressed: canEdit ? () => setState(_entered.clear) : null,
              child: Text(uiText(context, DrillCopy.clear)),
            ),
            FilledButton(
              key: const Key('drill-check'),
              onPressed:
                  widget.enabled && _entered.length == widget.steps.length
                  ? () => widget.onSubmit(List.of(_entered))
                  : null,
              child: Text(uiText(context, DrillCopy.check)),
            ),
          ],
        ),
      ],
    );
  }
}

/// A step with its number, or without one while it has none.
class OrderedStep extends StatelessWidget {
  const OrderedStep({super.key, required this.number, required this.step});

  final int? number;
  final String step;

  @override
  Widget build(BuildContext context) {
    final style = hankenText(size: OstinatoType.bodyPlus, height: 1.35);
    return TextRow(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (number case final n?) ...[
          Text('$n.', style: style.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(width: OstinatoSpace.sm),
        ],
        Expanded(
          child: Text(uiText(context, careStepCopy(step)), style: style),
        ),
      ],
    );
  }
}
