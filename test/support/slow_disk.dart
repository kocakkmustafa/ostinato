// OST-174: the stage shows a skeleton until its stores have read their files,
// and on a loaded machine that read takes real time. A test that gives the
// stage a fixed number of `pump` rounds is therefore timing-dependent.
//
// This is the SLOW VARIANT of the stage tests: run them with
// `OST_SLOW_DISK_MS=400 flutter test <file>` and every test store that calls
// [slowDisk] in `load()` takes that much REAL time (the widget tree runs in
// FakeAsync, so the delay is taken in the root zone). Unset (the default) it
// costs nothing. No production code is involved.
import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Real-time delay of every store read; 0 unless `OST_SLOW_DISK_MS` is set.
final Duration slowDiskDelay = Duration(
  milliseconds:
      int.tryParse(Platform.environment['OST_SLOW_DISK_MS'] ?? '') ?? 0,
);

/// Call at the start of a test store's `load()`.
Future<void> slowDisk() => slowDiskDelay == Duration.zero
    ? Future<void>.value()
    : Zone.root.run(() => Future<void>.delayed(slowDiskDelay));

/// Waits, in real time, until [until] is on screen: a condition, not a fixed
/// number of rounds. Bounded (default ~12 s, longer than the stage's own 10 s
/// load bound); past the bound it fails and says what it waited for.
Future<void> waitFor(
  WidgetTester t,
  Finder until, {
  String? what,
  int rounds = 120,
}) async {
  for (var i = 0; i < rounds && until.evaluate().isEmpty; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await t.pump(const Duration(milliseconds: 100));
  }
  expect(
    until,
    findsWidgets,
    reason:
        'expected ${what ?? 'the awaited widget'} within ~${rounds / 10} s of '
        'real time',
  );
}

/// The loaded stage (not its skeleton or error view).
Finder get loadedStage => find.byKey(const Key('stage-headline'));

/// The stage has finished its own load: the stage itself, or one of its two
/// honest end states (read failed / no measured lesson). Not the skeleton.
Finder get stageSettled => find.byWidgetPredicate(
  (w) =>
      w.key is ValueKey<String> &&
      const {
        'stage-headline',
        'stage-load-error',
        'stage-no-lesson',
      }.contains((w.key! as ValueKey<String>).value),
  description: 'a settled stage (headline, load error or no-lesson)',
);

/// After a layer was opened: wait, in real time (bounded), until the "My path"
/// layer has left its loading view (it reads the stores again). Does nothing
/// when that layer is not on screen. Condition, not a fixed number of rounds.
Future<void> settleLayerLoads(WidgetTester t, {int rounds = 120}) async {
  final loading = find.byKey(const Key('stage-path-loading'));
  for (var i = 0; i < rounds && loading.evaluate().isNotEmpty; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await t.pump(const Duration(milliseconds: 100));
  }
  expect(
    loading,
    findsNothing,
    reason:
        'expected the "My path" layer to finish loading within '
        '~${rounds / 10} s of real time',
  );
}

/// After `pumpWidget`: if a stage is on screen, wait (real time, bounded) for
/// it to leave its skeleton. Does nothing for other screens.
Future<void> settleStageLoad(WidgetTester t) async {
  if (find.byKey(const Key('stage-home')).evaluate().isEmpty) return;
  await waitFor(t, stageSettled, what: 'the stage to finish loading');
}
