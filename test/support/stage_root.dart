// O2-072: the stage is the root of the app, so a test that needs the library,
// Settings or an old lesson walks there through the stage's own buttons.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/screens/library_screen.dart';
import 'package:ostinato/app/screens/settings_screen.dart';
import 'package:ostinato/app/stage/stage_home_screen.dart';

import 'slow_disk.dart';

const appFolderChannel = MethodChannel('plugins.flutter.io/path_provider');

/// Gives the app's own file stores an empty folder for this one test.
Directory useTemporaryAppFolder() {
  final dir = Directory.systemTemp.createTempSync('ostinato_app_folder_');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(appFolderChannel, (_) async => dir.path);
  addTearDown(() {
    messenger.setMockMethodCallHandler(appFolderChannel, null);
    dir.deleteSync(recursive: true);
  });
  return dir;
}

/// Waits (real IO, bounded) for the root stage to appear and leave its loading
/// state, then lets one route transition finish. Never `pumpAndSettle`: the
/// loading state animates until the stores have answered.
Future<void> settleStageRoot(WidgetTester t) async {
  await waitFor(t, find.byKey(const Key('stage-home')), what: 'the stage');
  await settleStageLoad(t);
  await t.pump(const Duration(milliseconds: 400));
}

/// "Skip" on the first-three-minutes page that follows the welcome of a first
/// launch (O2-074).
Future<void> skipFirstMinutes(WidgetTester t) async {
  final skip = find.byKey(const Key('fm-skip'));
  await waitFor(t, skip, what: 'the first three minutes');
  await t.pump(const Duration(milliseconds: 400));
  await _tap(t, skip);
}

/// Takes the stage off the screen and lets the deadline of a read it had
/// started (for an account that is gone, or on the way back) run out.
Future<void> dropStage(WidgetTester t) async {
  await t.pumpWidget(const SizedBox());
  await t.pump(stageLoadTimeout);
}

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pump();
  await t.tap(f);
  await t.pump();
  await t.pump(const Duration(milliseconds: 500));
}

/// "Another practice" -> "Open the library", as the learner does it.
Future<void> openLibraryFromStage(WidgetTester t) async {
  await _tap(t, find.byKey(const Key('stage-handle-other')));
  await _tap(t, find.byKey(const Key('stage-library-entry')));
  expect(find.byType(LibraryScreen), findsOneWidget);
}

/// "Setup" -> "Settings", as the learner does it.
Future<void> openSettingsFromStage(WidgetTester t) async {
  await _tap(t, find.byKey(const Key('stage-handle-setup')));
  await _tap(t, find.byKey(const Key('stage-device-settings')));
  expect(find.byType(SettingsScreen), findsOneWidget);
}
