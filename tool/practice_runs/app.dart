// O2-067, O2-065: practices of 60 s with the real microphone and click, and a
// practice the app is taken away from; started by `tool/desk/desk.py runs`.
// With OSTINATO_FAKE_MIC=1 the microphone is made up, and the log says so.
// Not part of Ostinato: another entry file, a debug build only.
// The start is the production one with a closed address, as in the tests:
// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:ostinato/app/onboarding_store.dart';
import 'package:ostinato/main.dart' as production;

import '../closed_account.dart';
import '../navigator.dart';
import 'runs.dart';

Future<void> main() async {
  if (!kDebugMode) return production.main();
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await const FileOnboardingStore().markComplete();
    unawaited(production.startOstinato(startAccount: closedAccount));
    await const PracticeRuns(
      wait: Future<void>.delayed,
      log: debugPrintSynchronously,
    ).run(await appNavigator());
  } on Object catch (e) {
    debugPrintSynchronously(
      '$runsTag ${jsonEncode({'k': 'failed', 'error': '$e'})}',
    );
  }
}
