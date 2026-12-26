// O2-080: when the layouts for very large text switch on. Android's largest
// font size doubles the small text only (12 becomes 24, 14 becomes 26), so a
// rule that asked the text of 14 was never true on Android. The iPhone's sizes
// are linear: each of them keeps the side of the border it had.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/design/large_text.dart';

import 'support/largest_text.dart';

/// What a phone answers after its own rounding: its numbers are 32 bits wide.
final class _Answers extends TextScaler {
  const _Answers(this.twelve, this.fourteen);
  final double twelve, fourteen;
  @override
  double scale(double fontSize) => fontSize <= 12
      ? fontSize * twelve / 12
      : twelve + (fontSize - 12) * (fourteen - twelve) / 2;
  @override
  double get textScaleFactor => fourteen / 14;
}

void main() {
  test("the test's curve is Android's own at 200 %", () {
    const phone = AndroidLargestText();
    expect(
      [
        for (final sp in [8.0, 10.0, 12.0, 14.0, 18.0, 20.0, 24.0, 30.0])
          phone.scale(sp),
      ],
      [16, 20, 24, 26, 30, 34, 36, 38],
    );
    expect(phone.scale(16), 28);
    expect(phone.scale(65), 69);
    expect(phone.scale(120), 120);
  });

  test("Android's largest font size is huge text", () {
    expect(isHugeText(const AndroidLargestText()), isTrue);
    expect(isHugeText(const _Answers(23.999998, 25.999998)), isTrue);
  });

  test("Android's smaller font sizes are not", () {
    for (final (percent, twelve, fourteen) in [
      (115, 13.8, 16.4),
      (130, 15.6, 18.8),
      (150, 18.0, 22.0),
      (180, 21.6, 24.4),
      // Between two tables Android takes the middle.
      (190, 22.8, 25.2),
    ]) {
      expect(
        isHugeText(_Answers(twelve, fourteen)),
        isFalse,
        reason: '$percent %',
      );
    }
  });

  test("the iPhone's twelve sizes and a linear Android keep their side", () {
    // Points of the body text in each size; 17 is the normal one.
    for (final (points, huge) in [
      (14, false),
      (15, false),
      (16, false),
      (17, false),
      (19, false),
      (21, false),
      (23, false),
      (28, false),
      (33, false),
      (40, true),
      (47, true),
      (53, true),
    ]) {
      expect(
        isHugeText(TextScaler.linear(points / 17)),
        huge,
        reason: '$points',
      );
    }
    expect(isHugeText(const TextScaler.linear(1.95)), isFalse);
    expect(isHugeText(const TextScaler.linear(2)), isTrue);
  });
}
