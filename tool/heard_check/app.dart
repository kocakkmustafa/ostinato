// O2-070 on a device without a hand and without a guitar: started by
// `tool/desk/desk.py heard`. Not part of Ostinato: another entry file, and
// without the made-up microphone (debug only) it is the normal start.
// Nothing is stored or sent. The start is the production one with a closed
// address, as in the tests:
// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:ostinato/app/onboarding_store.dart';
import 'package:ostinato/app/practice/practice_audio_input.dart';
import 'package:ostinato/main.dart' as production;

import '../closed_account.dart';
import '../navigator.dart';
import 'run.dart';

Future<void> main() async {
  if (!kFakeMicEnabled) return production.main();
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await const FileOnboardingStore().markComplete();
    unawaited(production.startOstinato(startAccount: closedAccount));
    await const HeardCheck(
      wait: Future<void>.delayed,
      log: debugPrintSynchronously,
    ).run(await appNavigator());
  } on Object catch (e) {
    debugPrintSynchronously(
      '$heardTag ${jsonEncode({'k': 'failed', 'error': '$e'})}',
    );
  }
}
