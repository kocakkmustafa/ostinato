// O2-168: the practised lesson of `decide.py` and the trial of the new way of
// judging, started by `tool/desk/desk.py judge`. Not part of Ostinato: another
// entry file, and without one of the two defines it is the normal start.
// A debug build with the made-up microphone; nothing is stored or sent.
// The start is the production one with a closed address, as in the tests:
// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:ostinato/app/onboarding_store.dart';
import 'package:ostinato/app/practice/loop/judge_compare.dart';
import 'package:ostinato/app/practice/loop/rust_first_judge.dart';
import 'package:ostinato/app/practice/practice_audio_input.dart';
import 'package:ostinato/main.dart' as production;

import '../closed_account.dart';
import '../navigator.dart';
import 'lesson_run.dart';

Future<void> main() async {
  if (!kJudgeCompare && !kRustJudgeTrial) return production.main();
  WidgetsFlutterBinding.ensureInitialized();
  try {
    if (!kFakeMicEnabled) throw StateError('no made-up microphone');
    await const FileOnboardingStore().markComplete();
    unawaited(production.startOstinato(startAccount: closedAccount));
    await const JudgeLesson(
      wait: Future<void>.delayed,
      log: debugPrintSynchronously,
    ).run(
      await appNavigator(),
      fallbacks: kJudgeCompare ? null : () => rustFirstFallbacks,
    );
  } on Object catch (e) {
    debugPrintSynchronously(
      '$lessonTag ${jsonEncode({'k': 'failed', 'error': '$e'})}',
    );
  }
}
