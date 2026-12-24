// O2-113: the app that measures opening, course list and practice drawing. Not
// part of Ostinato: another entry file, and without the define it is the
// normal start and measures nothing:
//   flutter build apk --profile --dart-define=OSTINATO_SPEED_CHECK=true
//     -t tool/speed_check/app.dart
// run.py starts it 24 times and counts the starts with it. It asks no server
// (closed address), opens no microphone, and its lines go to the device log.
// The start is the production one with a closed address, as in the tests:
// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:motion_account/motion_account.dart';
import 'package:ostinato/app/account_connection.dart';
import 'package:ostinato/app/motion_account_bootstrap.dart';
import 'package:ostinato/app/onboarding_store.dart';
import 'package:ostinato/main.dart' as production;
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show LocalStorage;

import 'scenes.dart';

const bool kSpeedCheck =
    !kReleaseMode && bool.fromEnvironment('OSTINATO_SPEED_CHECK');

/// Starts 1 and 2 warm up, 3 to 22 count, 23 runs the scenes of one process.
const _warmups = 2;
const _counted = 20;

Future<void> main() async {
  if (!kSpeedCheck) return production.main();
  WidgetsFlutterBinding.ensureInitialized();
  final dir = await getApplicationSupportDirectory();
  final counter = File('${dir.path}/speed-check-starts');
  final start = await counter.exists()
      ? int.parse(await counter.readAsString())
      : 0;
  await counter.writeAsString('${start + 1}', flush: true);
  // Start 0 is the first start of a guest who finished the welcome.
  if (start == 0) await const FileOnboardingStore().markComplete();
  unawaited(production.startOstinato(startAccount: _closedAccount));
  await _measure(start);
}

Future<void> _log(Map<String, Object?> record) async {
  for (final line in speedLines(record)) {
    debugPrintSynchronously(line);
    // The device log drops lines of an app that writes too fast.
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

Future<void> _measure(int start) async {
  final scenes = SpeedScenes(wait: Future<void>.delayed, log: _log);
  try {
    await scenes.stageShown();
    await WidgetsBinding.instance.endOfFrame;
    // run.py takes the time of this line from the device log.
    debugPrintSynchronously('$speedTag {"k":"stage","start":$start}');
    await _log({
      'k': 'device',
      'build': kProfileMode ? 'profile' : 'debug',
      'os': Platform.operatingSystem,
    });
    await Future<void>.delayed(const Duration(seconds: 2));
    if (start > _warmups && start <= _warmups + _counted) {
      await scenes.listFirst(run: start, warmup: false);
    } else if (start > _warmups + _counted) {
      await scenes.listAgain();
      await scenes.scroll();
      await scenes.practice();
    }
    await _log({'k': 'end', 'start': start});
  } on Object catch (e) {
    final text = '$e';
    // One line, not parts: run.py reads the reason from it.
    await _log({
      'k': 'failed',
      'start': start,
      'error': text.length > 300 ? text.substring(0, 300) : text,
    });
  }
}

/// The production account start with a closed local address: no server is
/// asked, no real key is in this app.
Future<(MotionAccountRuntime, AccountConnection)> _closedAccount() async {
  final supportRoot = await getApplicationSupportDirectory();
  return initializeMotionAccount(
    supportDirectory: supportRoot,
    startRuntime:
        ({
          required onDeletedAccount,
          required localAccountIds,
          required membershipCache,
        }) => startMotionRuntime(
          supportRoot: supportRoot,
          onDeletedAccount: onDeletedAccount,
          localAccountIds: localAccountIds,
          membershipCache: membershipCache,
          initialize: _closedServer,
        ),
  );
}

Future<MotionAccountRuntime> _closedServer({
  required String url,
  required String publishableKey,
  required MotionApp app,
  required String emailRedirectTo,
  required Future<void> Function(String userId) onDeletedAccount,
  required Future<Iterable<String>> Function() localAccountIds,
  MotionMembershipCache? membershipCache,
  LocalStorage? sessionStorage,
}) => MotionAccountRuntime.initialize(
  url: 'http://127.0.0.1:9',
  publishableKey: 'speed-check-placeholder',
  app: app,
  emailRedirectTo: emailRedirectTo,
  onDeletedAccount: onDeletedAccount,
  localAccountIds: localAccountIds,
  membershipCache: membershipCache,
  sessionStorage: sessionStorage,
);
