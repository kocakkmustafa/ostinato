// O2-095: the back arrow points to where "back" is. ‹ is a mirrored sign: the
// text engine turns it in right-to-left languages, so no code swaps it by hand.
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/design/widgets.dart';

import 'support/overflow_rig.dart';

const _scale = 4.0;

/// The mean x of the ink near the top and in the middle of the glyph.
Future<(double, double)> _ink(WidgetTester tester, GlobalKey key) async {
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final box = tester
      .getRect(
        find.descendant(of: find.byKey(key), matching: find.byType(RichText)),
      )
      .shift(-tester.getTopLeft(find.byKey(key)));
  late final int width;
  late final Uint8List bytes;
  await tester.runAsync(() async {
    final ui.Image image = await boundary.toImage(pixelRatio: _scale);
    width = image.width;
    bytes = (await image.toByteData())!.buffer.asUint8List();
  });
  int at(int x, int y) => (y * width + x) * 4;
  final left = (box.left * _scale).ceil(), top = (box.top * _scale).ceil();
  final background = at(left, top);
  final rows = <double>[];
  for (var y = top; y < (box.bottom * _scale).floor(); y++) {
    final ink = [
      for (var x = left; x < (box.right * _scale).floor(); x++)
        if ([
              for (var c = 0; c < 4; c++)
                (bytes[at(x, y) + c] - bytes[background + c]).abs(),
            ].reduce((a, b) => a + b) >
            150)
          x,
    ];
    if (ink.isNotEmpty) rows.add(ink.reduce((a, b) => a + b) / ink.length);
  }
  expect(rows.length, greaterThan(8), reason: 'the arrow is drawn');
  return (rows[1], rows[rows.length ~/ 2]);
}

/// Counts the lines a painter draws.
final class _LineCounter implements Canvas {
  int lines = 0;
  @override
  void drawLine(Offset p1, Offset p2, Paint paint) => lines++;
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

void main() {
  for (final (direction, name) in [
    (TextDirection.ltr, 'English'),
    (TextDirection.rtl, 'Arabic'),
  ]) {
    testWidgets('back arrow points back: $name', (tester) async {
      await tester.runAsync(loadRealFonts);
      final key = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: direction,
            child: Center(
              child: RepaintBoundary(
                key: key,
                child: GlassIconButton(
                  icon: '‹',
                  semanticLabel: 'Back',
                  onTap: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final (top, middle) = await _ink(tester, key);
      expect(
        middle,
        direction == TextDirection.ltr ? lessThan(top) : greaterThan(top),
        reason: 'the tip of the arrow',
      );
    });
  }

  test('the posture mark is a dashed line, as the lesson text says', () {
    int lines(double? marker) {
      final canvas = _LineCounter();
      SkeletonFigurePainter(
        markerDeg: marker,
      ).paint(canvas, const Size(200, 240));
      return canvas.lines;
    }

    expect(lines(5) - lines(null), greaterThan(10));
  });
}
