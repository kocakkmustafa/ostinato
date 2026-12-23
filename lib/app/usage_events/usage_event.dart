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
/// gone. On the device stay, beside the yes and only as long as it lasts, the
/// day of the first lesson and the note that it is not counted again.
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
  final Set<(String, UsageEvent)> _tried = {};
  Future<void> _last = Future<void>.value();

  /// One after the other. Never throws.
  Future<void> note(UsageMoment moment) {
    final term = consent.term;
    final day = _dayOf(now());
    return _last = _last.then((_) async {
      try {
        await _handle(moment, term, day);
      } on Object {
        // Counting must never raise an error of its own.
      }
    });
  }

  Future<void> _handle(UsageMoment moment, int term, DateTime day) async {
    if (!await _yes(term)) return;
    switch (moment) {
      case UsageMoment.subscriptionStarted:
        await _send(UsageEvent.subscriptionStarted, term);
      case UsageMoment.restored:
        await _send(UsageEvent.restore, term);
      case UsageMoment.lessonDone:
        final owner = consent.owner;
        if (owner == null || (await consent.notes()).firstCounted) return;
        if (await finishedLessons(owner) != 1) return;
        if (await _send(UsageEvent.firstLessonDone, term)) {
          await consent.writeDay(
            day.toIso8601String().substring(0, 10),
            term: term,
          );
        }
      case UsageMoment.progressDeleted:
        // The day was part of it, and what comes next is not a first lesson.
        await consent.writeDay(null, term: term);
      case UsageMoment.appOpened:
        final stored = (await consent.notes()).day;
        if (stored == null) return;
        final first = DateTime.tryParse('${stored}T00:00:00Z');
        final since = first == null ? null : day.difference(first).inDays;
        // One day back: somebody who flew west after midnight.
        if (since != null && since >= -1 && since < 7) return;
        // The seventh day is here or over: the day goes, whether or not the
        // message can be sent, as the text of the choice says.
        await consent.writeDay(null, term: term);
        if (since == 7) await _send(UsageEvent.day7Return, term);
    }
  }

  /// The local calendar day, as UTC so that a day is always 24 hours.
  static DateTime _dayOf(DateTime at) =>
      DateTime.utc(at.year, at.month, at.day);

  /// The very yes that was there when it happened.
  Future<bool> _yes(int term) async =>
      term == consent.term && await consent.granted() && term == consent.term;

  Future<bool> _send(UsageEvent event, int term) async {
    final owner = consent.owner;
    if (owner == null || !_tried.add((owner, event))) return false;
    // Asked again for every event: an age that is unknown or was corrected
    // sends nothing, whatever was allowed when the yes was given.
    if (!await consent.mayGrant()) return false;
    if (!await _yes(term) || term != consent.term) return false;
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
