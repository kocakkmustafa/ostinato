// O2-155, O2-162, O2-164: Ostinato with a direct way into every voice lesson and
// into the closed piano course, for the desk. Not part of Ostinato: another entry file, and without
// the define it is the normal start:
//   python3 tool/desk/desk.py trial ...
// For the users the piano stays closed: `lib/main.dart` knows nothing of this
// file, its lessons are not in the package, and a release build cannot turn
// the define on (`test/course_trial_test.dart`).
// The start is the production one with a closed address, as in the tests:
// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/onboarding_store.dart';
import 'package:ostinato/app/trial_build.dart';
import 'package:ostinato/main.dart' as production;

import '../closed_account.dart';
import 'panel.dart';

Future<void> main() async {
  if (!ostinatoTrialBuild) return production.main();
  WidgetsFlutterBinding.ensureInitialized();
  AppTranslationsDelegate.trialCourseCatalogs = const {'pno'};
  // The welcome is looked at in the normal build.
  await const FileOnboardingStore().markComplete();
  unawaited(production.startOstinato(startAccount: closedAccount));
  await showTrialPanel();
}
