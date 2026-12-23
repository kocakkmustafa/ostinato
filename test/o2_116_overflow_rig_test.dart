// O2-116 (L4): the large-text matrix is only worth something when it covers all
// languages and measures them with letters of the right width.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_locale.dart';

import 'support/overflow_rig.dart';

double _width(String text, String family) {
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(fontFamily: family, fontSize: 100),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  addTearDown(painter.dispose);
  return painter.width;
}

void main() {
  setUpAll(loadRealFonts);

  test('the matrix covers every language of the app', () {
    expect(overflowLanguages.toSet(), {
      for (final l in appSupportedLocales) l.toLanguageTag(),
    });
  });

  for (final family in <String>['Hanken Grotesk', 'IBM Plex Mono']) {
    test('$family: Japanese, Korean and Chinese signs are one em wide', () {
      for (final sign in <String>['日', 'の', 'ー', '。', '한', '乐', '（']) {
        expect(_width(sign, family), closeTo(100, 0.5), reason: sign);
      }
      expect(_width('音楽の練習', family), closeTo(500, 1));
    });
  }

  test('the letters the fonts have keep their own width', () {
    // Widths of the untouched files.
    expect(_width('A', 'Hanken Grotesk'), closeTo(63.7, 0.1));
    expect(_width('ş', 'Hanken Grotesk'), closeTo(47, 0.1));
    expect(_width('A', 'IBM Plex Mono'), closeTo(60, 0.1));
  });
}
