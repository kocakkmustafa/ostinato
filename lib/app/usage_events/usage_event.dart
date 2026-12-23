import 'dart:convert';

import '../crash_report/account_crash_report_consent.dart';
import '../crash_report/crash_report.dart';
import 'usage_moment.dart';

/// The four events the server takes (Core `_shared/motion_observation.ts`,
/// `COUNTER_NAMES`) and the legal paper names. There is no fifth.
enum UsageEvent {
  firstLessonDone('first_lesson_done'),

  /// The app is opened on the seventh day after [firstLessonDone] was sent, so
  /// the two numbers are about the same people.
  day7Return('day7_return'),
  subscriptionStarted('subscription_started'),
  restore('restore');

  const UsageEvent(this.wire);
  final String wire;
}

/// Sends one of four events, once, when the signed-in adult has said yes
/// (O2-131). What leaves the device is in [_send] and nothing else. Nothing is
/// queued or repeated: an event without a yes, or one that cannot be sent, is
/// gone. On the device stays, beside the yes and only as long as it lasts, the
/// day of the first lesson.
final class UsageEventReporter {
  UsageEventReporter({
    required this.consent,
    required this.finishedLessons,
    required this.sender,
    required this.endpoint,
    required this.appVersion,
    required this.platform,
    required this.deviceToken,
    this.apiKey = '',
    this.now = DateTime.now,
  });

  static const permission = 'adult_usage_v1';
  static const consentFileName = 'ostinato.usage_events.v1.json';

  final AccountCrashReportConsent consent;

  /// How many lessons this account has finished on this device.
  final Future<int> Function(String userId) finishedLessons;
  final CrashReportSender sender;
  final Uri endpoint;
  final String appVersion;
  final String platform;

  /// Random, new at every start, never stored, and not the one of the crash
  /// reports. The server counts events per day with it.
  final String deviceToken;
  final String apiKey;
  final DateTime Function() now;

  /// Each event at most once per account and start of the app.
  final Set<(int, UsageEvent)> _tried = {};
  Future<void> _last = Future<void>.value();

  /// One after the other. Never throws.
  Future<void> note(UsageMoment moment) {
    final change = consent.change;
    final day = _dayOf(now());
    return _last = _last.then((_) async {
      try {
        await _handle(moment, change, day);
      } on Object {
        // Counting must never raise an error of its own.
      }
    });
  }

  Future<void> _handle(UsageMoment moment, int change, DateTime day) async {
    if (!await _yes(change)) return;
    switch (moment) {
      case UsageMoment.subscriptionStarted:
        await _send(UsageEvent.subscriptionStarted, change);
      case UsageMoment.restored:
        await _send(UsageEvent.restore, change);
      case UsageMoment.lessonDone:
        final owner = consent.owner;
        if (owner == null || await finishedLessons(owner) != 1) return;
        if (await _send(UsageEvent.firstLessonDone, change)) {
          await consent.writeDay(day.toIso8601String().substring(0, 10));
        }
      case UsageMoment.appOpened:
        final stored = await consent.day();
        if (stored == null) return;
        final first = DateTime.tryParse('${stored}T00:00:00Z');
        final since = first == null ? -1 : day.difference(first).inDays;
        if (since >= 0 && since < 7) return;
        if (since == 7 && !await _send(UsageEvent.day7Return, change)) return;
        // Sent, or the seventh day has passed: the day is needed no more.
        await consent.writeDay(null);
    }
  }

  /// The local calendar day, as UTC so that a day is always 24 hours.
  static DateTime _dayOf(DateTime at) =>
      DateTime.utc(at.year, at.month, at.day);

  /// The yes of the account that was here when it happened.
  Future<bool> _yes(int change) async =>
      change == consent.change &&
      await consent.granted() &&
      change == consent.change;

  Future<bool> _send(UsageEvent event, int change) async {
    if (!_tried.add((change, event))) return false;
    // Asked again for every event: an age that is unknown or was corrected
    // sends nothing, whatever was allowed when the yes was given.
    if (!await consent.mayGrant()) return false;
    if (!await _yes(change)) return false;
    await sender.send(
      endpoint,
      {
        'content-type': 'application/json',
        if (apiKey.isNotEmpty) 'apikey': apiKey,
      },
      jsonEncode({
        'deviceToken': deviceToken,
        'appId': 'ostinato',
        'appVersion': appVersion,
        'platform': platform,
        'kind': 'counter',
        'permission': permission,
        'counterName': event.wire,
      }),
    );
    return true;
  }
}
