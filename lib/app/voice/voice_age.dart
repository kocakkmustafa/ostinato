import 'package:motion_account/motion_account.dart' show MotionAgeBand;

import '../account_connection.dart';
import '../crash_report/crash_report_restriction.dart';

/// R5: what the app already knows. True: an adult; false: younger, or a device
/// that is restricted; null: nothing is known, so the one question is asked.
/// The account knows bands only, and its adult band starts at 18.
Future<bool?> voiceAccountAdult(
  AccountConnection? account, {
  DateTime? now,
  Future<bool> Function() restricted = deviceIsRestricted,
}) async {
  if (await restricted()) return false;
  final read = account?.ageStatus;
  if (read == null) return null;
  try {
    final band = (await read()).bandOn(now ?? DateTime.now());
    return band == null ? null : band == MotionAgeBand.adult;
  } on Object {
    // Offline or signed out: the kept answer counts, else the question.
    return null;
  }
}
