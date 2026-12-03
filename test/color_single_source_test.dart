// OST-023 stage 1: one colour source.
//
//  1. No raw `Color(0x…)` literal in `lib/` outside the three token files.
//     Allowed: `Colors.white/black/transparent`; token files are
//     `app_theme.dart` (the live palette), `design/ostinato_theme.dart`
//     (token classes) and `practice/loop/practice_visual_theme.dart`.
//  2. The "dead second source" is bound to the live palette: `OstinatoColors`
//     and `InstrumentHues` carry exactly the values of `OstinatoPalette.light`
//     (they had drifted: textMuted 6D677E vs 5F586D, piano ink 2B6F60 vs
//     2A6D5F). A role has ONE value.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_theme.dart';
import 'package:ostinato/app/design/ostinato_theme.dart';

const Set<String> _tokenFiles = <String>{
  'lib/app/app_theme.dart',
  'lib/app/design/ostinato_theme.dart',
  'lib/app/practice/loop/practice_visual_theme.dart',
};

final RegExp _rawHex = RegExp(r'Color\(0x[0-9A-Fa-f]{1,8}');

void main() {
  test('no raw Color(0x…) in lib/ outside the token files', () {
    final List<String> hits = <String>[];
    var scanned = 0;
    for (final FileSystemEntity e in Directory(
      'lib',
    ).listSync(recursive: true, followLinks: false)) {
      if (e is! File || !e.path.endsWith('.dart')) continue;
      final String path = e.path.replaceAll(r'\', '/');
      if (_tokenFiles.contains(path)) continue;
      scanned++;
      final List<String> lines = e.readAsLinesSync();
      for (int i = 0; i < lines.length; i++) {
        final String line = lines[i];
        if (line.trimLeft().startsWith('//')) continue;
        if (_rawHex.hasMatch(line)) hits.add('$path:${i + 1}');
      }
    }
    // Vacuity guard: the scan must really have looked at the app.
    expect(scanned, greaterThan(100), reason: 'scan covered too few files');
    expect(hits, isEmpty, reason: 'raw colour literals outside token files');
  });

  test('every token file still exists (the allow-list cannot go stale)', () {
    for (final String f in _tokenFiles) {
      expect(File(f).existsSync(), isTrue, reason: '$f missing');
    }
  });

  test('OstinatoColors equals the live light palette, role by role', () {
    const OstinatoPalette p = OstinatoPalette.light;
    expect(OstinatoColors.ink, p.ink);
    expect(OstinatoColors.inkSoft, p.inkSoft);
    expect(OstinatoColors.textBody, p.textBody);
    expect(OstinatoColors.textMuted, p.textMuted);
    expect(OstinatoColors.textFaint, p.textFaint);
    expect(OstinatoColors.textMono, p.textMono);
    expect(OstinatoColors.shell, p.shell);
    expect(OstinatoColors.surface, p.surface);
    expect(OstinatoColors.warnInk, p.warnInk);
  });

  void sameHue(String name, InstrumentHue a, InstrumentHue b) {
    expect(a.ink, b.ink, reason: '$name.ink');
    expect(a.band, b.band, reason: '$name.band');
    expect(a.chip, b.chip, reason: '$name.chip');
    expect(a.grad, b.grad, reason: '$name.grad');
    expect(a.gradAlt, b.gradAlt, reason: '$name.gradAlt');
    expect(a.soft, b.soft, reason: '$name.soft');
  }

  test('InstrumentHues equals the live light palette hues', () {
    const OstinatoPalette p = OstinatoPalette.light;
    sameHue('guitar', InstrumentHues.guitar, p.guitar);
    sameHue('voice', InstrumentHues.voice, p.voice);
    sameHue('piano', InstrumentHues.piano, p.piano);
  });
}
