import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// YENİ-23: the practice loop screen was split into a state machine file and
/// view part files. No file of the split may grow past the ceiling again.
const _ceiling = 600;

void main() {
  test('every practice_loop_screen*.dart file stays within $_ceiling lines', () {
    final files = Directory('lib/app/practice/loop')
        .listSync()
        .whereType<File>()
        .where((f) {
          final name = f.path.split('/').last;
          return name.startsWith('practice_loop_screen') &&
              name.endsWith('.dart');
        })
        .toList();
    expect(files, isNotEmpty);
    for (final f in files) {
      final lines = f.readAsLinesSync().length;
      expect(lines, lessThanOrEqualTo(_ceiling), reason: '${f.path}: $lines');
    }
  });
}
