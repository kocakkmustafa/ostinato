// OST-246: the compact form must actually reach the package. pubspec.yaml has
// to run the first-party l10n_compact transformer on assets/l10n/, and the
// transformer package must be a path dependency (no third-party addition).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final pubspec = File('pubspec.yaml').readAsStringSync();

  test('assets/l10n/ is packed through the l10n_compact transformer', () {
    expect(
      RegExp(
        r'- path: assets/l10n/\n\s+transformers:\n\s+- package: l10n_compact\b',
      ).hasMatch(pubspec),
      isTrue,
    );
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
