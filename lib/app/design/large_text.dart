import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'ostinato_tokens.dart';

/// Text scaled above 1.3x: rows give their second text or their button a line
/// of its own then, so that no word has to break or to leave its box.
bool largeText(BuildContext context) {
  const size = OstinatoType.body;
  return MediaQuery.textScalerOf(context).scale(size) > size * 1.3 + 0.05;
}

/// Small text at twice its size or more: the width belongs to the words, and
/// what stands beside a text (a sign, a switch, a back button) goes above or
/// below.
bool hugeText(BuildContext context) =>
    isHugeText(MediaQuery.textScalerOf(context));

/// [hugeText] where there is no context yet. The small text is asked: Android's
/// largest setting doubles only text up to 12 and makes 14 just 26, less than
/// an iPhone size below twice does (27), so no border on 14 fits both. The
/// iPhone enlarges every text alike. 0.05: the phone's own rounding.
bool isHugeText(TextScaler scaler) =>
    scaler.scale(OstinatoType.caption) >= OstinatoType.caption * 2 - 0.05;

/// The room round a card's content: as designed, and with [hugeText] at the
/// sides no more than a small gap, because the width belongs to the words.
EdgeInsets textRoom(BuildContext context, EdgeInsets designed) =>
    hugeText(context)
    ? designed.copyWith(
        left: math.min(designed.left, OstinatoSpace.sm), // fiziksel-yön: çift
        right: math.min(designed.right, OstinatoSpace.sm), // fiziksel-yön: çift
      )
    : designed;
