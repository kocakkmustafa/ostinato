// O2-091: the old, never connected progress sync and its unused design (K16,
// replaced by O2-086 and O2-088) are removed, not parked. This
// guard fails while one of its files is back. By file name on purpose: the new
// sync may add its own files to `lib/app/sync/`.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const List<String> _removedPaths = <String>[
  'lib/app/sync/lesson_progress_sync.dart',
  'lib/app/sync/progress_sync_adapter.dart',
  'lib/app/sync/progress_sync_engine.dart',
  'lib/app/guitar_journey_progress.dart',
  'docs/sync/K16-ilerleme-senkronu.md',
  'supabase/proposals/K16_ostinato_lesson_progress.sql',
];

void main() {
  test('the old progress sync files stay removed', () {
    final present = <String>[
      for (final path in _removedPaths)
        if (File(path).existsSync()) path,
    ];
    expect(present, isEmpty);
  });
}
