import 'dart:math' as math;

import 'voice_rules.dart';
import 'voice_state.dart';

/// What stands between a person and a sung task (O2-155, rows 2 to 5).
enum VoiceGateStep {
  /// The last sung task has no answer to "How did that feel?" yet.
  askFeeling,

  /// R5: the one question "Are you 18 or older?".
  askAge,
  underAge,

  /// The stop of R1: closed until [VoiceGate.until].
  closed,

  /// The full first-time text; [VoiceGate.doctorList] adds the list.
  intro,

  /// "Is your voice easy today, and do you feel well?"
  askDay,

  /// R3: the silent minutes after a block, or the end of the day or week.
  blockRest,
  dayDone,
  weekDone,

  /// Question 3: the stop signals come before the first hum.
  stopSignalsFirst,

  /// Question 13: a given note needs the person's own pitch first.
  needsPitch,

  /// Question 15: module 15 needs a saved range that is not too old, and a
  /// day without edge work in between.
  needsRange,
  edgeTomorrow,
  open,
}

final class VoiceGate {
  const VoiceGate(this.step, {this.until, this.left, this.doctorList = false});

  final VoiceGateStep step;
  final DateTime? until;

  /// Singing time left, when [step] is open.
  final Duration? left;
  final bool doctorList;
}

/// R5, the age rule of every sung task, in the voice course and in the ear
/// course: true, 18 or over; false, younger; null, not answered. A known
/// younger age is never overruled by a tap.
bool? singingAdult(VoiceState s, {required bool? accountAdult}) =>
    accountAdult ?? (s.younger ? false : s.adult);

/// The only way to a sung task. [accountAdult]: the account says 18 or over;
/// false: it says younger; null: it does not know, and the question counts.
/// Everything that is unknown keeps the task closed.
VoiceGate voiceGate(
  VoiceState s,
  VoiceTaskRules task,
  DateTime now, {
  required bool? accountAdult,
  required bool stopSignalsPassed,
}) {
  if (!task.voiced) return const VoiceGate(VoiceGateStep.open);
  final adult = singingAdult(s, accountAdult: accountAdult);
  if (adult == null) return const VoiceGate(VoiceGateStep.askAge);
  if (!adult) return const VoiceGate(VoiceGateStep.underAge);
  if (s.runningSince != null) return const VoiceGate(VoiceGateStep.askFeeling);

  final closed = s.openAgainAt;
  if (closed != null && closed.isAfter(now)) {
    // A clock that was set back must not close singing for weeks.
    final longest = now.add(kVoiceStopAfterSign);
    return VoiceGate(
      VoiceGateStep.closed,
      until: closed.isAfter(longest) ? longest : closed,
    );
  }

  final last = s.lastSungAt, read = s.introReadAt;
  // Reading it again counts too, or it would never go away.
  final latest = read != null && (last == null || read.isAfter(last))
      ? read
      : last;
  if ((s.introVersion ?? 0) < kVoiceIntroVersion ||
      (latest != null && now.difference(latest) > kVoiceIntroRepeat)) {
    return VoiceGate(VoiceGateStep.intro, doctorList: s.introVersion == null);
  }

  final today = voiceDay(now);
  if (s.easyOn != today) return const VoiceGate(VoiceGateStep.askDay);

  final local = now.toLocal();
  final tomorrow = DateTime(local.year, local.month, local.day + 1);
  final sung = s.secondsByDay[today] ?? 0;
  if (sung >= kVoiceDay.inSeconds) {
    return VoiceGate(VoiceGateStep.dayDone, until: tomorrow);
  }
  var daysBefore = 0;
  for (var i = 1; i < 7; i++) {
    final day = voiceDay(DateTime(local.year, local.month, local.day - i));
    if ((s.secondsByDay[day] ?? 0) > 0) daysBefore++;
  }
  if (daysBefore >= kVoiceDaysPerWeek) {
    return VoiceGate(VoiceGateStep.weekDone, until: tomorrow);
  }
  final rested = last == null || now.difference(last).abs() >= kVoiceBlockRest;
  final block = rested ? 0 : s.blockSeconds;
  if (block >= kVoiceBlock.inSeconds) {
    return VoiceGate(
      VoiceGateStep.blockRest,
      until: last!.add(kVoiceBlockRest),
    );
  }

  final id = task.lessonId;
  if (id == kVoiceFirstHum && !stopSignalsPassed) {
    return const VoiceGate(VoiceGateStep.stopSignalsFirst);
  }
  if (id == kVoiceMeasureFirst && s.speakingPitch == null) {
    return const VoiceGate(VoiceGateStep.needsPitch);
  }
  if (task.isRangeWork) {
    final at = s.rangeSince;
    final old = at == null || now.difference(at) > kVoiceRangeFresh;
    if (old && !(s.hasRange && task.isMeasuring)) {
      return const VoiceGate(VoiceGateStep.needsRange);
    }
    final yesterday = voiceDay(
      DateTime(local.year, local.month, local.day - 1),
    );
    if (s.rangeEndedOn == today) {
      return VoiceGate(
        VoiceGateStep.edgeTomorrow,
        until: task.isEdgeWork && s.edgeOn == today
            ? DateTime(local.year, local.month, local.day + 2)
            : tomorrow,
      );
    }
    // The lesson of today may go on today; another one, or tomorrow, not.
    final another = s.edgeOn == today && s.edgeLesson != id;
    if (task.isEdgeWork && (another || s.edgeOn == yesterday)) {
      return VoiceGate(
        VoiceGateStep.edgeTomorrow,
        until: s.edgeOn == yesterday
            ? tomorrow
            : DateTime(local.year, local.month, local.day + 2),
      );
    }
  }
  return VoiceGate(
    VoiceGateStep.open,
    left: Duration(
      seconds: math.min(
        kVoiceBlock.inSeconds - block,
        kVoiceDay.inSeconds - sung,
      ),
    ),
  );
}
