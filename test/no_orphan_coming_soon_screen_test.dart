// OST-224 (folded into OST-057 / #219): the voice/piano "Coming soon" page is
// gone from `lib/`. #219 closed both instruments (route returns an empty box,
// the library gives no card or starter row), which left the screen orphaned.
// This test is the witness: no file under `lib/` may define a screen with
// that name, and the old file must not exist.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

Iterable<File> _libDartFiles() => Directory('lib')
    .listSync(recursive: true)
    .whereType<File>()
    .where((File f) => f.path.endsWith('.dart'));

void main() {
  test('no screen class named ComingSoonInstrumentScreen under lib/', () {
    final RegExp decl = RegExp(r'class\s+ComingSoonInstrumentScreen\b');
    final List<String> hits = <String>[
      for (final File f in _libDartFiles())
        if (decl.hasMatch(f.readAsStringSync())) f.path,
    ];
    expect(hits, isEmpty, reason: 'orphan "Coming soon" screen still declared');
  });

  test('the old screen file is gone', () {
    expect(
      File('lib/app/screens/coming_soon_instrument_screen.dart').existsSync(),
      isFalse,
    );
  });

  test('positive twin: the scan sees real screen classes', () {
    final RegExp decl = RegExp(r'class\s+InstrumentScreenRoute\b');
    final int found = _libDartFiles()
        .where((File f) => decl.hasMatch(f.readAsStringSync()))
        .length;
    expect(found, 1, reason: 'scan is blind: InstrumentScreenRoute not found');
  });
}
