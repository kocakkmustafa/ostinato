// OST-071 (decision B8): the four P1 skeletons (micro-etude, fallback mode,
// before/after, adaptive tempo) were pure Dart libraries nothing in the app
// called. They are removed, not parked; the code stays in git history as a
// 2.x candidate. This guard fails while any flag or path is back.
//
// Source-level on purpose: a removed flag leaves no runtime trace. The root
// can be moved with B8_GUARD_ROOT (used once to show the guard red on the
// tree before the removal).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

final String _root = Platform.environment['B8_GUARD_ROOT'] ?? '.';

/// Identifiers that must not appear anywhere in lib/, test/, integration_test/
/// (this file excluded).
const List<String> _removedNames = <String>[
  'ostinatoMicroEtudeEnabled',
  'ostinatoFallbackModeEnabled',
  'ostinatoBeforeAfterEnabled',
  'ostinatoAdaptiveTempoEnabled',
];

/// Paths (relative to the root) that must not exist any more. The tempo
/// ladder (lib/app/practice/loop/practice_tempo_ladder.dart) and the display
/// preferences/copy next to before_after.dart are live and stay.
const List<String> _removedPaths = <String>[
  'lib/app/practice/micro_etude',
  'lib/app/practice/fallback',
  'lib/app/practice/display/before_after.dart',
  'lib/app/practice/adaptive',
  'test/micro_etude_binder_test.dart',
  'test/micro_etude_generator_test.dart',
  'test/micro_etude_midi_validator_test.dart',
  'test/micro_etude_musicxml_validator_test.dart',
  'test/micro_etude_writers_test.dart',
  'test/practice_fallback_test.dart',
  'test/practice_accessibility_test.dart',
  'test/before_after_test.dart',
  'test/adaptive_tempo_test.dart',
];

/// Paths that must keep existing (the tempo ladder is what B8 keeps).
const List<String> _keptPaths = <String>[
  'lib/app/practice/loop/practice_tempo_ladder.dart',
  'lib/app/practice/display/practice_display_copy.dart',
  'lib/app/practice/display/practice_display_preferences.dart',
];

Iterable<File> _dartFiles(List<String> dirs) sync* {
  for (final d in dirs) {
    final dir = Directory('$_root/$d');
    if (!dir.existsSync()) continue;
    for (final e in dir.listSync(recursive: true, followLinks: false)) {
      if (e is File &&
          e.path.endsWith('.dart') &&
          !e.path.endsWith('b8_removal_guard_test.dart')) {
        yield e;
      }
    }
  }
}

void main() {
  test('the release policy no longer declares the four P1 flags', () {
    final policy = File(
      '$_root/lib/app/ostinato_release_policy.dart',
    ).readAsStringSync();
    for (final name in _removedNames) {
      expect(policy, isNot(contains(name)), reason: name);
    }
  });

  test('no removed flag is referenced anywhere', () {
    final hits = <String>[];
    for (final f in _dartFiles(['lib', 'test', 'integration_test'])) {
      final src = f.readAsStringSync();
      for (final name in _removedNames) {
        if (src.contains(name)) hits.add('${f.path}: $name');
      }
    }
    expect(hits, isEmpty);
  });

  test('the four skeleton folders and their tests are gone', () {
    final present = <String>[
      for (final p in _removedPaths)
        if (FileSystemEntity.typeSync('$_root/$p') !=
            FileSystemEntityType.notFound)
          p,
    ];
    expect(present, isEmpty);
  });

  test('the live tempo ladder and display preferences are kept', () {
    final missing = <String>[
      for (final p in _keptPaths)
        if (FileSystemEntity.typeSync('$_root/$p') ==
            FileSystemEntityType.notFound)
          p,
    ];
    expect(missing, isEmpty);
  });
}
