import 'package:flutter/material.dart';

import '../app_theme.dart';
import '../design/ostinato_theme.dart';
import '../design/widgets.dart' show FocusRing;
import '../ui_copy.dart';
import 'drill_copy.dart';
import 'drill_generator.dart' show KeyboardFigure;

/// Where the keys of a drawn keyboard are: [whites] white keys from the white
/// key [first] (MIDI) on, with the black keys between and beside them.
final class KeyboardPlaces {
  const KeyboardPlaces(this.first, this.whites);

  final int first, whites;

  static bool black(int midi) => const {1, 3, 6, 8, 10}.contains(midi % 12);

  /// The keys with their places; the white keys come first, the black ones lie
  /// over them. A black key at the edge shows half.
  List<(int, Rect)> keys(Size size) {
    final w = size.width / whites, h = size.height;
    final under = <(int, Rect)>[], over = <(int, Rect)>[];
    void blackAt(int midi, int line) {
      if (black(midi)) {
        over.add((
          midi,
          Rect.fromLTWH((line - 0.32) * w, 0, w * 0.64, h * 0.6),
        ));
      }
    }

    var midi = first;
    blackAt(midi - 1, 0);
    for (var i = 0; i < whites; i++) {
      under.add((midi, Rect.fromLTWH(i * w, 0, w, h)));
      blackAt(midi + 1, i + 1);
      midi += black(midi + 1) ? 2 : 1;
    }
    return [...under, ...over];
  }
}

/// F2.6 keyboard diagram: white and black keys (two octaves from C4 unless the
/// question says otherwise), the marked keys filled with the primary colour.
class DrillKeyboardPainter extends CustomPainter {
  DrillKeyboardPainter({
    required this.marked,
    required this.palette,
    this.lowest = 60,
    this.whites = 15,
    this.scale = const [],
    this.choices = const [],
    this.numberStyle,
    this.expected,
    this.chosen,
  });

  final List<int> marked;
  final OstinatoPalette palette;

  /// MIDI of the white key on the left.
  final int lowest;
  final int whites;

  /// Keys of a scale: a small dot each.
  final List<int> scale;

  /// Keys to choose from: a disc each, with 1, 2, 3 … in [numberStyle].
  final List<int> choices;
  final TextStyle? numberStyle;

  /// Once answered: the key that was expected and the one that was chosen.
  final int? expected, chosen;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width / whites;
    final edge = Paint()
      ..color = palette.outline
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    canvas
      ..save()
      ..clipRect(Offset.zero & size);
    for (final (midi, place) in KeyboardPlaces(lowest, whites).keys(size)) {
      final black = KeyboardPlaces.black(midi);
      final isMarked = marked.contains(midi);
      canvas.drawRect(
        place,
        Paint()
          ..color = isMarked
              ? palette.primary
              : black
              ? palette.ink
              : palette.surface,
      );
      if (!black) canvas.drawRect(place, edge);
      final spot = Offset(
        place.center.dx,
        black ? place.bottom - w * 0.42 : size.height * 0.85,
      );
      final choice = choices.indexOf(midi);
      if (choice >= 0) {
        final fill = midi == expected
            ? palette.success
            : midi == chosen
            ? palette.warnInk
            : palette.primary;
        canvas
          ..drawCircle(spot, w * 0.4, Paint()..color = palette.surface)
          ..drawCircle(spot, w * 0.36, Paint()..color = fill);
        if (numberStyle case final style?) {
          final tp = TextPainter(
            text: TextSpan(text: '${choice + 1}', style: style),
            textDirection: TextDirection.ltr,
          )..layout();
          tp.paint(canvas, spot - Offset(tp.width / 2, tp.height / 2));
        }
      } else if (isMarked) {
        // The mark reads without colour too.
        canvas.drawCircle(spot, w * 0.16, Paint()..color = palette.onPrimary);
      } else if (scale.contains(midi)) {
        canvas.drawCircle(
          spot,
          w * 0.1,
          Paint()..color = black ? palette.surface : palette.ink,
        );
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(DrillKeyboardPainter old) =>
      old.palette != palette ||
      old.lowest != lowest ||
      old.whites != whites ||
      old.expected != expected ||
      old.chosen != chosen ||
      old.numberStyle != numberStyle ||
      old.marked.join(' ') != marked.join(' ') ||
      old.choices.join(' ') != choices.join(' ') ||
      old.scale.join(' ') != scale.join(' ');
}

/// Where a key stands among the groups of two and three black keys, without its
/// name.
String keyPlace(BuildContext context, int midi) {
  final at = midi % 12;
  final (copy, first) = switch (at) {
    0 || 5 => (DrillCopy.keyLeftOfGroup, 0),
    4 || 11 => (DrillCopy.keyRightOfGroup, 0),
    2 || 7 => (DrillCopy.keyInGroup, 1),
    9 => (DrillCopy.keyInGroup, 2),
    1 || 6 => (DrillCopy.keyBlack, 1),
    3 || 8 => (DrillCopy.keyBlack, 2),
    _ => (DrillCopy.keyBlack, 3),
  };
  return uiText(
    context,
    copy,
    values: {'v0': at < 5 ? 2 : 3, 'v1': first, 'v2': first + 1},
  );
}

/// The keyboard of a piano question. One of its choices answers, by touch
/// or from a hardware keyboard; the buttons under it give the same choices, so a
/// screen reader needs only those.
class DrillKeyboard extends StatelessWidget {
  const DrillKeyboard({
    super.key,
    required this.figure,
    required this.expected,
    required this.chosen,
    required this.onChoose,
  });

  final KeyboardFigure figure;

  /// The option that fits, and the chosen one once answered.
  final int expected;
  final int? chosen;
  final ValueChanged<int> onChoose;

  @override
  Widget build(BuildContext context) {
    final palette = OstinatoPalette.of(context);
    final choices = figure.choices;
    final answered = choices.isNotEmpty && chosen != null;
    final keyboard = LayoutBuilder(
      builder: (context, box) {
        // On a wide screen the keys grow no higher than a real one looks.
        final size = Size(box.maxWidth, (box.maxWidth / 2.6).clamp(0, 220));
        final places = KeyboardPlaces(figure.first, figure.whites);
        final digit = size.width / figure.whites * 0.46;
        final drawing = CustomPaint(
          key: const Key('drill-piano-keys'),
          size: size,
          painter: DrillKeyboardPainter(
            palette: palette,
            lowest: figure.first,
            whites: figure.whites,
            marked: [?figure.marked],
            scale: figure.scale,
            choices: choices,
            numberStyle: figure.numbered
                ? monoText(
                    size: digit, // boyut-yok: tuşa göre ölçekli
                    weight: FontWeight.w700,
                    color: palette.onPrimary,
                  )
                : null,
            expected: answered ? choices[expected] : null,
            chosen: answered ? choices[chosen!] : null,
          ),
        );
        if (choices.isEmpty || answered) return drawing;
        return Stack(
          children: [
            drawing,
            // The black keys come last: they lie over the white ones and take
            // the touch there.
            for (final (midi, place) in places.keys(size))
              if (choices.contains(midi))
                Positioned.fromRect(
                  rect: place,
                  child: Material(
                    type: MaterialType.transparency,
                    child: FocusRing(
                      child: InkWell(
                        key: Key('drill-piano-key-$midi'),
                        excludeFromSemantics: true,
                        onTap: () => onChoose(choices.indexOf(midi)),
                      ),
                    ),
                  ),
                )
              else if (KeyboardPlaces.black(midi))
                Positioned.fromRect(
                  rect: place,
                  child: const AbsorbPointer(child: SizedBox.expand()),
                ),
          ],
        );
      },
    );
    return switch (figure.marked) {
      null => keyboard,
      final marked => Semantics(
        // Both ends of a scale lie at the same place in a group: its number
        // tells them apart, as the drawing does.
        label: [
          if (figure.scale.contains(marked))
            uiText(
              context,
              DrillCopy.keyN,
              values: {'v0': figure.scale.indexOf(marked) + 1},
            ),
          keyPlace(context, marked),
        ].join('. '),
        child: keyboard,
      ),
    };
  }
}
