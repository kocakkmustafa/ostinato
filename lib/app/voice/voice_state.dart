import 'voice_rules.dart';

/// Question 10: the answers to "How did that feel?".
enum VoiceFeeling { easy, oneNote, tight, tired, sign }

/// What the device keeps about singing (O2-155). It holds NO reason for a stop
/// and no answer about pain, illness or hoarseness: only when sung tasks open
/// again. Nothing here is sent anywhere.
/// Ends the entry of a part that the person's own marks passed.
const String kVoiceOwnWord = '~own';

final class VoiceState {
  const VoiceState({
    this.introVersion,
    this.introReadAt,
    this.adult,
    this.younger = false,
    this.openAgainAt,
    this.easyOn,
    this.runningSince,
    this.runningStrict = false,
    this.runningCounted = false,
    this.runningLesson,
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
    this.rangeEndedOn,
    this.slidesOn,
    this.slides = 0,
    this.cracksOn,
    this.cracks = const {},
    this.parts = const {},
    this.damaged = false,
  });

  /// The first-time text that was read; it includes the "ask a doctor first"
  /// list, about which nothing else is kept.
  final int? introVersion;
  final DateTime? introReadAt;

  /// The one yes/no question of R5; null = not asked.
  final bool? adult;

  /// The account said "younger". Holds offline and after a reset, until the
  /// account says something else.
  final bool younger;
  final DateTime? openAgainAt;

  /// The day whose question was answered with yes.
  final String? easyOn;

  /// A sung task that started and has no answer to "How did that feel?" yet.
  final DateTime? runningSince;

  /// In that task the first tight throat ends the day.
  final bool runningStrict;

  /// Its seconds are counted already; only the answer is missing.
  final bool runningCounted;
  final String? runningLesson;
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

  /// The day on which a note of module 15 was not easy: no more of it then.
  final String? rangeEndedOn;
  final int slides;

  /// Cracks heard on [cracksOn], by lesson (question 16).
  final String? cracksOn;
  final Map<String, int> cracks;

  /// Passed parts of the level tests and checkpoints, by lesson. A reset of the
  /// progress clears them.
  final Map<String, Set<String>> parts;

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
    DateTime? introReadAt,
    bool? adult,
    bool? younger,
    DateTime? openAgainAt,
    String? easyOn,
    DateTime? Function()? runningSince,
    bool? runningStrict,
    bool? runningCounted,
    String? runningLesson,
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
    String? rangeEndedOn,
    String? slidesOn,
    int? slides,
    String? cracksOn,
    Map<String, int>? cracks,
    Map<String, Set<String>>? parts,
  }) => VoiceState(
    introVersion: introVersion ?? this.introVersion,
    introReadAt: introReadAt ?? this.introReadAt,
    adult: adult ?? this.adult,
    younger: younger ?? this.younger,
    openAgainAt: openAgainAt ?? this.openAgainAt,
    easyOn: easyOn ?? this.easyOn,
    runningSince: runningSince == null ? this.runningSince : runningSince(),
    runningStrict: runningStrict ?? this.runningStrict,
    runningCounted: runningCounted ?? this.runningCounted,
    runningLesson: runningLesson ?? this.runningLesson,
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
    rangeEndedOn: rangeEndedOn ?? this.rangeEndedOn,
    slidesOn: slidesOn ?? this.slidesOn,
    slides: slides ?? this.slides,
    cracksOn: cracksOn ?? this.cracksOn,
    cracks: cracks ?? this.cracks,
    parts: parts ?? this.parts,
  );

  // Events ------------------------------------------------------------------

  /// A clock that ran ahead and was put right: nothing that already happened
  /// may lie in the future, and no stop is longer than the longest one.
  VoiceState corrected(DateTime now) {
    final today = voiceDay(now);
    DateTime? past(DateTime? t) => t != null && t.isAfter(now) ? now : t;
    String? pastDay(String? d) =>
        d != null && d.compareTo(today) > 0 ? today : d;
    final longest = now.add(kVoiceStopAfterSign);
    final until = openAgainAt;
    final days = <String, int>{};
    for (final e in secondsByDay.entries) {
      days.update(pastDay(e.key)!, (n) => n + e.value, ifAbsent: () => e.value);
    }
    final since = runningSince;
    return copyWith(
      introReadAt: past(introReadAt),
      openAgainAt: until != null && until.isAfter(longest) ? longest : until,
      runningSince: since == null ? null : () => past(since),
      lastSungAt: past(lastSungAt),
      widenedAt: past(widenedAt),
      secondsByDay: days,
      // An answer about another day answers nothing: it is asked again.
      easyOn: (easyOn ?? '').compareTo(today) > 0 ? '' : null,
      leftOutOn: pastDay(leftOutOn),
      lowOn: pastDay(lowOn),
      highOn: pastDay(highOn),
      edgeOn: pastDay(edgeOn),
      rangeEndedOn: pastDay(rangeEndedOn),
      slidesOn: pastDay(slidesOn),
      cracksOn: pastDay(cracksOn),
    );
  }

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
    runningCounted: false,
    runningLesson: task.lessonId,
    edgeOn: task.isEdgeWork ? voiceDay(now) : null,
    edgeLesson: task.isEdgeWork ? task.lessonId : null,
  );

  /// The clock runs from the start to the end of a sung task. A task that was
  /// cut (the app was closed) counts as at most one block.
  VoiceState stopped(DateTime now) {
    final since = runningSince;
    if (since == null || runningCounted) return this;
    final ran = now.difference(since).inSeconds;
    final seconds = ran.clamp(0, kVoiceBlock.inSeconds);
    final day = voiceDay(since);
    final last = lastSungAt;
    final rested = last == null || since.difference(last) >= kVoiceBlockRest;
    final kept = voiceDay(since.subtract(const Duration(days: 7)));
    return copyWith(
      runningCounted: true,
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
    final next = copyWith(runningSince: () => null, runningCounted: false);
    switch (feeling) {
      case VoiceFeeling.easy:
        return next;
      case VoiceFeeling.oneNote:
        final day = voiceDay(now);
        // R1: in module 15 the exercise ends at that note, on the day it was
        // sung, also when the answer comes the next morning.
        final rangeWork = VoiceTaskRules(
          lessonId: runningLesson ?? '',
        ).isRangeWork;
        return next.copyWith(
          leftOutOn: day,
          leftOut: {if (leftOutOn == day) ...leftOut, ?note},
          rangeEndedOn: rangeWork ? voiceDay(runningSince ?? now) : null,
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

  int cracksToday(String lesson, DateTime now) =>
      cracksOn == voiceDay(now) ? cracks[lesson] ?? 0 : 0;

  VoiceState cracked(String lesson, int all, DateTime now) {
    final day = voiceDay(now);
    return copyWith(
      cracksOn: day,
      cracks: {if (cracksOn == day) ...cracks, lesson: all},
    );
  }

  Set<String> partsOf(String lesson) => parts[lesson] ?? const {};

  /// [piece]: the tune that was sung, so that no other part takes it again.
  VoiceState partKept(
    String lesson,
    String key, {
    String? piece,
    bool ownWord = false,
  }) => copyWith(
    parts: {
      ...parts,
      lesson: {
        ...partsOf(lesson),
        key,
        if (piece != null) '$key=$piece',
        // Kept on the person's marks, not on a measurement.
        if (ownWord) '$key$kVoiceOwnWord',
      },
    },
  );

  /// The person takes the whole test again.
  VoiceState partsCleared(String lesson) => copyWith(
    parts: {
      for (final e in parts.entries)
        if (e.key != lesson) e.key: e.value,
    },
  );

  /// What a reset must keep: the stop, the unanswered question, the clock of
  /// this week, what is closed for today and a younger age that the account
  /// told. The own pitches, the first-time text and the person's own age answer
  /// go: all three are asked again, and somebody who has turned
  /// [kVoiceMinimumAge] must be able to answer anew. Null when nothing of that
  /// is left.
  VoiceState? limitsOnly(DateTime now) {
    final today = voiceDay(now);
    final until = openAgainAt;
    final stop = until != null && voiceDay(until).compareTo(today) >= 0;
    final local = now.toLocal();
    final weekAgo = voiceDay(DateTime(local.year, local.month, local.day - 6));
    final yesterday = voiceDay(
      DateTime(local.year, local.month, local.day - 1),
    );
    final days = {
      for (final e in secondsByDay.entries)
        if (e.value > 0 && e.key.compareTo(weekAgo) >= 0) e.key: e.value,
    };
    final edge = edgeOn == today || edgeOn == yesterday;
    final wide = widenedAt;
    final widened = wide != null && now.difference(wide) < kVoiceWidenEvery;
    final kept = VoiceState(
      younger: younger,
      openAgainAt: stop ? until : null,
      runningSince: runningSince,
      runningStrict: runningStrict,
      runningCounted: runningCounted,
      runningLesson: runningSince == null ? null : runningLesson,
      rangeEndedOn: rangeEndedOn == today ? today : null,
      lastSungAt: days.isEmpty ? null : lastSungAt,
      blockSeconds: days.isEmpty ? 0 : blockSeconds,
      secondsByDay: days,
      leftOutOn: leftOutOn == today ? today : null,
      leftOut: leftOutToday(now),
      lowOn: lowOn == today ? today : null,
      highOn: highOn == today ? today : null,
      widenedAt: widened ? wide : null,
      edgeOn: edge ? edgeOn : null,
      edgeLesson: edge ? edgeLesson : null,
      slidesOn: slidesOn == today ? today : null,
      slides: slidesToday(now),
      cracksOn: cracksOn == today ? today : null,
      cracks: cracksOn == today ? cracks : const {},
    );
    return kept.toJson().toString() == const VoiceState().toJson().toString()
        ? null
        : kept;
  }

  // Storage -----------------------------------------------------------------

  Map<String, Object?> toJson() => {
    'introVersion': ?introVersion,
    'introReadAt': ?introReadAt?.toUtc().toIso8601String(),
    'adult': ?adult,
    'younger': younger,
    'openAgainAt': ?openAgainAt?.toUtc().toIso8601String(),
    'easyOn': ?easyOn,
    'runningSince': ?runningSince?.toUtc().toIso8601String(),
    'runningStrict': runningStrict,
    'runningCounted': runningCounted,
    'runningLesson': ?runningLesson,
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
    'rangeEndedOn': ?rangeEndedOn,
    'slidesOn': ?slidesOn,
    'slides': slides,
    'cracksOn': ?cracksOn,
    'cracks': cracks,
    'parts': {for (final e in parts.entries) e.key: e.value.toList()..sort()},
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
      introReadAt: time('introReadAt'),
      adult: j['adult'] as bool?,
      younger: (j['younger'] ?? false) as bool,
      openAgainAt: time('openAgainAt'),
      easyOn: j['easyOn'] as String?,
      runningSince: time('runningSince'),
      runningStrict: (j['runningStrict'] ?? false) as bool,
      runningCounted: (j['runningCounted'] ?? false) as bool,
      runningLesson: j['runningLesson'] as String?,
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
      rangeEndedOn: day('rangeEndedOn'),
      slidesOn: day('slidesOn'),
      slides: count(j['slides']),
      cracksOn: day('cracksOn'),
      cracks: {
        for (final e
            in ((j['cracks'] ?? const <String, Object?>{})
                    as Map<String, Object?>)
                .entries)
          e.key: count(e.value),
      },
      parts: {
        for (final e
            in ((j['parts'] ?? const <String, Object?>{})
                    as Map<String, Object?>)
                .entries)
          e.key: {for (final k in e.value! as List<Object?>) k! as String},
      },
    );
  }
}
