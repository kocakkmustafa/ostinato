import 'voice_rules.dart';

/// Question 10: the answers to "How did that feel?".
enum VoiceFeeling { easy, oneNote, tight, tired, sign }

/// What the device keeps about singing (O2-155). It holds NO reason for a stop
/// and no answer about pain, illness or hoarseness: only when sung tasks open
/// again. Nothing here is sent anywhere.
final class VoiceState {
  const VoiceState({
    this.introVersion,
    this.adult,
    this.openAgainAt,
    this.easyOn,
    this.runningSince,
    this.runningStrict = false,
    this.lastSungAt,
    this.blockSeconds = 0,
    this.secondsByDay = const {},
    this.leftOutOn,
    this.leftOut = const {},
    this.temporaryDo,
    this.speakingPitch,
    this.low,
    this.high,
    this.lowOn,
    this.highOn,
    this.widenedAt,
    this.edgeOn,
    this.edgeLesson,
    this.slidesOn,
    this.slides = 0,
    this.damaged = false,
  });

  /// The first-time text that was read; it includes the "ask a doctor first"
  /// list, about which nothing else is kept.
  final int? introVersion;

  /// The one yes/no question of R5; null = not asked.
  final bool? adult;
  final DateTime? openAgainAt;

  /// The day whose question was answered with yes.
  final String? easyOn;

  /// A sung task that started and has no answer to "How did that feel?" yet.
  final DateTime? runningSince;

  /// In that task the first tight throat ends the day.
  final bool runningStrict;
  final DateTime? lastSungAt;
  final int blockSeconds;

  /// Sung seconds of the last days.
  final Map<String, int> secondsByDay;
  final String? leftOutOn;
  final Set<int> leftOut;

  /// MIDI notes: the person's own pitches, never a voice type.
  final int? temporaryDo, speakingPitch, low, high;
  final DateTime? widenedAt;
  final String? lowOn, highOn, edgeOn, edgeLesson, slidesOn;
  final int slides;

  /// Read from a file that could not be understood; never stored.
  final bool damaged;

  bool get hasRange => low != null && high != null;

  /// The day of the older of the two limits; null without a range.
  DateTime? get rangeSince {
    final a = lowOn, b = highOn;
    if (!hasRange || a == null || b == null) return null;
    return DateTime.parse(a.compareTo(b) < 0 ? a : b);
  }

  VoiceState copyWith({
    int? introVersion,
    bool? adult,
    DateTime? openAgainAt,
    String? easyOn,
    DateTime? Function()? runningSince,
    bool? runningStrict,
    DateTime? lastSungAt,
    int? blockSeconds,
    Map<String, int>? secondsByDay,
    String? leftOutOn,
    Set<int>? leftOut,
    int? temporaryDo,
    int? speakingPitch,
    int? low,
    int? high,
    String? lowOn,
    String? highOn,
    DateTime? widenedAt,
    String? edgeOn,
    String? edgeLesson,
    String? slidesOn,
    int? slides,
  }) => VoiceState(
    introVersion: introVersion ?? this.introVersion,
    adult: adult ?? this.adult,
    openAgainAt: openAgainAt ?? this.openAgainAt,
    easyOn: easyOn ?? this.easyOn,
    runningSince: runningSince == null ? this.runningSince : runningSince(),
    runningStrict: runningStrict ?? this.runningStrict,
    lastSungAt: lastSungAt ?? this.lastSungAt,
    blockSeconds: blockSeconds ?? this.blockSeconds,
    secondsByDay: secondsByDay ?? this.secondsByDay,
    leftOutOn: leftOutOn ?? this.leftOutOn,
    leftOut: leftOut ?? this.leftOut,
    temporaryDo: temporaryDo ?? this.temporaryDo,
    speakingPitch: speakingPitch ?? this.speakingPitch,
    low: low ?? this.low,
    high: high ?? this.high,
    lowOn: lowOn ?? this.lowOn,
    highOn: highOn ?? this.highOn,
    widenedAt: widenedAt ?? this.widenedAt,
    edgeOn: edgeOn ?? this.edgeOn,
    edgeLesson: edgeLesson ?? this.edgeLesson,
    slidesOn: slidesOn ?? this.slidesOn,
    slides: slides ?? this.slides,
  );

  // Events ------------------------------------------------------------------

  /// A stop never gets shorter: the later of the two times holds.
  VoiceState closedUntil(DateTime until) {
    final old = openAgainAt;
    return copyWith(
      openAgainAt: old != null && old.isAfter(until) ? old : until,
    );
  }

  /// The day question. No, or not sure: no singing today.
  VoiceState answeredDay(DateTime now, {required bool easy}) => easy
      ? copyWith(easyOn: voiceDay(now))
      : closedUntil(voiceStopForToday(now));

  VoiceState started(DateTime now, VoiceTaskRules task) => copyWith(
    runningSince: () => now,
    runningStrict: task.tightEndsDay,
    edgeOn: task.isEdgeWork ? voiceDay(now) : null,
    edgeLesson: task.isEdgeWork ? task.lessonId : null,
  );

  /// The clock runs from the start to the end of a sung task. A task that was
  /// cut (the app was closed) counts as at most one block.
  VoiceState stopped(DateTime now) {
    final since = runningSince;
    final counted = lastSungAt;
    if (since == null || (counted != null && counted.isAfter(since))) {
      return this;
    }
    final ran = now.difference(since).inSeconds;
    final seconds = ran.clamp(0, kVoiceBlock.inSeconds);
    final day = voiceDay(since);
    final last = lastSungAt;
    final rested = last == null || since.difference(last) >= kVoiceBlockRest;
    final kept = voiceDay(since.subtract(const Duration(days: 7)));
    return copyWith(
      lastSungAt: since.add(Duration(seconds: seconds)),
      blockSeconds: (rested ? 0 : blockSeconds) + seconds,
      secondsByDay: {
        for (final e in secondsByDay.entries)
          if (e.key.compareTo(kept) > 0) e.key: e.value,
        day: (secondsByDay[day] ?? 0) + seconds,
      },
    );
  }

  /// Question 10 and R1. [note] is the one note that was not easy.
  VoiceState felt(VoiceFeeling feeling, DateTime now, {int? note}) {
    final next = copyWith(runningSince: () => null);
    switch (feeling) {
      case VoiceFeeling.easy:
        return next;
      case VoiceFeeling.oneNote:
        final day = voiceDay(now);
        return next.copyWith(
          leftOutOn: day,
          leftOut: {if (leftOutOn == day) ...leftOut, ?note},
        );
      case VoiceFeeling.tight:
        // A pause that ended today was a tight throat; this is the second one.
        final before = openAgainAt;
        final second = before != null && voiceDay(before) == voiceDay(now);
        return next.closedUntil(
          runningStrict || second
              ? voiceStopForToday(now)
              : now.add(kVoiceTightRest),
        );
      case VoiceFeeling.tired:
        return next.closedUntil(voiceStopForToday(now));
      case VoiceFeeling.sign:
        return next.closedUntil(now.add(kVoiceStopAfterSign));
    }
  }

  Set<int> leftOutToday(DateTime now) =>
      leftOutOn == voiceDay(now) ? leftOut : const {};

  int slidesToday(DateTime now) => slidesOn == voiceDay(now) ? slides : 0;

  VoiceState slid(DateTime now) =>
      copyWith(slidesOn: voiceDay(now), slides: slidesToday(now) + 1);

  /// What a reset must keep: the stop, the unanswered question and the clock of
  /// today. Null when nothing of that is left.
  VoiceState? limitsOnly(DateTime now) {
    final today = voiceDay(now);
    final until = openAgainAt;
    final stop = until != null && voiceDay(until).compareTo(today) >= 0;
    final sung = secondsByDay[today] ?? 0;
    if (!stop && sung == 0 && runningSince == null) return null;
    return VoiceState(
      openAgainAt: stop ? until : null,
      runningSince: runningSince,
      runningStrict: runningStrict,
      lastSungAt: lastSungAt,
      blockSeconds: blockSeconds,
      secondsByDay: {if (sung > 0) today: sung},
    );
  }

  // Storage -----------------------------------------------------------------

  Map<String, Object?> toJson() => {
    'introVersion': ?introVersion,
    'adult': ?adult,
    'openAgainAt': ?openAgainAt?.toUtc().toIso8601String(),
    'easyOn': ?easyOn,
    'runningSince': ?runningSince?.toUtc().toIso8601String(),
    'runningStrict': runningStrict,
    'lastSungAt': ?lastSungAt?.toUtc().toIso8601String(),
    'blockSeconds': blockSeconds,
    'secondsByDay': secondsByDay,
    'leftOutOn': ?leftOutOn,
    'leftOut': leftOut.toList()..sort(),
    'temporaryDo': ?temporaryDo,
    'speakingPitch': ?speakingPitch,
    'low': ?low,
    'high': ?high,
    'lowOn': ?lowOn,
    'highOn': ?highOn,
    'widenedAt': ?widenedAt?.toUtc().toIso8601String(),
    'edgeOn': ?edgeOn,
    'edgeLesson': ?edgeLesson,
    'slidesOn': ?slidesOn,
    'slides': slides,
  };

  /// Throws [FormatException] or [TypeError] on anything it does not know.
  static VoiceState fromJson(Map<String, Object?> j) {
    DateTime? time(String key) => switch (j[key]) {
      null => null,
      final Object v => DateTime.parse(v as String),
    };
    int? note(String key) {
      final v = j[key] as int?;
      if (v != null && (v < 24 || v > 96)) {
        throw FormatException('Not a sung note: $key');
      }
      return v;
    }

    int count(Object? v) {
      final n = (v ?? 0) as int;
      if (n < 0) throw const FormatException('Negative count');
      return n;
    }

    String? day(String key) {
      final v = j[key] as String?;
      if (v != null) DateTime.parse(v);
      return v;
    }

    final low = note('low'), high = note('high');
    if (low != null && high != null && low > high) {
      throw const FormatException('The limits are the wrong way round');
    }
    return VoiceState(
      introVersion: j['introVersion'] as int?,
      adult: j['adult'] as bool?,
      openAgainAt: time('openAgainAt'),
      easyOn: day('easyOn'),
      runningSince: time('runningSince'),
      runningStrict: (j['runningStrict'] ?? false) as bool,
      lastSungAt: time('lastSungAt'),
      blockSeconds: count(j['blockSeconds']),
      secondsByDay: {
        for (final e
            in ((j['secondsByDay'] ?? const <String, Object?>{})
                    as Map<String, Object?>)
                .entries)
          voiceDay(DateTime.parse(e.key)): count(e.value),
      },
      leftOutOn: day('leftOutOn'),
      leftOut: {
        for (final n in (j['leftOut'] ?? const <Object?>[]) as List<Object?>)
          n! as int,
      },
      temporaryDo: note('temporaryDo'),
      speakingPitch: note('speakingPitch'),
      low: low,
      high: high,
      lowOn: day('lowOn'),
      highOn: day('highOn'),
      widenedAt: time('widenedAt'),
      edgeOn: day('edgeOn'),
      edgeLesson: j['edgeLesson'] as String?,
      slidesOn: day('slidesOn'),
      slides: count(j['slides']),
    );
  }
}
