/// O2-155 — every number of the voice safety rules, in one place.
///
/// The rules are `voice-safety-answers-2026-12-23.md` (O2-152), written by us
/// from published advice of health services and voice bodies. No teacher,
/// singer or doctor checked them. "Our own cautious choice" marks a value for
/// which no source was found; it can be changed here without another edit.
library;

/// R5. Who may sing or hum. Our own cautious choice (sources describe the
/// changing voice by stage, not by birthday); the founder may change it. The
/// age known from the account counts only when it says "adult", which is 18 in
/// `MotionAgePolicy`; a test compares the two.
const int kVoiceMinimumAge = 18;

/// Version of the first-time text. A higher number shows it again.
const int kVoiceIntroVersion = 1;

/// The first-time text returns after this long without singing. Our own
/// cautious choice.
const Duration kVoiceIntroRepeat = Duration(days: 30);

/// R3. One block of singing. Our own cautious choice.
const Duration kVoiceBlock = Duration(minutes: 10);

/// R3. No tempo makes one line longer than this many seconds: a line that is
/// being sung may end after its block does. Our own cautious choice.
const double kVoiceLongestTake = 180;

/// R3. Silence after a full block (sources: 5 to 30 minutes).
const Duration kVoiceBlockRest = Duration(minutes: 15);

/// R3. One day of singing: the smallest number found (15 to 20 minutes for
/// somebody new).
const Duration kVoiceDay = Duration(minutes: 15);

/// R3. Singing days in any seven days (one source's example).
const int kVoiceDaysPerWeek = 6;

/// R1. Silence after a tight throat or after pushing: the longest pause found.
const Duration kVoiceTightRest = Duration(minutes: 30);

/// R1. "Stop for today" lasts to the next calendar day and at least this long.
/// Using this number for beginners is our own cautious choice.
const Duration kVoiceStopForToday = Duration(hours: 18);

/// R1. After pain, burning, dizziness, breathlessness, a hoarse or scratchy
/// throat, or growing effort. Using it for beginners: our own cautious choice.
const Duration kVoiceStopAfterSign = Duration(hours: 48);

/// R4. Half steps every sung note stays inside the saved limits. Both numbers
/// are our own cautious choice.
const int kVoiceMargin = 2;
const int kVoiceMarginLoudLongFast = 3;

/// Question 13. Notes around "do" while no range is saved. Our own cautious
/// choice.
const int kVoiceBelowDo = 2;
const int kVoiceAboveDo = 7;

/// Question 11. Measuring: first caps from the speaking pitch, later widening
/// and its distance in time. All four are our own cautious choice.
const int kVoiceFirstDown = 5;
const int kVoiceFirstUp = 12;
const int kVoiceWiden = 2;
const Duration kVoiceWidenEvery = Duration(days: 7);

/// Question 15. A range for module 15 is at most this old. Our own cautious
/// choice.
const Duration kVoiceRangeFresh = Duration(days: 30);

/// Question 16. Slides in one day; the second crack ends them. Our own
/// cautious choice.
const int kVoiceSlidesPerDay = 8;
const int kVoiceCracksPerLesson = 2;

/// Question 19. One held note and one breath, in seconds. Our own cautious
/// choice.
const double kVoiceLongestNote = 6;

/// Of a held note of a test, so much has to be heard.
const double kVoiceHeldShare = 2 / 3;
const double kVoiceLongestBreath = 10;

/// Question 20. Fast runs (V5): first tempo, step, runs of one figure. Our own
/// cautious choice.
const int kVoiceFastFirstTempo = 60;
const int kVoiceFastStep = 5;
const int kVoiceFastRuns = 5;

/// The lessons whose notes are given before the speaking pitch is known.
const Set<String> kVoiceTemporaryDoLessons = {
  'voc-s1-m01-05',
  'voc-s1-m01-06',
  'voc-s1-m01-09',
};

/// Free hums: no note is given, so no range is needed.
const String kVoiceFirstHum = 'voc-s1-m01-04';

/// Question 3. This drill comes before the first hum.
const String kVoiceBeforeFirstHum = 'voc-s1-m01-01';

/// Finds the speaking pitch, and the two lessons that measure the range.
const String kVoiceSpeakingPitch = 'voc-s1-m02-02';
const String kVoiceMeasureFirst = 'voc-s1-m03-02';
const String kVoiceMeasureAgain = 'voc-s4-m15-09';

/// Soft notes three half steps inside both saved limits.
const String kVoiceSoftEdges = 'voc-s4-m15-11';

/// What the rules need to know about one lesson, from its id and codes.
final class VoiceTaskRules {
  const VoiceTaskRules({
    required this.lessonId,
    this.safety = const [],
    this.voiced = true,
  });

  final String lessonId;
  final List<String> safety;

  /// Sung, hummed or a breathing task: everything a stop closes.
  final bool voiced;

  /// V2 to V5 only; V1 and Ç hold for every lesson.
  Iterable<String> get shortTexts =>
      safety.where(const {'V2', 'V3', 'V4', 'V5'}.contains);

  bool get isRangeWork => lessonId.startsWith('voc-s4-m15-');
  int? get _rangeLesson =>
      isRangeWork ? int.tryParse(lessonId.substring(11)) : null;

  bool get isMeasuring =>
      lessonId == kVoiceMeasureFirst || lessonId == kVoiceMeasureAgain;

  /// R4. Module 15, lessons 2 to 10 and 14, may go up to a saved limit.
  int get margin {
    final n = _rangeLesson;
    if (n != null && ((n >= 2 && n <= 10) || n == 14)) return 0;
    return safety.any(const {'V3', 'V4', 'V5'}.contains)
        ? kVoiceMarginLoudLongFast
        : kVoiceMargin;
  }

  /// Question 15. Lessons 2 to 11 and 14: one a day, the next day none.
  bool get isEdgeWork {
    final n = _rangeLesson;
    return n != null && ((n >= 2 && n <= 11) || n == 14);
  }

  /// R1. Here the first tight throat ends the day.
  bool get tightEndsDay => isRangeWork || safety.contains('V5');

  bool get isFast => safety.contains('V5');
}

/// The calendar day of [t] as the person sees it.
String voiceDay(DateTime t) {
  final l = t.toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${l.year.toString().padLeft(4, '0')}-${two(l.month)}-${two(l.day)}';
}

/// R1. The next calendar day, but at least [kVoiceStopForToday] away.
DateTime voiceStopForToday(DateTime now) {
  final l = now.toLocal();
  final tomorrow = DateTime(l.year, l.month, l.day + 1);
  final rested = l.add(kVoiceStopForToday);
  return rested.isAfter(tomorrow) ? rested : tomorrow;
}
