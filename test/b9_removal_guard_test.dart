// OST-070 (decision B9): the "maybe later" flags and the code only they kept
// alive are removed, not parked. This guard fails while any of them is back.
//
// Source-level on purpose: a removed flag leaves no runtime trace. The root
// can be moved with B9_GUARD_ROOT (used once to show the guard red on the
// tree before the removal).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

final String _root = Platform.environment['B9_GUARD_ROOT'] ?? '.';

/// Identifiers that must not appear anywhere in lib/, test/, integration_test/
/// (this file excluded).
const List<String> _removedNames = <String>[
  // MotionPlus (PR 1)
  'ostinatoMotionPlusOffered',
  // EngineeringNotes (PR 1)
  'ostinatoEngineeringNotesVisible',
  'showEngineeringNotes',
  // UxPrototype (PR 2)
  'ostinatoUxPrototypeOpen',
  'uxPrototypeOpen',
  // LegacyWritten (PR 2)
  'ostinatoLegacyWrittenCoursesVisible',
  'GuitarJourneyScreen',
  'GuitarJourneyCourse',
  'guitarCourseBundle',
  'StudyReviewPage',
  'RecallLessonPage',
  'FeedbackAvailability',
];

/// Paths (relative to the root) that must not exist any more.
const List<String> _removedPaths = <String>[
  'lib/app/ux_prototype',
  'test/ux_prototype_test.dart',
  'lib/app/screens/guitar_journey_screen.dart',
  'lib/app/screens/piano_beginner_screen.dart',
  'lib/app/screens/ukulele_beginner_screen.dart',
  'lib/app/screens/bass_beginner_screen.dart',
  'lib/app/screens/vocal_beginner_screen.dart',
  'lib/app/screens/feedback_availability.dart',
  'lib/app/study_review.dart',
  'lib/app/study_review_content.dart',
];

Iterable<File> _dartFiles(List<String> dirs) sync* {
  for (final d in dirs) {
    final dir = Directory('$_root/$d');
    if (!dir.existsSync()) continue;
    for (final e in dir.listSync(recursive: true, followLinks: false)) {
      if (e is File &&
          e.path.endsWith('.dart') &&
          !e.path.endsWith('b9_removal_guard_test.dart')) {
        yield e;
      }
    }
  }
}

void main() {
  test('the release policy no longer declares the removed flags', () {
    final policy = File(
      '$_root/lib/app/ostinato_release_policy.dart',
    ).readAsStringSync();
    for (final name in _removedNames) {
      expect(policy, isNot(contains(name)), reason: name);
    }
  });

  test('no removed flag or parameter is referenced anywhere', () {
    final hits = <String>[];
    for (final f in _dartFiles(['lib', 'test', 'integration_test'])) {
      final src = f.readAsStringSync();
      for (final name in _removedNames) {
        if (src.contains(name)) hits.add('${f.path}: $name');
      }
    }
    expect(hits, isEmpty);
  });

  test('the removed screens and prototype folders are gone', () {
    final present = <String>[
      for (final p in _removedPaths)
        if (FileSystemEntity.typeSync('$_root/$p') !=
            FileSystemEntityType.notFound)
          p,
    ];
    expect(present, isEmpty);
  });
}
