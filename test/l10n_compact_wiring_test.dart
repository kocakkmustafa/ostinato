// OST-246: the compact form must actually reach the package. pubspec.yaml has
// to run the first-party l10n_compact transformer on assets/l10n/, and the
// transformer package must be a path dependency (no third-party addition).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final pubspec = File('pubspec.yaml').readAsStringSync();

  test('every packaged assets/l10n file is packed through l10n_compact', () {
    // YENİ-13: files are listed one by one (no directory entry): 14 main
    // catalogs + 12 course files each of gtr, ear, voc and pno.
    final entries = RegExp(
      r'- path: (assets/l10n/\S+\.json)\n(\s+transformers:\n\s+- package: l10n_compact\b)?',
    ).allMatches(pubspec).toList();
    expect(entries.length, 14 + 12 * 4);
    for (final m in entries) {
      expect(m.group(2), isNotNull, reason: '${m.group(1)} has no transformer');
    }
    expect(pubspec.contains('- path: assets/l10n/\n'), isFalse);
  });

  test('the transformer is a first-party path dependency', () {
    expect(
      RegExp(r'l10n_compact:\n\s+path: tool/l10n_compact\b').hasMatch(pubspec),
      isTrue,
    );
    expect(File('tool/l10n_compact/pubspec.yaml').existsSync(), isTrue);
    expect(
      File('tool/l10n_compact/pubspec.yaml').readAsStringSync(),
      isNot(contains('dependencies:')),
    );
  });
}
