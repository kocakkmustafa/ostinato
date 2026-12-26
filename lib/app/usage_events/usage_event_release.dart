import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:motion_account/motion_account.dart';

import '../crash_report/account_crash_report_consent.dart';
import '../crash_report/crash_report.dart';
import '../crash_report/crash_report_release.dart';
import '../ostinato_release_policy.dart';
import '../parental_consent/age_rules.dart';
import '../practice/loop/practice_progress_store.dart';
import '../recommended_update.dart' show ostinatoAppVersion;
import 'usage_event.dart';
import 'usage_moment.dart';

/// Lessons this account has finished on this device: passed by measurement, or
/// with a check of their own. A lesson that has both counts twice: it was
/// finished before, so it is not the first one now. A file of a newer app
/// cannot be counted: throws.
/// Somebody who starts again on another phone looks new until syncing has
/// brought the progress.
Future<int> finishedLessonsOf(String userId, {Directory? directory}) async {
  final root = directory == null ? null : () async => directory;
  final records = await V1PracticeProgressStore(
    accountUserId: userId,
    directoryProvider: root,
  ).loadForExport();
  final checks = await V1LessonCheckStore(
    accountUserId: userId,
    directoryProvider: root,
  ).loadForExport();
  return records.values.where((r) => r.passed).length + checks.length;
}

/// Starts the usage events (O2-131) and gives back the choice for the settings
/// page. Null, and nothing is started, while they are closed or without a safe
/// address.
AccountCrashReportConsent? startUsageEvents({
  bool available = ostinatoUsageEventsAvailable,
  String url = const String.fromEnvironment('MOTION_SUPABASE_URL'),
  String publishableKey = const String.fromEnvironment(
    'MOTION_SUPABASE_PUBLISHABLE_KEY',
  ),
  required ValueListenable<String?> userId,
  required ValueListenable<MotionIdentityPhase> phase,
  required String? Function() sessionUserId,
  required Future<MotionAgeStatus> Function() ageStatus,
  @visibleForTesting CrashReportSender? sender,
  @visibleForTesting Directory? directory,
  @visibleForTesting DateTime Function() today = ageToday,
  @visibleForTesting DateTime Function() now = DateTime.now,

  /// Gets the end of the work on every moment that is noticed.
  @visibleForTesting void Function(Future<void> done)? handling,
}) {
  final endpoint = available ? observationEndpoint(url, publishableKey) : null;
  if (endpoint == null) return null;
  final consent = AccountCrashReportConsent(
    directory: directory,
    today: today,
    fileName: UsageEventReporter.consentFileName,
  );
  consent.follow(
    userId: userId,
    phase: phase,
    sessionUserId: sessionUserId,
    ageStatus: ageStatus,
  );
  final reporter = UsageEventReporter(
    consent: consent,
    finishedLessons: (id) => finishedLessonsOf(id, directory: directory),
    // Switching off or signing out also stops a message on its way.
    sender: sender ?? FunctionCrashReportSender(stop: () => consent.ended),
    endpoint: endpoint,
    apiKey: publishableKey,
    appVersion: ostinatoAppVersion,
    platform: defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android',
    deviceToken: newCrashDeviceToken(),
    now: now,
  );
  usageListener = (moment) {
    final done = reporter.note(moment);
    unawaited(done);
    handling?.call(done);
  };
  // Lives as long as the app.
  AppLifecycleListener(onResume: () => noteUsage(UsageMoment.appOpened));
  noteUsage(UsageMoment.appOpened);
  return consent;
}
