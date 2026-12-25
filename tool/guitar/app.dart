// O2-079 and O2-096 by hand, without a guitar: started by
// `tool/desk/desk.py guitar`. The normal app with the made-up guitar, the
// welcome done, no server, and one bar of yesterday waiting on the stage (the
// date of an iPhone simulator cannot be changed). The button TRIAL opens any
// guitar or ear lesson without passing the ones before it (O2-143).
// Not part of Ostinato:
// another entry file, and without the made-up guitar (debug only) it is the
// normal start. The start is the production one, as in the tests:
// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:ostinato/app/onboarding_store.dart';
import 'package:ostinato/app/practice/practice_audio_input.dart';
import 'package:ostinato/app/stage/ghost_store.dart';
import 'package:ostinato/main.dart' as production;

import '../closed_account.dart';
import '../course_trial/panel.dart';
import 'lessons.dart';
import 'yesterday.dart';

const guitarReady = 'OSTINATO_GUITAR {"k":"ready"}';

Future<void> main() async {
  if (!kFakeMicEnabled) return production.main();
  WidgetsFlutterBinding.ensureInitialized();
  await const FileOnboardingStore().markComplete();
  await leaveBarOfYesterday(FileGhostStore(), DateTime.now());
  unawaited(production.startOstinato(startAccount: closedAccount));
  await showPanel(
    (stage) => TrialPanel(
      stage,
      lessonsName: 'Guitar and ear lessons',
      lessons: (_) => const OpenLessons(),
    ),
    ready: guitarReady,
  );
}
